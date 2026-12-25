import contextlib
import importlib.util
import io
import json
from pathlib import Path
import sys
import unittest
from types import SimpleNamespace
from unittest.mock import patch


SAMPLER = Path(__file__).resolve().parents[2] / "Scripts" / "measure_memory.py"
spec = importlib.util.spec_from_file_location("folio_measure_memory", SAMPLER)
sampler = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sampler)
MIB = 1024 * 1024


def process(name, group, owner, footprint, start):
    return SimpleNamespace(name=name, group=group, owner=owner,
                           footprint=footprint * MIB, start=start)


def member(pid, name, footprint):
    return {"pid": pid, "name": name, "bytes": footprint * MIB,
            "group": 1, "responsible": 100}


class SyntheticProcesses:
    def __init__(self, table):
        self.table = table

    def usage(self, pid):
        return self.table.get(pid)

    def group(self, pid):
        item = self.table.get(pid)
        return item.group if item else 0

    def name(self, pid):
        item = self.table.get(pid)
        return item.name if item else ""

    def responsible(self, pid):
        return self.table[pid].owner

    def patches(self):
        return patch.multiple(
            sampler,
            usage=self.usage,
            resource_group=self.group,
            process_name=self.name,
            processes=lambda: list(self.table),
            system=SimpleNamespace(responsibility_get_pid_responsible_for_pid=self.responsible),
            create=True,
        )


class ProcessFamilyTests(unittest.TestCase):
    def setUp(self):
        self.system = SyntheticProcesses({
            100: process("Folio", 1, 100, 50, 1),
            101: process("WindowService", 1, 900, 3, 2),
            102: process("Folio", 2, 100, 10, 3),
            103: process("com.apple.WebKit.WebContent", 3, 102, 22, 4),
            104: process("com.apple.WebKit.Networking", 4, 103, 6, 5),
            105: process("com.apple.WebKit.GPU", 5, 777, 90, 6),
            106: process("OtherApp", 6, 777, 100, 7),
        })

    def test_includes_coalition_xpc_and_responsible_descendants_only(self):
        with self.system.patches(), patch.object(sampler.os, "getpid", return_value=9999):
            samples = sampler.Family(100).sample()
        self.assertEqual({item["pid"] for item in samples}, {100, 101, 102, 103, 104})
        self.assertEqual(sum(item["bytes"] for item in samples), 91 * MIB)

    def test_keeps_descendant_after_its_responsible_process_exits(self):
        with self.system.patches(), patch.object(sampler.os, "getpid", return_value=9999):
            family = sampler.Family(100)
            family.sample()
            del self.system.table[102]
            samples = family.sample()
        self.assertEqual({item["pid"] for item in samples}, {100, 101, 103, 104})

    def test_reused_child_pid_does_not_include_an_unrelated_process(self):
        with self.system.patches(), patch.object(sampler.os, "getpid", return_value=9999):
            family = sampler.Family(100)
            family.sample()
            del self.system.table[104]
            self.system.table[103] = process("OtherApp", 9, 777, 90, 99)
            samples = family.sample()
        self.assertEqual({item["pid"] for item in samples}, {100, 101, 102})

    def test_reused_root_pid_is_an_error(self):
        with self.system.patches(), patch.object(sampler.os, "getpid", return_value=9999):
            family = sampler.Family(100)
            self.system.table[100] = process("Folio", 1, 100, 50, 99)
            with self.assertRaises(ProcessLookupError):
                family.sample()


class FakeClock:
    def __init__(self):
        self.now = 0.0

    def monotonic(self):
        return self.now

    def sleep(self, duration):
        self.now += duration


class IdleBudgetTests(unittest.TestCase):
    def run_sampler(self, frames, *arguments):
        class FakeFamily:
            def __init__(self, root):
                self.frames = iter(frames)

            def sample(self):
                return next(self.frames)

        clock = FakeClock()
        stdout, stderr = io.StringIO(), io.StringIO()
        with patch.object(sampler, "Family", FakeFamily), \
             patch.object(sampler.time, "monotonic", clock.monotonic), \
             patch.object(sampler.time, "sleep", clock.sleep), \
             patch.object(sys, "argv", ["measure_memory.py", "100", *arguments]), \
             contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            status = sampler.main()
        return status, [json.loads(line) for line in stdout.getvalue().splitlines()], stderr.getvalue()

    def test_webkit_and_os_helpers_count_towards_idle_limit(self):
        for other in ("com.apple.WebKit.WebContent", "MTLCompilerService"):
            with self.subTest(other=other):
                status, samples, report = self.run_sampler([
                    [member(100, "Folio", 80), member(101, other, 41)],
                ], "--limit-mib", "120")
                self.assertEqual(status, 1)
                self.assertEqual(samples[0]["total"], 121 * MIB)
                self.assertIn("Max total 121.000 MiB", report)
                if "WebKit" in other:
                    self.assertEqual(samples[0]["webkit"], 41 * MIB)
                    self.assertEqual(samples[0]["app_with_webkit"], 121 * MIB)
                else:
                    self.assertEqual(samples[0]["app_with_webkit"], 80 * MIB)

    def test_idle_peak_fails_even_if_final_sample_is_below_the_limit(self):
        status, samples, report = self.run_sampler([
            [member(100, "Folio", 70), member(101, "com.apple.WebKit.GPU", 55)],
            [member(100, "Folio", 70), member(101, "com.apple.WebKit.GPU", 20)],
        ], "--seconds", "1", "--interval", "1", "--require-webkit")
        self.assertEqual(status, 1)
        self.assertEqual([sample["MiB"] for sample in samples], [125, 90])
        self.assertIn("Max total 125.000 MiB", report)

    def test_exact_limit_is_accepted_and_counts_worker_in_application(self):
        status, samples, _ = self.run_sampler([[
            member(100, "Folio", 80), member(101, "Folio", 10),
            member(102, "com.apple.WebKit.Networking", 20),
            member(103, "ThemeWidgetControlViewService", 10),
        ]], "--require-webkit", "--limit-mib", "120")
        self.assertEqual(status, 0)
        self.assertEqual(samples[0]["total"], 120 * MIB)
        self.assertEqual(samples[0]["app_with_webkit"], 110 * MIB)

    def test_required_webkit_must_be_observed(self):
        status, _, _ = self.run_sampler([[member(100, "Folio", 80)]], "--require-webkit")
        self.assertEqual(status, 2)

    def test_active_peak_is_excluded_from_the_idle_verdict(self):
        frames = [
            [member(100, "Folio", 100), member(101, "com.apple.WebKit.WebContent", 200)],
            [member(100, "Folio", 95), member(102, "MTLCompilerService", 5)],
            [member(100, "Folio", 100), member(102, "MTLCompilerService", 19)],
        ]
        status, samples, report = self.run_sampler(
            frames, "--seconds", "2", "--interval", "1", "--idle-after", "1",
            "--require-webkit", "--limit-mib", "120",
        )
        self.assertEqual(status, 0)
        self.assertEqual([sample["idle"] for sample in samples], [False, True, True])
        self.assertEqual([sample["MiB"] for sample in samples], [300, 100, 119])
        self.assertIn("Max total 119.000 MiB", report)
        self.assertIn("com.apple.WebKit.WebContent", report)


if __name__ == "__main__":
    unittest.main()
