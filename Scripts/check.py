#!/usr/bin/env python3
"""Runs the quick tests, and those tests in the slow classes that this branch adds or changes.

python3 Scripts/check.py [--jobs N] [--tests REGEX]

REGEX names slow tests that cover the change but were not edited, such as Toolbar|Sidebar.
A new test class counts as quick until it is listed in SLOW.
"""

import argparse
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parent.parent
FOLDER = "Tests/FolioAppTests"
# These open windows or wait for other processes and take most of the time of `make test`.
SLOW = [
    "DocumentActionTests", "DocumentPreviewTests", "InteractionTests", "MemoryLifetimeTests",
    "MermaidTests", "RemoteImageTests", "RevisionHistoryTests", "SlashFlowTests", "WebPageTests",
    "WorkspaceTests",
]


def changed_lines(diff):
    """The lines that a diff without context touches in the new file."""
    lines = set()
    for start, count in re.findall(r"^@@ -\S+ \+(\d+)(?:,(\d+))? @@", diff, re.MULTILINE):
        lines.update(range(int(start), int(start) + max(1, int(count or 1))))
    return lines


def tests_at(source, lines):
    """Names of the tests around these lines, and whether a line lies outside every test."""
    names, shared, current = set(), False, None
    for number, line in enumerate(source.splitlines(), 1):
        function = re.match(r"  (?:@\w+ |private |override )*func (\w+)", line)
        if function:
            current = function[1]
        elif line and not line.startswith((" ", "\t")):
            current = None
        if number in lines and line.strip():
            if current and current.startswith("test"):
                names.add(current)
            else:
                shared = True
        if line == "  }":
            current = None
    return names, shared


def git(*arguments):
    return subprocess.run(["git", *arguments], cwd=ROOT, text=True, check=True,
                          stdout=subprocess.PIPE).stdout


def changed_slow_tests():
    base = git("merge-base", "HEAD", "origin/main").strip()
    names, shared = [], []
    for test_class in SLOW:
        path = f"{FOLDER}/{test_class}.swift"
        diff = git("diff", "--unified=0", base, "--", path)
        if not diff or not (ROOT / path).exists():
            continue
        found, outside = tests_at((ROOT / path).read_text(), changed_lines(diff))
        names += [f"{test_class}/{name}" for name in sorted(found)]
        if outside:
            shared.append(test_class)
    return names, shared


def test(jobs, *arguments):
    command = ["swift", "test", "-j", str(jobs), *arguments]
    return subprocess.run(command, cwd=ROOT, env={**os.environ, "FOLIO_LANGUAGE": "ko"}).returncode


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--jobs", type=int, default=2)
    parser.add_argument("--tests", default="")
    options = parser.parse_args()
    names, shared = changed_slow_tests()
    slow = "|".join(SLOW)
    failed = test(options.jobs, "--skip", rf"\.({slow})/")
    wanted = [rf"\.{name}$" for name in names]
    if options.tests:
        wanted.append(rf"\.({slow})/.*({options.tests})")
    if wanted:
        failed = test(options.jobs, "--skip-build", "--filter", "|".join(wanted)) or failed
    print("\nQuick tests" + (" FAILED" if failed else " passed")
          + ". Slow tests that ran: " + (", ".join(names + [options.tests] * bool(options.tests)) or "none"))
    for test_class in shared:
        print(f"{test_class} also changed outside its tests. Name the tests that use it with TESTS=….")
    print("Run make test before a pull request.")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
