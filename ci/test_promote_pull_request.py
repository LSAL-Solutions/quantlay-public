"""Exercise proposals against a real local Git remote without GitHub credentials."""
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location("promote_pr", Path(__file__).with_name("promote.py"))
PROMOTE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PROMOTE)


class PromotionPullRequestTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name) / "work"
        self.remote = Path(self.temp.name) / "remote.git"
        self.root.mkdir()
        self.run_git("init", "-q", "-b", "main")
        self.run_git("config", "user.name", "test")
        self.run_git("config", "user.email", "test@example.invalid")
        self.path = self.root / "apps/quantlay/overlays/prod/kustomization.yaml"
        self.path.parent.mkdir(parents=True)
        self.path.write_text("resources: [../../base]\nimages:\n  - name: registry.local:5000/quantlay/web\n    digest: sha256:" + "a" * 64 + "  # tree " + "b" * 40 + "\n")
        (self.root / "unrelated.yaml").write_text("preserve: deployed\n")
        self.run_git("add", ".")
        self.run_git("commit", "-qm", "existing deployment")
        subprocess.run(["git", "init", "--bare", "-q", str(self.remote)], check=True, capture_output=True)
        self.run_git("remote", "add", "origin", str(self.remote))
        self.run_git("push", "-q", "origin", "main")
        self.before = self.run_git("rev-parse", "HEAD")

    def run_git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, text=True, stderr=subprocess.PIPE).strip()

    def proposal(self):
        return PROMOTE.propose(self.root, self.path, app="quantlay", environment="prod",
                               image="registry.local:5000/quantlay/web", digest="sha256:" + "c" * 64,
                               tree="d" * 40, source="e" * 40, token="test-only")

    def remote_main(self):
        return subprocess.check_output(["git", "--git-dir", str(self.remote), "rev-parse", "main"], text=True).strip()

    def test_proposal_pushes_only_branch_and_keeps_main_unchanged(self):
        with patch.object(PROMOTE, "_get", side_effect=[[], {"html_url": "https://example.invalid/pr/1"}]) as api:
            result = self.proposal()
        self.assertEqual(self.remote_main(), self.before)
        self.assertTrue(result["branch"].startswith("promote/quantlay-prod/"))
        self.assertEqual(self.run_git("diff", "--name-only", self.before, "HEAD"), str(self.path.relative_to(self.root)))
        self.assertEqual((self.root / "unrelated.yaml").read_text(), "preserve: deployed\n")
        request = api.call_args.kwargs
        self.assertEqual(request["method"], "POST")
        self.assertEqual(request["payload"]["base"], "main")
        self.assertEqual(request["payload"]["head"], result["branch"])

    def test_concurrent_main_change_is_never_overwritten(self):
        (self.root / "unrelated.yaml").write_text("preserve: newer deployment\n")
        self.run_git("add", "unrelated.yaml")
        self.run_git("commit", "-qm", "another deployment")
        latest = self.run_git("rev-parse", "HEAD")
        self.run_git("push", "-q", "origin", "main")
        self.run_git("checkout", "-q", "--detach", self.before)
        with patch.object(PROMOTE, "_get", side_effect=[[], {"html_url": "https://example.invalid/pr/2"}]):
            self.proposal()
        self.assertEqual(self.remote_main(), latest)
        contents = subprocess.check_output(["git", "--git-dir", str(self.remote), "show", "main:unrelated.yaml"], text=True)
        self.assertEqual(contents, "preserve: newer deployment\n")

    def test_existing_pull_request_is_reused_without_any_git_write(self):
        with patch.object(PROMOTE, "_get", return_value=[{"html_url": "https://example.invalid/pr/3"}]):
            result = self.proposal()
        self.assertTrue(result["existing"])
        self.assertEqual(self.run_git("rev-parse", "HEAD"), self.before)
        self.assertEqual(self.remote_main(), self.before)
        self.assertEqual(self.run_git("status", "--porcelain"), "")

    def test_failed_pr_request_cannot_deploy_image(self):
        with patch.object(PROMOTE, "_get", side_effect=[[], RuntimeError("API unavailable")]):
            with self.assertRaisesRegex(RuntimeError, "API unavailable"):
                self.proposal()
        self.assertEqual(self.remote_main(), self.before)


if __name__ == "__main__":
    unittest.main()
