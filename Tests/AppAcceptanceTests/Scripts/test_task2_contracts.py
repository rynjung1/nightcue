"""Acceptance tests for ws0 task 2: docs/CONTRACTS.md and NightcueCore are the same API.

    python3 Tests/AppAcceptanceTests/Scripts/test_task2_contracts.py -v

The Swift blocks in the document are compiled as their own module and its public symbols are
compared with those of Packages/Shared/Sources/NightcueCore. Formatting and comments don't
matter. Initializers are left out: ContractsTests.swift covers them.
"""

import json
import pathlib
import re
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[3]
DOC = ROOT / "docs" / "CONTRACTS.md"
CORE = ROOT / "Packages" / "Shared" / "Sources" / "NightcueCore"


def graph(files, label):
    with tempfile.TemporaryDirectory() as out:
        result = subprocess.run(
            ["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library", "-emit-module",
             "-module-name", "NightcueCore", "-emit-module-path", f"{out}/NightcueCore.swiftmodule",
             "-emit-symbol-graph", "-emit-symbol-graph-dir", out, *map(str, files)],
            capture_output=True, text=True, timeout=300,
        )
        if result.returncode != 0:
            raise AssertionError(f"{label} does not compile:\n{result.stderr}")
        return json.loads(pathlib.Path(out, "NightcueCore.symbols.json").read_text())


def symbols(data):
    return [
        s for s in data["symbols"]
        if s["kind"]["identifier"] != "swift.init"
        and "::SYNTHESIZED::" not in s["identifier"]["precise"]
    ]


def api(data):
    found = {
        ".".join(s["pathComponents"]) + "  |  "
        + "".join(f["spelling"] for f in s["declarationFragments"])
        for s in symbols(data)
    }
    names = {s["identifier"]["precise"]: ".".join(s["pathComponents"]) for s in data["symbols"]}
    for r in data["relationships"]:
        if r["kind"] == "conformsTo" and r["source"] in names:
            target = names.get(r["target"]) or r.get("targetFallback") or r["target"]
            found.add(f"{names[r['source']]}: {target}")
    return found


class Contracts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        blocks = re.findall(r"^```swift\n(.*?)^```", DOC.read_text(), re.S | re.M)
        with tempfile.TemporaryDirectory() as folder:
            source = pathlib.Path(folder, "Contracts.swift")
            source.write_text("\n".join(blocks))
            cls.doc = graph([source], "docs/CONTRACTS.md")
        cls.code = graph(sorted(CORE.rglob("*.swift")), "NightcueCore")

    def test_document_and_code_declare_the_same_api(self):
        doc, code = api(self.doc), api(self.code)
        self.assertGreater(len(doc), 100)
        self.assertEqual(sorted(doc - code), [], "in CONTRACTS.md but not in the code")
        self.assertEqual(sorted(code - doc), [], "in the code but not in CONTRACTS.md")

    def test_ccrs_are_in_the_document(self):
        paths = {".".join(s["pathComponents"]) for s in symbols(self.doc)}
        for path in (
            "NightAudioError.notRunning",
            "NightAudioError.invalidCeilingReduction",
            "NightAudioEngine.lowerCeiling(byDecibels:)",
            "SubjectStore.deleteAll()",
            "StudySessionStore.deleteAll()",
            "NightLogStore.deleteAll()",
            "SelfCheckStore.deleteAll()",
            "SelfCheckStore.save(_:)",
            "SelfCheckStore.scores(from:to:)",
            "SelfCheckScore.score",
            "NightAudioError.alreadyRunning",
            "NightAudioError.invalidLevel",
            "HearingCheckError.notRunning",
            "HearingCheckError.interrupted",
            "StoreError.notFound",
            "StoreError.endBeforeStart",
            "NightAudioError.cuesBlocked",
            "NightAudioError.hearingCheckNeeded",
        ):
            self.assertIn(path, paths)
        self.assertIn(
            "HearingCheck.heard()  |  func heard() async throws -> DBFS", api(self.doc))

    def test_types_and_requirements_have_doc_comments(self):
        kinds = {"swift.struct", "swift.enum", "swift.protocol", "swift.method", "swift.typealias"}
        protocols = {
            s["pathComponents"][0] for s in self.code["symbols"]
            if s["kind"]["identifier"] == "swift.protocol"
        }
        missing = [
            ".".join(s["pathComponents"]) for s in symbols(self.code)
            if s["kind"]["identifier"] in kinds
            and (len(s["pathComponents"]) == 1 or s["pathComponents"][0] in protocols)
            and not s.get("docComment")
        ]
        self.assertEqual(sorted(missing), [])

    def test_core_has_no_force_unwrap_try_or_placeholder(self):
        self.assertFalse((CORE / "Placeholder.swift").exists())
        for path in CORE.rglob("*.swift"):
            self.assertNotRegex(path.read_text(), r"\btry!|\bas!|fatalError")


if __name__ == "__main__":
    unittest.main()
