"""No credentials or network are needed to enforce retired deployment ownership."""
from __future__ import annotations

import contextlib
import importlib.util
import io
from pathlib import Path
import re
import sys
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("local_promote", ROOT / "ci" / "promote.py")
PROMOTE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PROMOTE)


class PromotionRetirementTest(unittest.TestCase):
    def arguments(self, app, environment="lab", from_lab=False):
        args = ["promote.py", "--app", app, "--image", "registry.local:5000/test/image",
                "--env", environment, "--tree", "a" * 40]
        return args + (["--from-lab"] if from_lab else ["--digest", "sha256:" + "b" * 64])

    def test_all_retired_targets_rejected_before_credentials_or_network(self):
        for app in ("quantmodel", "quantlay-live", "quantlay-sealer"):
            for environment in ("lab", "prod"):
                for from_lab in (False, True):
                    with self.subTest(app=app, environment=environment, from_lab=from_lab):
                        with patch.object(sys, "argv", self.arguments(app, environment, from_lab)), \
                             patch.object(PROMOTE, "infra_token") as token, \
                             patch.object(PROMOTE.subprocess, "run") as run, \
                             contextlib.redirect_stderr(io.StringIO()) as error:
                            with self.assertRaises(SystemExit) as raised:
                                PROMOTE.main()
                        self.assertEqual(raised.exception.code, 2)
                        self.assertIn("is retired", error.getvalue())
                        token.assert_not_called()
                        run.assert_not_called()

    def test_path_aliases_cannot_bypass_retired_target_guard(self):
        for app in ("../quantmodel", "quantmodel/../quantlay-live", "QUANTMODEL", "quantlay-live/", "./quantlay-sealer"):
            with self.subTest(app=app), patch.object(sys, "argv", self.arguments(app)), \
                 patch.object(PROMOTE, "infra_token") as token, contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit) as raised:
                    PROMOTE.main()
                self.assertEqual(raised.exception.code, 2)
                token.assert_not_called()

    def test_active_app_keeps_existing_credential_boundary(self):
        for app in ("quantlay", "quantlay-data", "sources", "nflverse-inputs"):
            with self.subTest(app=app), patch.object(sys, "argv", self.arguments(app)), \
                 patch.object(PROMOTE, "infra_token", side_effect=RuntimeError("test credential boundary")) as token:
                with self.assertRaisesRegex(RuntimeError, "test credential boundary"):
                    PROMOTE.main()
                token.assert_called_once_with()

    def test_workflows_cannot_promote_retired_apps(self):
        pattern = re.compile(r"--app(?:\s+|=)(?:quantmodel|quantlay-live|quantlay-sealer)(?:\s|$)")
        for path in sorted((ROOT / ".github" / "workflows").glob("*.y*ml")):
            with self.subTest(workflow=path.name):
                self.assertIsNone(pattern.search(path.read_text()))

    def test_backend_workflows_are_retired(self):
        # The data, feed, sources and sealer workflows went with the old backend (owner 2026-10-12).
        for name in ("sealer.yml", "data.yml", "feed.yml", "sources.yml"):
            with self.subTest(workflow=name):
                self.assertFalse((ROOT / ".github" / "workflows" / name).exists())


if __name__ == "__main__":
    unittest.main()
