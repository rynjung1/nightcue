"""Acceptance tests for scripts/check-privacy.sh and the check before each push (ws0 tasks 17 and 18). Run from anywhere:

    python3 Tests/AppAcceptanceTests/Scripts/test_task17_privacy.py -v

Each fault is planted alone in a small copy of the folder layout. The privacy manifests are tested on the
built app, in test_task6_project.py: here only their contents.
"""

import os
import pathlib
import plistlib
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[3]
SCRIPT = ROOT / "scripts/check-privacy.sh"
AUDIO = "Packages/Features/Sources/NightcueAudio/Engine.swift"
# In two halves, here and below, so that this file doesn't contain anything that the check refuses.
TEAM = "A1B2C" + "3D4E5"
LETTERS = "QWERT" + "ZUIOP"
IPHONE = "00008110-" + "001A2B3C4D5E6F70"
DEVICE = "1B2C3D4E-5F60-" + "4A7B-8C9D-0E1F2A3B4C5D"
NIGHT = '{"lightsOut": %s, "cues": [], "stops": [], "health' + 'Stages": []}\n'

CLEAN = {
    AUDIO: "import AVFAudio\nlet file = try AVAudioFile(forReading: url)\n",
    "App/App.swift": "// See https://developer.apple.com/documentation\nimport SwiftUI\n",
    "WidgetExtension/Widgets.swift": "/* https://apple.com /* nested */ URLSession */\nimport WidgetKit\n",
    "Packages/Shared/Sources/NightcueCore/Core.swift": "import Foundation\nlet limit = 1_000_000\n",
}

# Every line is a leak of its own.
FAULTS = {
    "network": [
        "import Network",
        "@preconcurrency import Network",
        "import class Network.NWConnection",
        "import `Network`",
        "import Foundation; import Network",
        "/* why */ import Network",
        "import NetworkExtension",
        "import CFNetwork",
        "import MultipeerConnectivity",
        "import WebKit",
        "let task = URLSession.shared",
        "let session = Foundation.URLSession(configuration: .ephemeral)",
        "let request = URLRequest(url: address)",
        'let text = "\\(URLSession.shared)"',
        "let picture = AsyncImage(url: address)",
        "let link = socket(AF_INET, SOCK_STREAM, 0)",
        "var address = sockaddr_in6()",
        'let host = gethostbyname("example.com")',
        "import WatchConnectivity",
        "import CoreBluetooth",
        "activity.isEligibleForHandoff = true",
    ],
    "web address": [
        'let address = "https://example.com"',
        'let address = "http://example.com"',
        'let address = "HTTPS://example.com"',
        'let address = #"https://example.com"#',
        'let address = """\n    https://example.com\n    """',
        'let text = "Source:\\nhttps://example.com"',
        'let trick = "/*"; let address = "https://example.com" // */',
    ],
    "recording": [
        "let recorder = try AVAudioRecorder(url: url, settings: [:])",
        "let file = try AVAudioFile(forWriting: url, settings: [:])",
        "let file = try AVAudioFile(\n    forWriting: url, settings: [:])",
        "let file: AVAudioFile = try .init(forWriting: url, settings: [:])",
        "ExtAudioFileWrite(file, count, buffers)",
        "ExtAudioFileCreateWithURL(url, type, format, nil, 0, &file)",
        "AudioFileCreateWithURL(url, type, format, flags, &file)",
        "let writer = try AVAssetWriter(url: url, fileType: .m4a)",
        "import Speech",
    ],
    "cloud": [
        "import CloudKit",
        "let box = CKContainer.default()",
        "let config = ModelConfiguration(cloudKitDatabase: .automatic)",
        'let config = ModelConfiguration(cloudKitDatabase: .private("x"))',
        "let store = NSUbiquitousKeyValueStore.default",
    ],
    # Other apps can read what is shared or copied, and the system log can leave the phone in a diagnosis file.
    "sharing": [
        "UIPasteboard.general.string = name",
        "let link = ShareLink(item: name)",
        "let sheet = UIActivityViewController(activityItems: [name], applicationActivities: nil)",
    ],
    "logging": [
        "print(name)",
        "debugPrint(name)",
        "dump(name)",
        'NSLog("%@", name)',
        'let log = Logger(subsystem: "nightcue", category: "night")',
        'os_log("%@", name)',
    ],
    "file protection": [
        "try data.write(to: url, options: .completeFileProtection)",
        "try data.write(to: url, options: .completeFileProtectionUnlessOpen)",
        "try data.write(to: url, options: .noFileProtection)",
        "let kind = FileProtectionType.complete",
        "let kind = FileProtectionType.completeUnlessOpen",
        "let kind = FileProtectionType.none",
        "let kind = URLFileProtection.complete",
        "values.fileProtection = .complete",
        "let options = [NSPersistentStoreFileProtectionKey: NSFileProtectionComplete]",
    ],
    # Each of these compiles. The part before URLSession only looks like the start of a comment.
    "hidden code": [
        "// note\rlet task = URLSession.shared",
        'let a = #"\\#([#"a"#].joined()) // "#; let task = URLSession.shared',
        'let a = "\\("/*")"; let task = URLSession.shared // */',
        'let a = #"\\"/*"#; let task = URLSession.shared /* */',
        "let a = #/ /* /#\nlet task = URLSession.shared\n// */",
        'let a = """\n /*\n """\nlet task = URLSession.shared\n/* */',
        "/* /* */ */ let task = URLSession.shared",
    ],
    "team ID": [
        f'let team = "{TEAM}"',
        f"// signed by {TEAM}",
        f'let group = "{TEAM}.com.rynjung.nightcue"',
        f'let team = "{LETTERS}"',
    ],
}

ALLOWED = [
    "import NaturalLanguage",
    "let isNetworkNeeded = false",
    "let config = ModelConfiguration(cloudKitDatabase: .none)",
    "try data.write(to: url, options: .completeFileProtectionUntilFirstUserAuthentication)",
    "let kind = FileProtectionType.completeUntilFirstUserAuthentication",
    "let kind = URLFileProtection.completeUntilFirstUserAuthentication",
    "let file: AVAudioFile",
    'let link = URL(string: "shortcuts://")',
    "let count = 1234567890",
    "// print(name)",
    "let blueprint = sprint(3)",
    "func printable() {}",
]


class Repo(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = pathlib.Path(temp.name).resolve()
        for path, text in CLEAN.items():
            self.write(path, text)

    def write(self, path, text):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text)
        return target

    def check(self, *args):
        return subprocess.run(
            [SCRIPT, *(args or [self.root])], cwd=self.root, capture_output=True, text=True, timeout=60
        )

    def assertCaught(self, path, line):
        result = self.check()
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 1, output)
        self.assertIn(f"{path}:{line}", output)
        return output


class Privacy(Repo):
    def test_this_repo_is_clean(self):
        result = self.check(ROOT)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_clean_code_passes(self):
        for code in ALLOWED:
            with self.subTest(code):
                self.write(AUDIO, code + "\n")
                result = self.check()
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_every_fault_is_caught(self):
        for kind, lines in FAULTS.items():
            for code in lines:
                with self.subTest(kind, code=code.replace(TEAM, "<id>")):
                    self.write(AUDIO, "import Foundation\n" + code + "\n")
                    result = self.check()
                    output = result.stdout + result.stderr
                    self.assertEqual(result.returncode, 1, output)
                    self.assertIn(f"{AUDIO}:", output)

    def test_every_folder_is_checked(self):
        folders = [
            "App", "App/Night", "WidgetExtension", "Packages/Shared/Sources/NightcuePolicy",
            "Packages/Features/Sources/NightcueUI", "Spikes/S2-night-audio/Sources", "Tools/replay",
            "Somewhere/New",
        ]  # fmt: skip
        for folder in folders:
            with self.subTest(folder):
                path = f"{folder}/Leak.swift"
                target = self.write(path, "import Foundation\n\nimport Network\n")
                self.assertCaught(path, 3)
                target.unlink()

    def test_tests_may_name_forbidden_things(self):
        for folder in ["Packages/Features/Tests/NightcueAudioTests", "Tests/AppAcceptanceTests"]:
            self.write(f"{folder}/Some.swift", 'import Network\nlet address = "https://example.com"\n')
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_team_id_is_caught_in_any_file(self):
        for path in [
            "Nightcue.xcodeproj/project.pbxproj", "docs/log.md", "Config/Base.xcconfig", "ci.yml",
            "Packages/Features/Tests/NightcueUITests/Some.swift",
        ]:  # fmt: skip
            with self.subTest(path):
                target = self.write(path, f"\nDEVELOPMENT_TEAM = {TEAM};\n")
                self.assertCaught(path, 2)
                target.unlink()

    def test_tools_and_spikes_may_print(self):
        for path in ["Tools/replay/main.swift", "Spikes/S2-night-audio/App.swift"]:
            self.write(path, 'print("3 cues")\n')
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_sound_and_data_files_are_refused(self):
        for path in [
            "Spikes/S2-night-audio/night.caf", "Spikes/S2-night-audio/levels.json", "Spikes/S1/night.csv",
            "Fixtures/night.wav", "Fixtures/nights/night.m4a", "App/default.store", "App/default.store-wal",
            "notes/night.sqlite", "night.MP3", "Packages/Features/Tests/NightcueAudioTests/room.aiff",
            "Packages/Features/Sources/NightcueSensing/night.jsonl",
        ]:  # fmt: skip
            with self.subTest(path):
                target = self.write(path, "")
                self.assertCaught(path, 1)
                target.unlink()

    def test_our_own_sounds_and_made_up_nights_pass(self):
        for path in [
            "Packages/Features/Sources/NightcueAudio/Resources/sig-01.caf", "Fixtures/nights/calm.json",
            "App/Assets.xcassets/Contents.json", "App/Assets.xcassets/AppIcon.appiconset/Contents.json",
        ]:  # fmt: skip
            self.write(path, "{}")
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_packages_from_the_internet_are_refused(self):
        path = "Nightcue.xcodeproj/project.pbxproj"
        self.write(path, "{\n\tisa = XCRemoteSwiftPackageReference;\n}\n")
        self.assertCaught(path, 2)

    def test_line_numbers_after_comments_and_other_line_ends(self):
        self.write(AUDIO, "/* one\r\n two */\r// three\nimport Network\n")
        self.assertCaught(AUDIO, 4)

    def test_in_a_git_checkout_new_files_count_and_ignored_files_do_not(self):
        self.write(".gitignore", "Config/Local.xcconfig\nrecordings/\n")
        self.write("Config/Local.xcconfig", f"DEVELOPMENT_TEAM = {TEAM}\n")
        self.write("Spikes/S2-night-audio/recordings/night.caf", "")
        self.write("App/Tracked.swift", "import Network\n")
        subprocess.run(["git", "init", "-q", self.root], check=True)
        subprocess.run(["git", "-C", self.root, "add", "App/Tracked.swift"], check=True)
        self.write("App/New.swift", "import WebKit\n")
        self.assertCaught("App/Tracked.swift", 1)
        output = self.assertCaught("App/New.swift", 1)
        self.assertNotIn("Local.xcconfig", output)
        self.assertNotIn("night.caf", output)

    def test_ordinary_words_pass_outside_swift(self):
        self.write("Nightcue.xcodeproj/project.pbxproj", "ATTRIBUTES = AC0000000000000000000022;\n")
        self.assertEqual(self.check().returncode, 0)

    def test_the_team_id_is_never_printed(self):
        # The logs on GitHub are public.
        self.write(AUDIO, f'let team = "{TEAM}"\n')
        self.assertNotIn(TEAM, self.assertCaught(AUDIO, 1))

    def test_a_team_id_in_a_file_name_is_caught_and_never_printed(self):
        for team in [TEAM, LETTERS]:
            for text in ["", "<key>com.apple.developer.icloud-services</key>\n"]:
                with self.subTest(letters_only=team == LETTERS, text=text):
                    target = self.write(f"Config/{team}.com.rynjung.nightcue.plist", text)
                    result = self.check()
                    self.assertEqual(result.returncode, 1)
                    self.assertNotIn(team, result.stdout + result.stderr)
                    target.unlink()

    def test_the_ignored_config_file_is_left_alone(self):
        self.write("Config/Local.xcconfig", f"DEVELOPMENT_TEAM = {TEAM}\n")
        self.assertEqual(self.check().returncode, 0)

    def test_entitlements_allow_no_cloud_and_no_stricter_protection(self):
        for key in [
            "com.apple.developer.icloud-services", "com.apple.developer.icloud-container-identifiers",
            "com.apple.developer.ubiquity-kvstore-identifier", "com.apple.developer.default-data-protection",
        ]:  # fmt: skip
            with self.subTest(key):
                path = "App/Nightcue.entitlements"
                self.write(path, f"<plist><dict>\n<key>{key}</key>\n<string>x</string></dict></plist>\n")
                self.assertCaught(path, 2)

    def test_reports_when_it_could_not_check(self):
        with tempfile.TemporaryDirectory() as empty:
            self.assertEqual(self.check(empty).returncode, 2)
            self.assertEqual(self.check(pathlib.Path(empty) / "missing").returncode, 2)


class NightData(Repo):
    """Task 20: a real night must not get in under another name, in text, or as another kind of file."""

    def git(self, *args):
        subprocess.run(["git", "-C", self.root, *args], check=True, capture_output=True)

    def commit_all(self):
        self.git("init", "-q")
        self.git("add", "-A")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "-m", "work")

    def test_only_known_kinds_of_files_pass(self):
        for path in [
            "docs/night.txt", "night.log", "Spikes/S3/levels", "Spikes/S3/night.plist.bak", "App/night.webarchive",
            "Packages/Shared/Tests/NightcueCoreTests/night.txt", "App/upload.c", "App/upload.m", "App/upload.mm",
            "App/upload.h", "App/upload.cpp", "App/upload.js", "docs/screen.heic", ".gitmodules",
        ]:  # fmt: skip
            with self.subTest(path):
                target = self.write(path, "a\n")
                self.assertCaught(path, 1)
                target.unlink()

    def test_the_kinds_this_project_uses_pass(self):
        for path in [
            "README.md", "LICENSE", ".gitignore", ".gitattributes", ".swift-format", ".github/workflows/ci.yml",
            "scripts/ws.sh", "scripts/hooks/pre-push", "Tests/Scripts/test_a.py", "Config/Base.xcconfig",
            "App/Info.plist", "App/PrivacyInfo.xcprivacy", "App/Nightcue.entitlements", "App/Text.xcstrings",
            "Nightcue.xcodeproj/project.pbxproj", "Nightcue.xcodeproj/xcshareddata/xcschemes/Nightcue.xcscheme",
            "Nightcue.xcodeproj/project.xcworkspace/contents.xcworkspacedata",
        ]:  # fmt: skip
            self.write(path, "a\n")
        (self.root / "App/Assets.xcassets").mkdir(parents=True)
        (self.root / "App/Assets.xcassets/icon.png").write_bytes(b"\x89PNG\r\n\x1a\n\0\0\xff")
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_bytes_that_are_no_text_are_refused(self):
        for path in ["docs/night.md", "App/Info.plist", "Fixtures/nights/calm.json"]:
            for data in [b"bplist00\0\1\2", b"\x1f\x8b\x08\xff\xfe"]:
                with self.subTest(path, data=data):
                    target = self.write(path, "")
                    target.write_bytes(data)
                    self.assertCaught(path, 1)
                    target.unlink()

    def test_a_saved_night_is_caught_in_any_text(self):
        for path in ["docs/log.md", "App/Night.swift", "Spikes/S3/App.swift", "scripts/ws.sh"]:
            for key in ["healthStages", "pDeep", "cuePlaying"]:
                for text in [f'{{"{key}": 1}}', f'{{"{key}" : 1}}', f'let a = "{{\\"{key}\\":1}}"']:
                    with self.subTest(path, text=text):
                        target = self.write(path, "\n" + text + "\n")
                        self.assertCaught(path, 2)
                        target.unlink()

    def test_made_up_nights_in_tests_and_the_names_alone_pass(self):
        for path in [
            "Packages/Shared/Tests/NightcueCoreTests/Some.swift", "Tests/AppAcceptanceTests/Some.swift",
            "Tools/replay/Tests/ReplayReportTests/Some.swift",
        ]:  # fmt: skip
            self.write(path, 'let night = #"{"p' + 'Deep": 0.5}"#\n')
        self.write("docs/log.md", 'A saved night has `pDeep` and "healthStages".\n')
        self.write("App/Night.swift", "let estimate = SleepEstimate(pDeep: 0.5)\n")
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_a_night_from_2026_or_later_is_no_made_up_night(self):
        # Core saves a time as seconds since 2001, which passes 788,918,400 as 2026 begins (UTC).
        path = "Fixtures/nights/calm.json"
        for time in ["788918400", "820000000.25", "8.2e8", "1798000000", '"2026-12-24T23:10:00Z"', '"2031-01-01"']:
            with self.subTest(time):
                self.write(path, "\n" + NIGHT % time)
                self.assertCaught(path, 2)
        for time in ["700000000", "788918399.5", '"2023-03-09T23:10:00Z"']:
            with self.subTest(time):
                self.write(path, "\n" + NIGHT % time)
                self.assertEqual(self.check().returncode, 0)

    def test_an_iphones_identifier_is_caught_and_never_printed(self):
        for path in ["docs/log.md", "scripts/run.sh", "Packages/Shared/Tests/NightcueCoreTests/Some.swift"]:
            for text in [IPHONE, IPHONE.lower()]:
                with self.subTest(path):
                    target = self.write(path, f"\nid={text}\n")
                    self.assertNotIn(text, self.assertCaught(path, 2))
                    target.unlink()

    def test_an_identifier_joined_to_a_word_is_caught_and_never_printed(self):
        for word in ["udid", "device", "0"]:
            with self.subTest(word):
                target = self.write("docs/log.md", f"\n{word}{IPHONE}\n")
                self.assertNotIn(IPHONE, self.assertCaught("docs/log.md", 2))
                target.unlink()
                # The bytes break a second rule, whose message names the file.
                target = self.write(f"docs/{word}{IPHONE}.md", "\1\n")
                result = self.check()
                self.assertEqual(result.returncode, 1)
                self.assertNotIn(IPHONE, result.stdout + result.stderr)
                target.unlink()

    def test_an_identifier_in_a_commit_message_is_caught_and_never_printed(self):
        self.commit_all()
        self.git(
            "-c", "user.name=t", "-c", "user.email=t@example.com",
            "commit", "-q", "--allow-empty", "-m", f"ran on device{IPHONE}",
        )  # fmt: skip
        result = self.check("--commit", "HEAD", str(self.root))
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 1, output)
        self.assertNotIn(IPHONE, output)

    def test_a_saved_night_is_caught_in_other_forms(self):
        for key in ["healthStages", "pDeep", "cuePlaying"]:
            for path, text in [
                ("Spikes/S3/night.plist", f"<key>{key}</key>"), ("docs/log.md", f"<key>{key}</key>"),
                ("docs/log.md", f"{{'{key}': 1}}"),
            ]:  # fmt: skip
                with self.subTest(path, text=text):
                    target = self.write(path, "\n" + text + "\n")
                    self.assertCaught(path, 2)
                    target.unlink()

    def test_a_late_date_in_a_made_up_nights_name_is_refused(self):
        for name in ["2026-12-24", "night-20261224", "2027_01_02"]:
            with self.subTest(name):
                path = f"Fixtures/nights/{name}.json"
                target = self.write(path, NIGHT % "700000000")
                self.assertCaught(path, 1)
                target.unlink()
        self.write("Fixtures/nights/2023-03-09.json", NIGHT % "700000000")
        self.assertEqual(self.check().returncode, 0)

    @unittest.skipIf(os.geteuid() == 0, "root can read everything")
    def test_a_tracked_file_that_cannot_be_read_is_no_pass(self):
        self.write("docs/log.md", "a\n")
        self.commit_all()
        folder = self.root / "docs"
        folder.chmod(0)
        self.addCleanup(folder.chmod, 0o755)
        self.assertEqual(self.check().returncode, 2)

    def test_a_uuid_is_caught_and_never_printed(self):
        # The command line tools can name an iPhone this way.
        for path in ["docs/log.md", "Spikes/S1/App.swift", "scripts/run.sh", "App/Night.swift", "App/Info.plist"]:
            for text in [DEVICE, DEVICE.lower(), f"device{DEVICE}"]:
                with self.subTest(path):
                    target = self.write(path, f"\n// {text}\n")
                    self.assertNotIn(text, self.assertCaught(path, 2))
                    target.unlink()
        target = self.write(f"docs/{DEVICE}.md", "a\n")
        result = self.check()
        self.assertEqual(result.returncode, 1)
        self.assertNotIn(DEVICE, result.stdout + result.stderr)
        target.unlink()
        self.commit_all()
        self.git(
            "-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "--allow-empty", "-m", f"on {DEVICE}"
        )
        result = self.check("--commit", "HEAD", str(self.root))
        self.assertEqual(result.returncode, 1)
        self.assertNotIn(DEVICE, result.stdout + result.stderr)

    def test_made_up_uuids_pass_in_tests_and_made_up_nights(self):
        self.write("Packages/Shared/Tests/NightcueCoreTests/Some.swift", f'let id = "{DEVICE}"\n')
        self.write("Fixtures/nights/calm.json", f'{{"subjectID": "{DEVICE}"}}\n')
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_finders_files_are_ignored_but_refused_by_force(self):
        shutil.copy(ROOT / ".gitignore", self.root / ".gitignore")
        self.write("docs/.DS_Store", "a\n")
        self.commit_all()
        self.assertEqual(self.check().returncode, 0)
        self.git("add", "-f", "docs/.DS_Store")
        self.assertCaught("docs/.DS_Store", 1)

    @unittest.skipIf(os.geteuid() == 0, "root can read everything")
    def test_a_warning_from_git_is_no_pass_and_is_masked(self):
        self.commit_all()
        folder = self.root / f"docs/device{IPHONE}"
        folder.mkdir(parents=True)
        folder.chmod(0)
        self.addCleanup(folder.chmod, 0o755)
        result = self.check()
        self.assertEqual(result.returncode, 2)
        self.assertNotIn(IPHONE, result.stdout + result.stderr)

    def test_another_repo_inside_this_one_is_refused(self):
        self.commit_all()
        head = subprocess.run(
            ["git", "-C", self.root, "rev-parse", "HEAD"], check=True, capture_output=True, text=True
        ).stdout.strip()
        self.git("update-index", "--add", "--cacheinfo", f"160000,{head},vendor/thing")
        self.assertIn("vendor/thing", self.assertCaught("vendor/thing", 1))
        self.git("-c", "user.name=t", "-c", "user.email=t@example.com", "commit", "-q", "-m", "link")
        result = self.check("--commit", "HEAD", str(self.root))
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("vendor/thing", result.stdout + result.stderr)

    def test_a_commit_is_checked_the_same_way(self):
        self.write("docs/night.txt", "a\n")
        self.write("docs/log.md", '{"p' + 'Deep": 1}\n')
        self.write("Fixtures/nights/calm.json", NIGHT % "820000000")
        self.commit_all()
        result = self.check("--commit", "HEAD", str(self.root))
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, 1, output)
        for path in ["docs/night.txt", "docs/log.md", "Fixtures/nights/calm.json"]:
            self.assertIn(f"{path}:1", output)


class BeforeEachPush(unittest.TestCase):
    """The repo is public, so what is pushed is published, also a commit that a later one repairs."""

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = pathlib.Path(temp.name).resolve() / "repo"
        shutil.copytree(ROOT / "scripts", self.root / "scripts")
        remote = self.root.parent / "remote.git"
        subprocess.run(["git", "init", "-q", "--bare", remote], check=True)
        self.git("init", "-q", "-b", "main")
        for key, value in {
            "user.name": "Test", "user.email": "test@example.invalid", "commit.gpgsign": "false",
            "core.hooksPath": str(self.root / "scripts/hooks"),
        }.items():  # fmt: skip
            self.git("config", key, value)
        self.git("remote", "add", "origin", remote)
        self.commit("App/App.swift", "import SwiftUI\n")
        self.push()

    def git(self, *args, ok=True):
        # Not the settings of whoever runs this, nor those of a hook that runs it.
        env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        result = subprocess.run(
            ["git", *args], cwd=self.root, capture_output=True, text=True, timeout=60, env=env
        )
        if ok:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result

    def commit(self, path, text):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text)
        self.git("add", "-A")
        self.git("commit", "-q", "-m", "change")

    def push(self, *args, ok=True):
        return self.git("push", "-q", *(args or ["origin", "HEAD"]), ok=ok)

    def assertRefused(self, path):
        before = self.git("ls-remote", "origin").stdout
        result = self.push(ok=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(path, result.stderr)
        self.assertEqual(self.git("ls-remote", "origin").stdout, before)

    def test_clean_work_is_pushed(self):
        self.commit("App/App.swift", "import SwiftUI\nimport Foundation\n")
        self.push()
        self.git("checkout", "-q", "-b", "ws9")
        self.commit("docs/log.md", "done\n")
        self.push()
        self.git("tag", "v1")
        self.push("origin", "v1")
        self.push("origin", "--delete", "ws9")

    def test_a_leak_is_not_pushed(self):
        self.commit("App/Leak.swift", "import Network\n")
        self.assertRefused("App/Leak.swift:1")

    def test_a_leak_repaired_by_a_later_commit_is_not_pushed(self):
        self.commit("App/Leak.swift", "import Network\n")
        self.commit("App/Leak.swift", "import Foundation\n")
        self.assertRefused("App/Leak.swift:1")

    def test_a_branch_without_the_hook_is_checked_too(self):
        self.git("checkout", "-q", "-b", "old")
        self.git("rm", "-r", "-q", "--cached", "scripts")
        self.git("commit", "-q", "-m", "before the hook")
        other = self.root.parent / "other"
        self.git("worktree", "add", "-q", "-b", "ws9", other)
        self.assertFalse((other / "scripts").exists())
        (other / "Leak.swift").write_text("import Network\n")
        self.git("-C", other, "add", "Leak.swift")
        self.git("-C", other, "commit", "-q", "-m", "leak")
        result = self.git("-C", other, "push", "-q", "origin", "HEAD", ok=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Leak.swift:1", result.stderr)

    def test_a_forced_team_id_file_is_not_pushed_or_printed(self):
        self.commit("Config/Local.xcconfig", f"DEVELOPMENT_TEAM = {TEAM}\n")
        self.assertRefused("Config/Local.xcconfig:1")
        self.assertNotIn(TEAM, self.push(ok=False).stderr)

    def test_unfinished_work_does_not_stop_a_push(self):
        self.commit("docs/log.md", "done\n")
        (self.root / "App/Draft.swift").write_text("import Network\n")
        self.push()


# Apple's "required reason" APIs: whoever uses one declares it, with a reason that is true.
# Source: developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api
PREFIX = "NSPrivacyAccessedAPICategory"
REASONED = {
    PREFIX + "UserDefaults": r"\bUserDefaults\b|@AppStorage|@SceneStorage",
    PREFIX + "SystemBootTime": r"\bsystemUptime\b|\bmach_absolute_time\b",
    PREFIX + "FileTimestamp": r"\b(contentModification|creation)DateKey\b|\.modificationDate\b"
    r"|\bcontentModificationDate\b|\bf?stat\(",
    PREFIX + "DiskSpace": r"\bvolume(Available|Total)Capacity|\bsystem(Free)?Size\b|\bstatv?fs\(",
}


class Manifests(unittest.TestCase):
    def test_they_say_what_the_code_does(self):
        code = "\n".join(
            path.read_text()
            for folder in ["App", "WidgetExtension", "Packages/Shared/Sources", "Packages/Features/Sources"]
            for path in sorted((ROOT / folder).rglob("*.swift"))
        )
        used = {name for name, pattern in REASONED.items() if re.search(pattern, code)}
        for folder in ["App", "WidgetExtension"]:
            with self.subTest(folder):
                with open(ROOT / folder / "PrivacyInfo.xcprivacy", "rb") as file:
                    manifest = plistlib.load(file)
                declared = {
                    entry["NSPrivacyAccessedAPIType"]: entry["NSPrivacyAccessedAPITypeReasons"]
                    for entry in manifest.pop("NSPrivacyAccessedAPITypes")
                }
                self.assertEqual(
                    manifest,
                    {
                        "NSPrivacyTracking": False,
                        "NSPrivacyTrackingDomains": [],
                        "NSPrivacyCollectedDataTypes": [],
                    },
                )
                # The app links every module. The extension links some, so it may declare fewer.
                self.assertLessEqual(set(declared), used)
                if folder == "App":
                    self.assertEqual(set(declared), used)
                for reasons in declared.values():
                    self.assertTrue(reasons)
                # The app's own settings, and those in our App Group. The others are for SDKs and managed phones.
                self.assertLessEqual(set(declared.get(PREFIX + "UserDefaults", [])), {"CA92.1", "1C8F.1"})


if __name__ == "__main__":
    unittest.main()
