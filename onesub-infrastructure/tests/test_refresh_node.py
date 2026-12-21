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


class DynatraceTokenVaultTests(unittest.TestCase):
    def test_reads_token_from_shared_observability_vault(self):
        with patch.dict(
            refresh_node.os.environ,
            {"ONESUB_OTEL_KEY_VAULT": "onesub-learning-shared"},
        ):
            with patch.object(
                refresh_node,
                "get_secret",
                return_value="token-value",
            ) as get_secret:
                token = refresh_node.get_dynatrace_token("onesub-learning-backend")

        self.assertEqual(token, "token-value")
        get_secret.assert_called_once_with(
            "onesub-learning-shared",
            "dynatrace-platform-token",
        )

    def test_uses_database_vault_when_no_separate_otel_vault_is_configured(self):
        with patch.dict(refresh_node.os.environ, {}, clear=True):
            with patch.object(
                refresh_node,
                "get_secret",
                return_value="token-value",
            ) as get_secret:
                token = refresh_node.get_dynatrace_token("onesub-backend")

        self.assertEqual(token, "token-value")
        get_secret.assert_called_once_with(
            "onesub-backend",
            "dynatrace-platform-token",
        )


if __name__ == "__main__":
    unittest.main()
