"""Acceptance check for ws1 tasks 1 and 1b, the spike S1. Run from anywhere:

    python3 docs/workstreams/ws1-sessions-s1-check.py -v

It builds the spike for the simulator in a temporary folder. What the spike shows on an iPhone, only Ryan's trials can tell.
It never prints a team ID.
"""

import json
import pathlib
import plistlib
import re
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SPIKE = ROOT / "Spikes" / "S1-intent-audio"
PROJECT = SPIKE / "S1IntentAudio.xcodeproj"
SCHEME = "S1IntentAudio"
LOCAL = ROOT / "Config" / "Local.xcconfig"
TEAM = re.compile(r"^\s*DEVELOPMENT_TEAM\s*=\s*(\S+)", re.M)


def run(*args, timeout=900):
    return subprocess.run(
        [str(a) for a in args], cwd=ROOT, capture_output=True, text=True, timeout=timeout
    )


def swift_text():
    return "\n".join(p.read_text() for p in sorted(SPIKE.rglob("*.swift")))


class Source(unittest.TestCase):
    def setUp(self):
        self.assertTrue(PROJECT.is_dir(), "the spike's project is missing")

    def test_privacy_check_passes(self):
        result = run("scripts/check-privacy.sh")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_team_comes_only_from_the_ignored_file(self):
        project = (PROJECT / "project.pbxproj").read_text()
        self.assertFalse("DEVELOPMENT_TEAM" in project, "the project file sets a team")
        if not LOCAL.exists():
            self.skipTest("no Config/Local.xcconfig here")
        found = TEAM.search(LOCAL.read_text())
        self.assertTrue(found is not None, "Config/Local.xcconfig sets no team")
        settings = run(
            "xcodebuild", "-project", PROJECT, "-scheme", SCHEME,
            "-destination", "generic/platform=iOS", "-showBuildSettings",
        )
        self.assertEqual(settings.returncode, 0, "xcodebuild could not read the settings")
        used = TEAM.search(settings.stdout)
        # assertTrue, so that a failure doesn't print either value.
        self.assertTrue(used is not None and used[1] == found[1], "the team file is not used")

    def test_no_microphone(self):
        for word in ("inputNode", "playAndRecord", "requestRecordPermission", "AVCapture"):
            self.assertFalse(word in swift_text(), f"{word} is used")

    def test_no_entitlements(self):
        self.assertEqual([p.name for p in SPIKE.rglob("*.entitlements")], [])

    def test_log_is_left_out_of_backups(self):
        self.assertIn("isExcludedFromBackup", swift_text())

    def test_declares_no_intents_package(self):
        # Task 1b: with it, the simulator lists none of the app's actions, though the built metadata looks complete.
        self.assertIsNone(re.search(r":\s*(?:AppIntents\.)?AppIntentsPackage\b", swift_text()))


class Build(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not PROJECT.is_dir():
            raise AssertionError("the spike's project is missing")
        temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(temp.cleanup)
        result = run(
            "xcodebuild", "build", "-project", PROJECT, "-scheme", SCHEME,
            "-destination", "generic/platform=iOS Simulator",
            "-derivedDataPath", temp.name, "CODE_SIGNING_ALLOWED=NO",
        )
        if result.returncode != 0:
            raise AssertionError("the build failed:\n" + result.stdout[-3000:])
        apps = list(pathlib.Path(temp.name).glob("Build/Products/*/*.app"))
        if len(apps) != 1:
            raise AssertionError(f"expected one app, found {len(apps)}")
        cls.app = apps[0]
        cls.info = plistlib.loads((cls.app / "Info.plist").read_bytes())

    def test_only_background_audio(self):
        self.assertEqual(self.info.get("UIBackgroundModes"), ["audio"])

    def test_asks_for_no_permission(self):
        self.assertEqual([k for k in self.info if k.endswith("UsageDescription")], [])

    def test_is_a_separate_app(self):
        self.assertEqual(self.info["CFBundleIdentifier"], "com.rynjung.nightcue.s1")
        self.assertEqual(self.info["MinimumOSVersion"], "26.5")

    def test_shortcuts_can_find_the_intents(self):
        found = "".join(p.read_text() for p in self.app.rglob("extract.actionsdata"))
        for name in ("S1StartIntent", "S1StopIntent"):
            self.assertTrue(name in found, f"{name} is not in the app's intent metadata")



class DeviceBuilds(unittest.TestCase):
    """Task 1b: what Shortcuts gets to read, in builds for an iPhone. Unsigned, so this needs no team."""

    def check(self, scheme, expected):
        with tempfile.TemporaryDirectory() as temp:
            result = run(
                "xcodebuild", "build", "-project", PROJECT, "-scheme", scheme,
                "-destination", "generic/platform=iOS",
                "-derivedDataPath", temp, "CODE_SIGNING_ALLOWED=NO",
            )
            self.assertEqual(result.returncode, 0, f"{scheme} did not build")
            apps = list(pathlib.Path(temp).glob("Build/Products/*-iphoneos/*.app"))
            self.assertEqual(len(apps), 1)
            info = plistlib.loads((apps[0] / "Info.plist").read_bytes())
            data = json.loads((apps[0] / "Metadata.appintents/extract.actionsdata").read_text())
        self.assertEqual(info["CFBundleIdentifier"], "com.rynjung.nightcue.s1")
        self.assertGreater(int(info["CFBundleVersion"]), 1)
        self.assertEqual(set(data["actions"]), expected)
        self.assertTrue(all(a["isDiscoverable"] for a in data["actions"].values()))
        shortcuts = json.dumps(data["autoShortcuts"])
        for name in ("S1StartIntent", "S1StopIntent"):
            self.assertIn(name, shortcuts)

    def test_with_the_package_intent(self):
        self.check(SCHEME, {"S1StartIntent", "S1StopIntent", "S1StartFromPackageIntent"})

    def test_without_the_package_intent(self):
        self.check(SCHEME + "NoPackage", {"S1StartIntent", "S1StopIntent"})


if __name__ == "__main__":
    unittest.main()
