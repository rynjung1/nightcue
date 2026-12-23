"""Acceptance tests for ws0 task 1. Run from anywhere:

    python3 Tests/AppAcceptanceTests/Scripts/test_task1_packages.py -v
"""

import json
import pathlib
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[3]
FEATURES = ["NightcueSessions", "NightcueAudio", "NightcueSensing", "NightcueUI"]
CHECK = ROOT / "scripts" / "check-imports.sh"


def run(*args, cwd=ROOT):
    return subprocess.run(
        [str(a) for a in args], cwd=cwd, capture_output=True, text=True, timeout=600
    )


def manifest(package):
    result = run("swift", "package", "--package-path", ROOT / "Packages" / package, "dump-package")
    if result.returncode != 0:
        raise AssertionError(result.stderr)
    return json.loads(result.stdout)


def dependencies(package):
    """Target name -> set of the names it depends on."""
    return {
        t["name"]: {next(iter(d.values()))[0] for d in t["dependencies"]}
        for t in manifest(package)["targets"]
    }


def platforms(package):
    return {p["platformName"]: p["version"] for p in manifest(package)["platforms"]}


class Manifests(unittest.TestCase):
    def test_platforms(self):
        self.assertEqual(platforms("Shared"), {"ios": "26.5", "macos": "15.0"})
        self.assertEqual(platforms("Features"), {"ios": "26.5"})

    def test_swift_6_language_mode_everywhere(self):
        for package in ("Shared", "Features"):
            data = manifest(package)
            self.assertGreaterEqual(int(data["toolsVersion"]["_version"].split(".")[0]), 6)
            self.assertIn(data.get("swiftLanguageVersions"), (None, ["6"]))
            self.assertNotIn("swiftLanguageMode", json.dumps(data["targets"]))

    def test_source_target_dependencies(self):
        shared = dependencies("Shared")
        self.assertEqual(shared["NightcueCore"], set())
        self.assertEqual(shared["NightcueTestSupport"], {"NightcueCore"})
        self.assertEqual(shared["NightcuePolicy"], {"NightcueCore"})
        features = dependencies("Features")
        for module in FEATURES:
            previews = {"NightcueTestSupport"} if module == "NightcueUI" else set()
            self.assertEqual(features[module], {"NightcueCore"} | previews, module)

    def test_every_module_has_unit_and_acceptance_targets(self):
        for package, modules in (
            ("Shared", ["NightcueCore", "NightcuePolicy"]),
            ("Features", FEATURES),
        ):
            targets = dependencies(package)
            for module in modules:
                for suffix in ("Tests", "AcceptanceTests"):
                    name = module + suffix
                    self.assertIn(name, targets)
                    self.assertLessEqual({module, "NightcueTestSupport"}, targets[name], name)

    def test_no_third_party_dependencies(self):
        self.assertEqual(manifest("Shared")["dependencies"], [])
        found = manifest("Features")["dependencies"]
        self.assertEqual([next(iter(d)) for d in found], ["fileSystem"])


class ImportCheck(unittest.TestCase):
    """scripts/check-imports.sh [root] exits 0 when clean, 1 on a violation."""

    def setUp(self):
        self.assertTrue(CHECK.exists(), "scripts/check-imports.sh is missing")
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.copy = pathlib.Path(self.tmp.name) / "repo with space"
        shutil.copytree(
            ROOT / "Packages",
            self.copy / "Packages",
            ignore=shutil.ignore_patterns(".build", ".swiftpm", "DerivedData"),
        )

    def plant(self, package, module, line):
        folder = self.copy / "Packages" / package / "Sources" / module / "Nested"
        folder.mkdir(parents=True, exist_ok=True)
        (folder / "Planted.swift").write_text(line + "\n")
        result = run(CHECK, self.copy)
        shutil.rmtree(folder)
        return result

    def assert_rejected(self, package, module, line):
        result = self.plant(package, module, line)
        self.assertEqual(result.returncode, 1, f"{module}: {line!r} was accepted")
        self.assertIn("Planted.swift", result.stdout + result.stderr)

    def test_repo_is_clean(self):
        result = run(CHECK)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(run(CHECK, self.copy).returncode, 0)

    def test_every_sideways_import_is_rejected(self):
        modules = FEATURES + ["NightcuePolicy"]
        for importer in modules:
            package = "Shared" if importer == "NightcuePolicy" else "Features"
            for imported in modules:
                if imported != importer:
                    self.assert_rejected(package, importer, f"import {imported}")

    def test_import_spellings_are_rejected(self):
        for line in (
            "@testable import NightcueAudio",
            "@preconcurrency import NightcueAudio",
            "@_exported import NightcueAudio",
            "public import NightcueAudio",
            "internal import NightcueAudio",
            "  import   NightcueAudio",
            "import struct NightcueAudio.Engine",
            "import Foundation; import NightcueAudio",
        ):
            self.assert_rejected("Features", "NightcueSessions", line)

    def test_shared_sources_import_foundation_and_core_only(self):
        for module in ("NightcueCore", "NightcueTestSupport", "NightcuePolicy"):
            for framework in ("AVFoundation", "SwiftUI", "HealthKit"):
                self.assert_rejected("Shared", module, f"import {framework}")

    def test_fakes_are_rejected_outside_debug_previews(self):
        fake = "import NightcueTestSupport"
        for module in FEATURES:
            self.assert_rejected("Features", module, fake)
            if module != "NightcueUI":
                self.assert_rejected("Features", module, f"#if DEBUG\n{fake}\n#endif")
        self.assert_rejected("Shared", "NightcuePolicy", f"#if DEBUG\n{fake}\n#endif")
        for text in (
            f"#if DEBUG\n#endif\n{fake}",
            f"#if DEBUG\n#else\n{fake}\n#endif",
            f"#if DEBUG\n#elseif os(iOS)\n{fake}\n#endif",
            f"#if os(iOS)\n#elseif DEBUG\n{fake}\n#endif",
            f"#if !DEBUG\n{fake}\n#endif",
            f"#if DEBUG || os(iOS)\n{fake}\n#endif",
            f"#if os(iOS)\n{fake}\n#endif",
            f"#if DEBUG\n#if os(iOS)\n#endif\n#endif\n{fake}",
            f"#if DEBUG\n#if os(iOS)\n#endif\n#else\n{fake}\n#endif",
            f"// #if DEBUG\n{fake}\n// #endif",
        ):
            self.assert_rejected("Features", "NightcueUI", text)

    def test_fakes_are_allowed_in_debug_previews(self):
        fake = "import NightcueTestSupport"
        for text in (
            f"#if DEBUG\n{fake}\n#endif",
            f"import SwiftUI\n\n  #if DEBUG // previews\n  {fake}\n  #endif",
            f"#if DEBUG\n#if os(iOS)\n{fake}\n#endif\n#endif",
            f"#if DEBUG\n#if os(iOS)\n#else\n#endif\n{fake}\n#endif",
        ):
            result = self.plant("Features", "NightcueUI", text)
            self.assertEqual(result.returncode, 0, f"{text!r}: {result.stdout}{result.stderr}")

    def test_debug_does_not_excuse_sideways_imports(self):
        self.assert_rejected(
            "Features", "NightcueUI", "#if DEBUG\nimport NightcueAudio\n#endif")

    def test_allowed_lines_pass(self):
        for package, module, line in (
            ("Features", "NightcueAudio", "import AVFoundation"),
            ("Features", "NightcueSessions", "import NightcueCore"),
            ("Features", "NightcueSessions", "// import NightcueAudio"),
            ("Shared", "NightcuePolicy", "import Foundation\nimport NightcueCore"),
        ):
            result = self.plant(package, module, line)
            self.assertEqual(result.returncode, 0, f"{line!r}: {result.stdout}{result.stderr}")


class Tooling(unittest.TestCase):
    def test_format_lint_is_clean_and_strict(self):
        self.assertTrue((ROOT / ".swift-format").exists(), ".swift-format is missing")
        result = run("swift", "format", "lint", "--strict", "--recursive", "Packages")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_make_simulators_is_idempotent(self):
        script = ROOT / "scripts" / "make-simulators.sh"
        self.assertTrue(script.exists(), "scripts/make-simulators.sh is missing")
        for _ in range(2):
            result = run(script)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        listing = run("xcrun", "simctl", "list", "devices", "available", "-j")
        names = [
            (device["name"], device["deviceTypeIdentifier"], runtime)
            for runtime, devices in json.loads(listing.stdout)["devices"].items()
            for device in devices
            if re.fullmatch(r"NC-ws\d", device["name"])
        ]
        self.assertEqual(sorted(n for n, _, _ in names), [f"NC-ws{i}" for i in range(6)])
        for name, kind, runtime in names:
            self.assertIn("iPhone", kind, name)
            self.assertTrue(runtime.endswith("iOS-26-5"), f"{name}: {runtime}")


if __name__ == "__main__":
    unittest.main()
