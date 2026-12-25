"""Acceptance tests for ws0 task 6. Run from anywhere:

    python3 Tests/AppAcceptanceTests/Scripts/test_task6_project.py -v

Builds the app twice: Debug for the simulator, then Release for a device without signing. Both share one
temporary build folder, which is deleted at the end, to use little disk space.
"""

import json
import pathlib
import plistlib
import re
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[3]
PROJECT = ROOT / "Nightcue.xcodeproj"
APP_ID = "com.rynjung.nightcue"
GROUP = "group.com.rynjung.nightcue"
GROUPS_KEY = "com.apple.security.application-groups"
HEALTH_KEY = "com.apple.developer.healthkit"


def run(*args, timeout=900):
    return subprocess.run(
        [str(a) for a in args], cwd=ROOT, capture_output=True, text=True, timeout=timeout
    )


def plist(path):
    with open(path, "rb") as file:
        return plistlib.load(file)


class Project(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.temp.cleanup)
        kinds = {
            "Debug": ["generic/platform=iOS Simulator"],
            "Release": ["generic/platform=iOS", "CODE_SIGNING_ALLOWED=NO"],
        }
        folder = pathlib.Path(cls.temp.name)
        cls.apps, cls.logs = {}, {}
        for name, (destination, *settings) in kinds.items():
            result = run(
                "xcodebuild", "build", "-project", PROJECT, "-scheme", "Nightcue",
                "-configuration", name, "-destination", destination, "-derivedDataPath", folder,
                "ARCHS=arm64", "COMPILER_INDEX_STORE_ENABLE=NO", *settings,
            )  # fmt: skip
            cls.logs[name] = result.stdout + result.stderr
            if result.returncode != 0:
                raise AssertionError(f"{name}:\n{cls.logs[name][-4000:]}")
            cls.apps[name] = next(folder.glob(f"Build/Products/{name}-*/Nightcue.app"))

    def extension(self, name):
        found = list(self.apps[name].glob("PlugIns/*.appex"))
        self.assertEqual(len(found), 1, "expected one extension")
        return found[0]

    def settings(self, target):
        result = run("xcodebuild", "-project", PROJECT, "-target", target, "-showBuildSettings", "-json")
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)[0]["buildSettings"]

    def targets(self):
        result = run("xcodebuild", "-project", PROJECT, "-list", "-json")
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)["project"]["targets"]

    # Task 14a. Apple's texts disagree on where an action runs that the app and an extension both contain. A stop in the
    # extension would find no tracker, and the study loop would play on. So only the app has them until ws1's trial 7a.
    def test_only_the_app_has_the_study_actions(self):
        apps = ["GoogleDocs", "Quizlet", "GoodNotes", "Paper"]
        actions = [f"{verb}{app}Session" for verb in ["Start", "Stop"] for app in apps]
        for name, app in self.apps.items():
            with self.subTest(name):
                known = (app / "Metadata.appintents/extract.actionsdata").read_text()
                missing = [action for action in actions if f'"{action}"' not in known]
                self.assertEqual(missing, [], "iOS doesn't learn of these")
                extension = self.extension(name)
                found = [
                    file.name
                    for file in extension.rglob("*")
                    if file.is_file() and any(action.encode() in file.read_bytes() for action in actions)
                ]
                self.assertEqual(found, [], "the extension contains study actions")

    # Task 14a. No test in the app can see these lines: without the first an action ends the app, without the second the
    # study sound stays refused after a night that iOS cut short. What they do was tried by hand on the simulator.
    def test_the_app_registers_its_actions_and_notes_that_it_was_opened(self):
        code = {
            file.name: re.sub(r"//.*", "", file.read_text()) for file in (ROOT / "App").glob("*.swift")
        }
        app = code["NightcueApp.swift"]
        self.assertRegex(app, r"(?m)^    init\(\) \{\s*AppRoot\.register\(\)")
        opened = r"AppRoot\.sceneChanged\(to: phase, in: AppRoot\.data\)"
        self.assertRegex(app, r"\.onChange\(of: phase, initial: true\)[^}]*" + opened)
        # One of each, and the data in the folder that the other tests look at.
        everything = "\n".join(code.values())
        self.assertEqual(re.findall(r"\bAppData\((.*?),", everything), ["folder: folder"])
        # With the clock of the tracker, as they compare their times. Left out, it would still compile.
        self.assertEqual(re.findall(r"\bTrackerAccess\b\s*([({][^)\n]*)", everything), ["(uptime: uptime"])

    def test_scheme_is_shared(self):
        path = "Nightcue.xcodeproj/xcshareddata/xcschemes/Nightcue.xcscheme"
        self.assertEqual(run("git", "ls-files", path).stdout.strip(), path)

    def test_app_info(self):
        for name, app in self.apps.items():
            with self.subTest(name):
                info = plist(app / "Info.plist")
                self.assertEqual(info["CFBundleIdentifier"], APP_ID)
                self.assertEqual(info["MinimumOSVersion"], "26.5")
                self.assertEqual(info["UIBackgroundModes"], ["audio"])
                for key in ["NSMicrophoneUsageDescription", "NSHealthShareUsageDescription"]:
                    self.assertGreater(len(info.get(key, "").split()), 4, key)

    def test_extension_info(self):
        for name in self.apps:
            with self.subTest(name):
                info = plist(self.extension(name) / "Info.plist")
                self.assertTrue(info["CFBundleIdentifier"].startswith(APP_ID + "."))
                self.assertEqual(info["MinimumOSVersion"], "26.5")
                self.assertEqual(
                    info["NSExtension"]["NSExtensionPointIdentifier"], "com.apple.widgetkit-extension"
                )

    def test_entitlements(self):
        found = {}
        for target in self.targets():
            settings = self.settings(target)
            if path := settings.get("CODE_SIGN_ENTITLEMENTS"):
                found[settings["PRODUCT_BUNDLE_IDENTIFIER"]] = plist(ROOT / path)
        app = found.pop(APP_ID)
        self.assertEqual(app, {GROUPS_KEY: [GROUP], HEALTH_KEY: True})
        # The extension shares the data but never reads health data.
        self.assertEqual(list(found.values()), [{GROUPS_KEY: [GROUP]}])

    def test_privacy_manifests(self):
        for name, app in self.apps.items():
            for bundle in [app, self.extension(name)]:
                with self.subTest(name, bundle=bundle.name):
                    built = plist(bundle / "PrivacyInfo.xcprivacy")
                    self.assertIs(built["NSPrivacyTracking"], False)

    def test_swift_settings(self):
        for target in self.targets():
            with self.subTest(target):
                settings = self.settings(target)
                self.assertEqual(settings["SWIFT_VERSION"].split(".")[0], "6")
                self.assertEqual(settings["IPHONEOS_DEPLOYMENT_TARGET"], "26.5")
                self.assertEqual(settings["TARGETED_DEVICE_FAMILY"], "1")

    def test_release_contains_no_fakes(self):
        app = self.apps["Release"]
        programs = [app / "Nightcue", *app.glob("Frameworks/*.framework/*"), *app.rglob("*.dylib")]
        programs += [self.extension("Release") / self.extension("Release").stem]
        for path in programs:
            if not path.is_file() or path.suffix == ".plist":
                continue
            # Without debug information, which names every source folder even if nothing came from it.
            copy = pathlib.Path(self.temp.name) / "stripped"
            result = run("strip", "-S", "-x", path, "-o", copy)
            self.assertEqual(result.returncode, 0, result.stderr)
            found = re.findall(
                rb"NightcueTestSupport|Fake(?:Night|Study|Sleep|Cue|Clock)\w*", copy.read_bytes()
            )
            self.assertEqual(sorted(set(found)), [], path.name)

    def test_no_warnings(self):
        for name, log in self.logs.items():
            with self.subTest(name):
                # Xcode prints this one for every module without App Intents.
                known = "Metadata extraction skipped. No AppIntents.framework dependency found."
                found = [x for x in log.splitlines() if "warning:" in x and known not in x]
                self.assertEqual(found, [])

    def test_team_stays_out_of_the_repo(self):
        # Also DevelopmentTeam, the [sdk=...] form, and the list of teams in a project.
        pattern = r"(DEVELOPMENT_?TEAM|TEAM_?ID).{0,40}[=:][^A-Z0-9]{0,4}[A-Z0-9]{10}([^A-Z0-9]|$)"
        found = run("git", "grep", "-n", "-i", "-E", pattern, "--", "Nightcue.xcodeproj", "Config")
        self.assertEqual(found.stdout, "")
        self.assertEqual(run("git", "check-ignore", "-q", "Config/Local.xcconfig").returncode, 0)


if __name__ == "__main__":
    unittest.main()
