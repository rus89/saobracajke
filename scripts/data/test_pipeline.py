# ABOUTME: Checks source provenance and safe database replacement in the data pipeline.
# ABOUTME: Uses temporary workbooks and databases without changing the cached or bundled data.

import hashlib
import json
import sqlite3
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

from openpyxl import Workbook

import build_db
import verify_db


class PipelineTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory = Path(self.temp.name)
        self.source = self.directory / "source.xlsx"
        workbook = Workbook()
        workbook.active.append([
            123, "BEOGRAD", "BEOGRAD", "01.01.2026,12:00", 20.4, 44.8,
            "Sa mat.stetom", "participants", "description",
        ])
        workbook.save(self.source)
        workbook.close()
        with zipfile.ZipFile(self.source, "a") as archive:
            archive.comment = b"pinned"
        self.entry = {
            "file": self.source.name,
            "sha1": hashlib.sha1(self.source.read_bytes()).hexdigest(),
            "bytes": self.source.stat().st_size,
            "rows": 1,
            "year": 2026,
            "order": "1",
            "coverage": {"first_date": "2026-01-01", "last_date": "2026-01-01"},
        }
        self.manifest = {
            "dataset_version": "2026-11",
            "files": [self.entry],
            "expected": {
                "row_count": 1,
                "per_year": {"2026": 1},
                "first_date": "2026-01-01",
                "latest_date": "2026-01-01",
            },
        }
        self.output = self.directory / "traffic.db"

    def build(self):
        return build_db.build(
            self.manifest, self.directory, self.output, "2026-11-30T11:07:22Z"
        )

    def change_source(self, mismatch):
        data = self.source.read_bytes()
        self.source.write_bytes(data[:-6] + b"edited" if mismatch == "sha1" else data + b"\0")

    def test_build_rejects_changed_sources_before_parsing(self):
        original = self.source.read_bytes()
        for mismatch in ("sha1", "size"):
            with self.subTest(mismatch=mismatch):
                self.source.write_bytes(original)
                self.change_source(mismatch)
                with patch.object(build_db, "load_workbook", wraps=build_db.load_workbook) as parse:
                    with self.assertRaisesRegex(build_db.BuildError, f"{mismatch} mismatch"):
                        self.build()
                    parse.assert_not_called()
                self.assertFalse(self.output.exists())

    def test_verifier_rejects_changed_sources_before_parsing(self):
        self.build()
        original = self.source.read_bytes()
        with sqlite3.connect(self.output) as connection:
            for mismatch in ("sha1", "size"):
                with self.subTest(mismatch=mismatch):
                    self.source.write_bytes(original)
                    self.change_source(mismatch)
                    with patch.object(verify_db, "load_workbook", wraps=verify_db.load_workbook) as parse:
                        result = verify_db.check_spot_rows(
                            connection, self.directory, self.manifest, 1, 20261130
                        )
                        self.assertFalse(result.ok)
                        self.assertIn(f"{mismatch} mismatch", " ".join(result.details))
                        parse.assert_not_called()

    def test_verified_source_is_recorded_and_matches_spot_check(self):
        self.build()
        with sqlite3.connect(self.output) as connection:
            source_files = json.loads(connection.execute(
                "SELECT value FROM dataset_meta WHERE key = 'source_files'"
            ).fetchone()[0])
            self.assertEqual(source_files, [{
                "file": self.source.name, "sha1": self.entry["sha1"], "rows": 1,
            }])
            self.assertTrue(verify_db.check_spot_rows(
                connection, self.directory, self.manifest, 1, 20261130
            ).ok)

    def test_replace_failure_preserves_existing_database(self):
        self.build()
        previous = self.output.read_bytes()
        with patch.object(build_db.os, "replace", side_effect=OSError("replacement failed")):
            with self.assertRaisesRegex(OSError, "replacement failed"):
                self.build()
        self.assertTrue(self.output.is_file())
        self.assertEqual(self.output.read_bytes(), previous)


if __name__ == "__main__":
    unittest.main()
