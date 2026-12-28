import importlib.util
from pathlib import Path
import unittest

SCRIPT = Path(__file__).resolve().parents[2] / "Scripts" / "check.py"
spec = importlib.util.spec_from_file_location("folio_check", SCRIPT)
check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(check)

SOURCE = """import XCTest

final class ExampleTests: XCTestCase {
  private func open() {
    prepare()
  }

  func testFirst() async throws {
    one()
  }

  func testSecond() {
    if ready {
      two()
    }
    three()
  }
}
"""


class CheckTests(unittest.TestCase):
    def line(self, text):
        return SOURCE.splitlines().index(text) + 1

    def test_changed_lines_belong_to_the_test_around_them(self):
        self.assertEqual(check.tests_at(SOURCE, {self.line("    one()")}), ({"testFirst"}, False))
        self.assertEqual(
            check.tests_at(SOURCE, {self.line("    three()")}), ({"testSecond"}, False))

    def test_a_changed_helper_is_reported_instead_of_ignored(self):
        self.assertEqual(check.tests_at(SOURCE, {self.line("    prepare()")}), (set(), True))
        self.assertEqual(check.tests_at(SOURCE, {1}), (set(), True))

    def test_diff_hunks_give_the_lines_of_the_new_file(self):
        diff = "@@ -3 +3,2 @@ class\n+a\n+b\n@@ -9,2 +10,0 @@\n-c\n-d\n"
        self.assertEqual(check.changed_lines(diff), {3, 4, 10})

    def test_every_slow_class_exists(self):
        folder = SCRIPT.parents[1] / check.FOLDER
        for name in check.SLOW:
            self.assertIn(f"class {name}", (folder / f"{name}.swift").read_text())


if __name__ == "__main__":
    unittest.main()
