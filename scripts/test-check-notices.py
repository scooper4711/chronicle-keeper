#!/usr/bin/env python3
"""Checks check-notices.sh with small and large made-up files."""

import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "check-notices.sh"


class CheckNoticesTests(unittest.TestCase):
    def check(self, notice: int, catalog: int) -> subprocess.CompletedProcess:
        with tempfile.TemporaryDirectory() as folder:
            self.write(Path(folder) / "Items/Licenses/ORC License.md", notice)
            self.write(Path(folder) / "The Kit/source-catalog.json", catalog)
            return subprocess.run([SCRIPT, folder], capture_output=True, text=True, check=False)

    @staticmethod
    def write(file: Path, size: int) -> None:
        if size:
            file.parent.mkdir(parents=True)
            file.write_text("x" * size)

    def test_small_files_pass(self) -> None:
        self.assertEqual(self.check(notice=102_400, catalog=409_600).returncode, 0)

    def test_a_large_notice_fails_by_name(self) -> None:
        result = self.check(notice=102_401, catalog=10)
        self.assertEqual(result.returncode, 1)
        self.assertIn("ORC License.md", result.stderr)

    def test_a_large_catalog_fails_by_name(self) -> None:
        result = self.check(notice=10, catalog=409_601)
        self.assertEqual(result.returncode, 1)
        self.assertIn("source-catalog.json", result.stderr)

    def test_a_missing_file_fails(self) -> None:
        self.assertEqual(self.check(notice=0, catalog=10).returncode, 1)
        self.assertEqual(self.check(notice=10, catalog=0).returncode, 1)


if __name__ == "__main__":
    unittest.main()
