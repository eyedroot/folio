"""Measure a running Folio instance and its helpers on macOS. Not shipped in the app."""

import argparse
import ctypes as ct
import json
import math
import os
import sys
import time
from datetime import datetime, timezone


class Usage(ct.Structure):
    _fields_ = [("uuid", ct.c_uint8 * 16)] + [
        (name, ct.c_uint64) for name in (
            "user_ns", "system_ns", "wakeups", "interrupts", "pageins", "wired",
            "resident", "footprint", "start", "end"
        )
    ]


def resource_group(pid):
    # XNU PROC_PIDCOALITIONINFO starts with the resource coalition, even for launchd-owned XPC jobs.
    ids = (ct.c_uint64 * 16)()
    count = system.proc_pidinfo(pid, 20, 0, ct.byref(ids), ct.sizeof(ids))
    return ids[0] if count >= ct.sizeof(ct.c_uint64) else 0


def usage(pid):
    value = Usage()
    if system.proc_pid_rusage(pid, 0, ct.byref(value)) == 0:
        return value
    return None


def process_name(pid):
    buf = ct.create_string_buffer(256)
    system.proc_name(pid, buf, len(buf))
    return os.fsdecode(buf.value)


def processes():
    size = system.proc_listallpids(None, 0) + 128
    if size <= 128:
        raise RuntimeError("Cannot enumerate processes")
    ids = (ct.c_int * size)()
    count = system.proc_listallpids(ct.byref(ids), ct.sizeof(ids))
    if count <= 0 or count >= size:
        raise RuntimeError("Incomplete process list")
    return ids[:count]


class Family:
    def __init__(self, root):
        app = usage(root)
        self.group = resource_group(root)
        self.root = root
        if not app or not self.group or not process_name(root).startswith("Folio"):
            raise RuntimeError("Expected a running Folio PID with a readable resource coalition")
        self.identities = {root: app.start}

    def sample(self):
        app = usage(self.root)
        if not app or self.identities[self.root] != app.start:
            raise ProcessLookupError("Folio exited")
        members = []
        candidates = {}
        for pid in processes():
            if pid < 2 or pid == os.getpid():
                continue
            group = resource_group(pid)
            responsible = system.responsibility_get_pid_responsible_for_pid(pid)
            candidates[pid] = (group, responsible)
        tracked = {pid: usage(pid) for pid in self.identities if pid in candidates}
        if any(record is None and resource_group(pid) == self.group for pid, record in tracked.items()):
            raise RuntimeError("A process in Folio's resource coalition is not measurable")
        owners = {pid for pid, record in tracked.items()
                  if record and record.start == self.identities[pid]}
        while True:
            old_size = len(owners)
            owners.update(pid for pid, (group, owner) in candidates.items()
                          if group == self.group or owner in owners)
            if len(owners) == old_size:
                break
        for pid in sorted(owners):
            if pid not in candidates:
                continue
            group, owner = candidates[pid]
            record = usage(pid)
            if not record:
                if resource_group(pid) == self.group:
                    raise RuntimeError(f"Unable to measure PID {pid}")
                continue
            self.identities[pid] = record.start
            name = process_name(pid)
            members.append(dict(pid=pid, name=name, bytes=record.footprint, group=group,
                                responsible=owner))
        self.identities = {m["pid"]: self.identities[m["pid"]] for m in members}
        if not any(m["pid"] == self.root for m in members) or self.identities[self.root] != app.start:
            raise RuntimeError("Missing main process")
        return members


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pid", type=int)
    parser.add_argument("--seconds", type=float, default=0)
    parser.add_argument("--interval", type=float, default=1)
    parser.add_argument("--idle-after", type=float, default=0)
    parser.add_argument("--limit-mib", type=float, default=120)
    parser.add_argument("--require-webkit", action="store_true")
    args = parser.parse_args()
    if (not all(map(math.isfinite, (args.seconds, args.interval, args.idle_after, args.limit_mib)))
            or args.limit_mib <= 0 or args.interval <= 0 or not 0 <= args.idle_after <= args.seconds):
        parser.error("Invalid sample interval or idle window")
    family = Family(args.pid)
    started = time.monotonic()
    maximum = 0
    samples = 0
    webkit = set()
    peak_application = 0
    peak_webkit = 0
    while True:
        elapsed = time.monotonic() - started
        members = family.sample()
        total = sum(m["bytes"] for m in members)
        idle = elapsed >= args.idle_after
        webkit.update(m["name"] for m in members if "WebKit" in m["name"])
        engine = sum(m["bytes"] for m in members if "WebKit" in m["name"])
        application = engine + sum(m["bytes"] for m in members
                                   if m["name"].startswith("Folio"))
        if idle:
            samples += 1
            maximum = max(total, maximum)
            peak_application = max(application, peak_application)
            peak_webkit = max(engine, peak_webkit)
        print(json.dumps(dict(time=datetime.now(timezone.utc).isoformat(timespec="milliseconds"),
                              elapsed=round(elapsed, 3), main=args.pid, idle=idle, total=total,
                              MiB=round(total / 2**20, 3), webkit=engine,
                              app_with_webkit=application, members=members)), flush=True)
        if elapsed >= args.seconds:
            break
        time.sleep(max(0, started + min(elapsed + args.interval, args.seconds) - time.monotonic()))
    print(f"Idle samples {samples}. Max total {maximum / 2**20:.3f} MiB, "
          f"app + WebKit {peak_application / 2**20:.3f} MiB, WebKit {peak_webkit / 2**20:.3f} MiB. "
          f"Observed {sorted(webkit)}", file=sys.stderr)
    if args.require_webkit and not webkit:
        return 2
    return int(not samples or maximum > args.limit_mib * 2**20)


if __name__ == "__main__":
    if sys.platform != "darwin":
        raise SystemExit("Requires macOS")
    system = ct.CDLL("/usr/lib/libSystem.B.dylib")
    try:
        raise SystemExit(main())
    except (RuntimeError, ProcessLookupError) as error:
        print(error, file=sys.stderr)
        raise SystemExit(2)
