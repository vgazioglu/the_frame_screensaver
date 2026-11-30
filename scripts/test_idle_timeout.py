import json
import tempfile
import unittest
from pathlib import Path

from idle_timeout import IDLE_TIMEOUT_OPTIONS, get_idle_timeout_seconds


class IdleTimeoutTests(unittest.TestCase):
    def setUp(self):
        self.temp_dir = tempfile.TemporaryDirectory()
        self.settings_file = Path(self.temp_dir.name) / "settings.json"

    def tearDown(self):
        self.temp_dir.cleanup()

    def write_settings(self, settings):
        self.settings_file.write_text(json.dumps(settings), encoding="utf-8")

    def test_reads_each_supported_timeout(self):
        for minutes in IDLE_TIMEOUT_OPTIONS:
            with self.subTest(minutes=minutes):
                self.write_settings({"idleTimeoutMinutes": minutes})
                self.assertEqual(
                    get_idle_timeout_seconds(self.settings_file),
                    minutes * 60,
                )

    def test_uses_default_for_missing_or_invalid_setting(self):
        self.assertEqual(get_idle_timeout_seconds(self.settings_file), 180)

        self.write_settings({"idleTimeoutMinutes": 4})
        self.assertEqual(
            get_idle_timeout_seconds(self.settings_file, default_seconds=600),
            600,
        )

    def test_uses_default_for_malformed_json(self):
        self.settings_file.write_text("{", encoding="utf-8")
        self.assertEqual(
            get_idle_timeout_seconds(self.settings_file, default_seconds=900),
            900,
        )


if __name__ == "__main__":
    unittest.main()
