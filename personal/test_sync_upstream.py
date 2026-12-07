"""离线模拟上游同步，不访问网络、不修改任何 Git 仓库。"""
import os
import subprocess
import unittest
from unittest.mock import patch

import sync_upstream


class SyncTest(unittest.TestCase):
    def simulate(self, *, included=False, existing=False, conflict=False):
        calls = []
        git_calls = []

        def github(path, method="GET", body=None):
            calls.append((path, method, body))
            if path.endswith("releases/latest"):
                return {"tag_name": "v3.1.4", "html_url": "https://github.com/breeze-project-org/Breeze/releases/tag/v3.1.4"}
            if "/pulls?" in path:
                return [{"number": 1}] if existing else []
            if path.endswith("/pulls"):
                return {"html_url": "https://github.com/Restay152/Breeze/pull/1"}
            return None

        def git(*args, check=True):
            git_calls.append(args)
            code = 0
            if args[0] == "merge-base":
                code = 0 if included else 1
            if args[:2] == ("merge", "--no-ff") and conflict:
                code = 1
            return subprocess.CompletedProcess(args, code, stdout="pubspec.yaml\n" if args[0] == "diff" else "")

        with patch.dict(os.environ, {"GITHUB_REPOSITORY": "Restay152/Breeze"}), patch.object(sync_upstream, "github", github), patch.object(sync_upstream, "git", git):
            sync_upstream.sync()
        return calls, git_calls

    def test_included_tag_only_syncs_clean_main(self):
        calls, commands = self.simulate(included=True)
        self.assertFalse(any(method == "POST" for _, method, _ in calls))
        self.assertIn(("push", "origin", "refs/remotes/upstream/main:refs/heads/main"), commands)

    def test_clean_merge_creates_pr_and_dispatches_ci(self):
        calls, commands = self.simulate()
        posts = [(path, body) for path, method, body in calls if method == "POST"]
        self.assertEqual(len(posts), 2)
        self.assertEqual(posts[0][1]["base"], "personal/soutu")
        self.assertEqual(posts[1][1]["inputs"]["publish"], "false")
        self.assertFalse(any("--force" in command for command in commands))

    def test_conflict_creates_reviewable_pr_without_building_upstream_only_branch(self):
        calls, commands = self.simulate(conflict=True)
        posts = [(path, body) for path, method, body in calls if method == "POST"]
        self.assertEqual(len(posts), 1)
        self.assertIn("pubspec.yaml", posts[0][1]["body"])
        self.assertIn(("merge", "--abort"), commands)

    def test_existing_pr_is_not_duplicated(self):
        calls, commands = self.simulate(existing=True)
        self.assertFalse(any(method == "POST" for _, method, _ in calls))
        self.assertFalse(any(command[0] == "switch" for command in commands))


if __name__ == "__main__":
    unittest.main()
