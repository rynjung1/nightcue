"""Acceptance tests for ws0 task 7. Run from anywhere:

    python3 Tests/AppAcceptanceTests/Scripts/test_task7_ci.py -v

These read the workflow file only. That the checks really pass on GitHub is shown by the runs there.
"""

import os
import pathlib
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[3]
WORKFLOW = ROOT / ".github" / "workflows" / "ci.yml"


class Workflow(unittest.TestCase):
    def setUp(self):
        lines = WORKFLOW.read_text().splitlines()
        self.text = "\n".join(line for line in lines if not line.strip().startswith("#"))
        # Joined, so that a command may be split over lines.
        self.flat = re.sub(r"\s+", " ", re.sub(r"\\\n", " ", self.text))

    def test_runs_for_pull_requests_and_main(self):
        self.assertRegex(self.text, r"(?m)^\s+pull_request:")
        self.assertRegex(self.text, r"(?m)^\s+push:")
        self.assertNotIn("pull_request_target", self.text)

    def test_every_push_to_main_is_checked(self):
        # Runs in one group replace each other, also while they wait. Each push to main needs its own.
        for group in re.findall(r"group: *(.+)", self.text):
            self.assertIn("github.run_id", group)

    def test_versions_are_pinned(self):
        self.assertEqual(set(re.findall(r"runs-on: *(\S+)", self.text)), {"macos-26"})
        self.assertRegex(self.text, r"DEVELOPER_DIR: *\S*/Applications/Xcode_26\.6\.app")
        for use in re.findall(r"uses: *(\S+)", self.text):
            self.assertRegex(use, r"^actions/[\w/-]+@[0-9a-f]{40}$")

    def test_has_no_write_access_or_secrets(self):
        self.assertRegex(self.text, r"(?m)^permissions:\s*\n\s+contents: read\s*$")
        self.assertNotRegex(self.text, r": *write\b")
        self.assertNotIn("secrets.", self.text)

    def test_failures_are_not_hidden(self):
        for hidden in ["continue-on-error", "|| true", "|| :", "set +e"]:
            self.assertNotIn(hidden, self.text)
        # `shell: bash` stops at the first failure, also inside a pipe. The default does not.
        self.assertRegex(self.text, r"(?m)^defaults:\s*\n\s+run:\s*\n\s+shell: bash\s*$")
        jobs = len(re.findall(r"runs-on:", self.text))
        self.assertEqual(len(re.findall(r"timeout-minutes:", self.text)), jobs)

    def test_runs_every_check(self):
        section = (ROOT / "CLAUDE.md").read_text().split("## Verify")[1].split("```")[1]
        commands = [
            line.split(" (from ")[0].replace("<your simulator>", "NC-ws0").strip()
            for line in section.splitlines() if line.strip()
        ]  # fmt: skip
        self.assertEqual(len(commands), 5)
        for command in commands:
            with self.subTest(command):
                self.assertIn(re.sub(r"['\"]", "", command), re.sub(r"['\"]", "", self.flat))
        self.assertIn("scripts/make-simulators.sh", self.flat)
        self.assertIn("scripts/check-imports.sh", self.flat)
        self.assertIn("scripts/check-privacy.sh", self.flat)
        folder = ROOT / "Tests/AppAcceptanceTests/Scripts"
        for script in sorted(folder.glob("test_*.py")):
            self.assertIn(script.name, self.flat)

    def test_warnings_in_shared_fail(self):
        for package in ["Packages/Shared", "Tools/replay"]:
            with self.subTest(package):
                self.assertRegex(
                    self.flat, rf"swift test --package-path {package} -Xswiftc -warnings-as-errors"
                )


class StartScript(unittest.TestCase):
    """scripts/ws.sh, with a stand-in for `claude` that only writes down what it was given."""

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = pathlib.Path(temp.name).resolve() / "repo"
        for path in ["scripts", "docs/prompts", "docs/workstreams/ws2-audio.md"]:
            target = self.root / path
            target.parent.mkdir(parents=True, exist_ok=True)
            source = ROOT / path
            (shutil.copytree if source.is_dir() else shutil.copy)(source, target)
        subprocess.run(["git", "init", "-q", self.root], check=True)
        self.bin = self.root.parent / "bin"
        self.bin.mkdir()
        self.calls = self.root.parent / "calls"
        stand_in = self.bin / "claude"
        stand_in.write_text('#!/bin/sh\npwd >"$CALLS"\nprintf "%s\\0" "$@" >>"$CALLS"\n')
        stand_in.chmod(0o755)

    def git(self, *args, folder=None):
        result = subprocess.run(
            ["git", "-C", folder or self.root, "-c", "user.name=Test", "-c", "user.email=t@example.invalid",
             "-c", "commit.gpgsign=false", *args], capture_output=True, text=True, timeout=30,
        )  # fmt: skip
        return result.stdout.strip()

    def start(self, *args, folder=None):
        path = f"{self.bin}{os.pathsep}{os.environ['PATH']}"
        return subprocess.run(
            [self.root / "scripts/ws.sh", *args], cwd=folder or self.root / "docs", capture_output=True,
            text=True, timeout=30, env={**os.environ, "PATH": path, "CALLS": str(self.calls)},
        )  # fmt: skip

    def test_starts_both_roles(self):
        for role in ["mgr", "impl"]:
            with self.subTest(role):
                result = self.start("ws2-audio", role)
                self.assertEqual(result.returncode, 0, result.stderr)
                folder, given = self.calls.read_text().split("\n", 1)
                self.assertEqual(pathlib.Path(folder).resolve(), self.root)
                *options, prompt = given.rstrip("\0").split("\0")
                self.assertEqual(
                    options, ["--worktree", "ws2-audio", "--name", f"ws2-audio-{role}"]
                )
                self.assertIn("ws2-audio", prompt)
                self.assertNotIn("{{", prompt)
                self.assertChecksEveryPush()

    def assertChecksEveryPush(self):
        # The main folder's hook, by its full path. Claude Code rewrites a relative path when it makes a
        # worktree, and git looks for a relative one in the worktree that pushes, which may not have it.
        self.assertEqual(self.git("config", "core.hooksPath"), str(self.root / "scripts/hooks"))

    def test_uses_the_main_folders_hook_when_started_from_a_worktree(self):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "start")
        other = self.root.parent / "other"
        self.git("worktree", "add", "-q", other)
        self.assertEqual(self.start("ws2-audio", "mgr", folder=other).returncode, 0)
        self.assertChecksEveryPush()

    def test_does_not_start_when_pushes_would_go_unchecked(self):
        hook = self.root / "scripts/hooks/pre-push"
        for name, spoil in {
            "not executable": lambda: hook.chmod(0o644),
            "missing": lambda: shutil.rmtree(hook.parent),
        }.items():
            with self.subTest(name):
                spoil()
                result = self.start("ws2-audio", "mgr")
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("scripts/hooks/pre-push", result.stderr)
                self.assertFalse(self.calls.exists())

    def test_refuses_wrong_arguments(self):
        for args in [[], ["ws2-audio"], ["ws2-audio", "boss"], ["ws9-nothing", "mgr"]]:
            with self.subTest(args):
                self.assertNotEqual(self.start(*args).returncode, 0)
                self.assertFalse(self.calls.exists())


if __name__ == "__main__":
    unittest.main()
