import hashlib
import importlib.util
import io
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


SCRIPT_PATH = Path(__file__).parents[1] / "scripts" / "refresh-node.py"
SPEC = importlib.util.spec_from_file_location("refresh_node", SCRIPT_PATH)
refresh_node = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(refresh_node)


class DownloadVerifiedFileTests(unittest.TestCase):
    def test_downloads_file_when_checksum_matches(self):
        payload = b"test-java-agent"
        expected_sha256 = hashlib.sha256(payload).hexdigest()

        with tempfile.TemporaryDirectory() as directory:
            destination = Path(directory) / "agent.jar"
            with patch.object(
                refresh_node.urllib.request,
                "urlopen",
                return_value=io.BytesIO(payload),
            ):
                refresh_node.download_verified_file(
                    "https://example.test/agent.jar",
                    destination,
                    expected_sha256,
                )

            self.assertEqual(destination.read_bytes(), payload)
            self.assertEqual(destination.stat().st_mode & 0o777, 0o644)

    def test_rejects_file_when_checksum_does_not_match(self):
        with tempfile.TemporaryDirectory() as directory:
            destination = Path(directory) / "agent.jar"
            with patch.object(
                refresh_node.urllib.request,
                "urlopen",
                return_value=io.BytesIO(b"tampered"),
            ):
                with self.assertRaisesRegex(ValueError, "checksum mismatch"):
                    refresh_node.download_verified_file(
                        "https://example.test/agent.jar",
                        destination,
                        "0" * 64,
                    )

            self.assertFalse(destination.exists())
            self.assertEqual(list(Path(directory).iterdir()), [])


if __name__ == "__main__":
    unittest.main()
