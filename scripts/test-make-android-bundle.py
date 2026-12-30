#!/usr/bin/env python3
"""Checks make-android-bundle.py in a tiny made-up checkout, with stand-ins for sips, cwebp, swift and git."""

import json
import os
import shutil
import subprocess
import tarfile
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "make-android-bundle.py"
ITEMS = "Sources/ChronicleKeeperKit/Resources/Items"
ICONS = "Sources/ChronicleKeeperLedgerUI/Resources/ItemIcons"
UI = "Sources/ChronicleKeeperUI/Resources"
TABLE = "item\trexard\ticon\npf2e/a\tpack/a.heic/One.PNG\tpack_One.heic\npf2e/b\tpack/Two.png\tpack_Two.heic\n" \
    "pf2e/c\tpack/a.heic/One.PNG\tpack_One.heic\n"
FILES = {
    "Package.resolved": json.dumps({"pins": [{"identity": "tabletop-kit", "state": {"version": "9.8.7"}}]}),
    "pf2e.release": "abc123 sf2e-1.0.0 pf2e-2.0.0\n",
    "scripts/version.sh": '#!/bin/sh\n[ "$1" = build ] && echo 345 || echo 1.2.0\n',
    f"{ITEMS}/README.md": "committed",
    f"{ITEMS}/items.json": '[{"id": "pf2e/a"}, {"id": "pf2e/b"}]',
    f"{ITEMS}/Licenses/ORC License.md": "ORC",
    f"{ITEMS}/Licenses/Open Game License.md": "OGL",
    f"{ICONS}/item-icons.tsv": TABLE,
    f"{ICONS}/pack_One.heic": "the app's own",
    f"{ICONS}/pack_Old.heic": "no longer in the table",
    f"{UI}/SkinArt/README.md": "committed",
    f"{UI}/SkinArt/parchment-panel.png": "piece",
    f"{UI}/Factions/fame.png": "rosette",
    f"{UI}/Factions/grandlodge.png": "committed",
    "packs/pack/a.heic/One.PNG": "one",
    "packs/pack/Two.png": "two",
}
# sips writes each picture as PNG into the folder named last; cwebp "converts" one; swift writes the skins.
STAND_INS = {
    "sips": 'shift 5; for out; do :; done\n'
            'for file; do [ "$file" = --out ] && break; name="${file##*/}"; cp "$file" "$out/${name%.*}.png"; done',
    "cwebp": '[ -n "$BROKEN_CWEBP" ] && exit 0\nprintf "webp of " > "$6"; cat "$4" >> "$6"',
    "swift": 'echo "{\\"format\\": 1}" > "$5"',
    "git": "echo c0ffee",
}


class MakeAndroidBundleTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name).resolve() / "checkout"
        for path, text in FILES.items():
            self.write(path, text)
        shutil.copy(SCRIPT, self.root / "scripts")
        for name, body in STAND_INS.items():
            self.write(f"bin/{name}", f"#!/bin/bash\n{body}\n")
        for script in [*(self.root / "bin").iterdir(), self.root / "scripts/version.sh"]:
            script.chmod(0o755)
        self.archive = self.root / "out/chronicle-keeper-bundle.tar.gz"

    def write(self, path, text):
        (self.root / path).parent.mkdir(parents=True, exist_ok=True)
        (self.root / path).write_text(text)

    def pack(self, **environment):
        return subprocess.run(
            [self.root / "scripts/make-android-bundle.py", self.root / "out"], capture_output=True, text=True,
            env={**os.environ, "PATH": f"{self.root}/bin:/usr/bin:/bin", "REXARD_PACKS": "packs", **environment})

    def packed(self):
        """What the archive holds: each file's text by its path."""
        with tarfile.open(self.archive) as tar:
            return {entry.name: tar.extractfile(entry).read().decode() for entry in tar if entry.isfile()}

    def assert_refused(self, reason, **environment):
        done = self.pack(**environment)
        self.assertNotEqual(done.returncode, 0)
        self.assertIn("Making the Android bundle failed", done.stderr)
        self.assertIn(reason, done.stderr)
        self.assertEqual(done.stdout, "")
        self.assertFalse(self.archive.exists())

    def test_it_packs_what_git_ignores_and_the_table(self):
        done = self.pack()
        self.assertEqual((done.returncode, done.stdout, done.stderr), (0, "bundle-1.2.0-345\n", ""))
        self.assertEqual(sorted(self.packed()), sorted([
            "manifest.json",
            f"{ITEMS}/items.json", f"{ITEMS}/Licenses/ORC License.md", f"{ITEMS}/Licenses/Open Game License.md",
            f"{ICONS}/item-icons.tsv", f"{ICONS}/pack_One.webp", f"{ICONS}/pack_Two.webp",
            f"{UI}/SkinArt/parchment-panel.png", f"{UI}/SkinArt/skins.json", f"{UI}/Factions/fame.png",
        ]))

    def test_the_manifest_says_what_it_is_packed_from(self):
        self.pack()
        self.assertEqual(json.loads(self.packed()["manifest.json"]), {
            "layout": 1, "chronicleKeeperVersion": "1.2.0", "chronicleKeeperCommit": "c0ffee", "kitVersion": "9.8.7",
            "pf2eRelease": {"commit": "abc123", "releases": ["sf2e-1.0.0", "pf2e-2.0.0"]},
            "itemCount": 2, "iconCount": 2, "skinsFormat": 1,
        })

    def test_icons_come_from_the_original_pictures(self):
        self.pack()
        self.assertEqual(self.packed()[f"{ICONS}/pack_One.webp"], "webp of one")

    def test_only_the_icon_column_of_the_table_changes(self):
        self.pack()
        self.assertEqual(self.packed()[f"{ICONS}/item-icons.tsv"],
                         TABLE.replace("_One.heic", "_One.webp").replace("_Two.heic", "_Two.webp"))
        self.assertEqual((self.root / ICONS / "item-icons.tsv").read_text(), TABLE)

    def test_a_missing_part_is_refused(self):
        for path in [f"{ITEMS}/items.json", f"{UI}/Factions/fame.png", f"{UI}/SkinArt/parchment-panel.png"]:
            with self.subTest(path):
                (self.root / path).unlink()
                self.assert_refused("run scripts/prepare-resources.sh")
                self.write(path, FILES[path])

    def test_missing_licenses_are_refused(self):
        shutil.rmtree(self.root / ITEMS / "Licenses")
        self.assert_refused("Licenses has no *.md")

    def test_an_empty_item_list_is_refused(self):
        self.write(f"{ITEMS}/items.json", "[]")
        self.assert_refused("items.json has no items")

    def test_a_checkout_without_the_kit_is_refused(self):
        self.write("Package.resolved", '{"pins": [{"identity": "swiftsoup", "state": {"version": "2.0.0"}}]}')
        self.assert_refused("doesn't pin tabletop-kit")

    def test_a_picture_that_is_not_in_the_packs_is_refused(self):
        (self.root / "packs/pack/Two.png").unlink()
        self.assert_refused("1 pictures aren't in")

    def test_an_icon_that_was_not_made_is_refused(self):
        self.assert_refused("wasn't made", BROKEN_CWEBP="1")

    def test_a_table_that_names_another_kind_of_icon_is_refused(self):
        self.write(f"{ICONS}/item-icons.tsv", TABLE.replace("_Two.heic", "_Two.png"))
        self.assert_refused("isn't HEIC")


if __name__ == "__main__":
    unittest.main()
