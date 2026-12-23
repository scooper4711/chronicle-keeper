#!/usr/bin/env python3
"""Packs what Chronicle Keeper for Android takes from this app's build into one archive: what git ignores here, laid
out like this checkout, plus the table that names the item icons, and a manifest.

The item icons are made again as WebP from the original Rexard pictures, since not every Android device reads HEIC;
the packed copy of item-icons.tsv names them so. The table decides which icons are packed, not the folder, which can
hold old ones. Anything missing stops the packing. The archive holds licensed art: it goes only to the private bundle
repository, never into a public one or a workflow's artifacts.

Usage: scripts/make-android-bundle.py <output folder>

Writes <output folder>/chronicle-keeper-bundle.tar.gz and prints the release tag it belongs under,
bundle-<VERSION>-<build>. Run `CHANNEL=appstore REXARD_PACKS=Artwork/rexard scripts/prepare-resources.sh` before it.
Needs cwebp (`brew install webp`). REXARD_PACKS is the folder of the original pictures (default: Artwork/rexard).
"""

import csv
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ARCHIVE = "chronicle-keeper-bundle.tar.gz"
# Raised when the Android app would read a new bundle wrong, not for additions alone.
LAYOUT = 1
ITEMS = Path("Sources/ChronicleKeeperKit/Resources/Items")
ICONS = Path("Sources/ChronicleKeeperLedgerUI/Resources/ItemIcons")
SKIN_ART = Path("Sources/ChronicleKeeperUI/Resources/SkinArt")
FAME = Path("Sources/ChronicleKeeperUI/Resources/Factions/fame.png")
ICON_SIZE = "64"
WEBP_QUALITY = "82"
# As in scripts/add-artwork.sh: one sips for each picture takes hours on GitHub's runners.
PICTURES_PER_SIPS = 400


class PackingError(Exception):
    """Why the bundle can't be packed."""


def run(*command: str) -> str:
    """Runs a command in the checkout and returns what it printed. What it says shows only when it fails."""
    done = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
    if done.returncode != 0:
        raise PackingError(f"{command[0]} failed: {(done.stderr or done.stdout).strip()[-2000:]}")
    return done.stdout.strip()


def copy(path: Path, bundle: Path) -> None:
    """Copies one file into the bundle, at its place in the checkout."""
    if not (ROOT / path).is_file() or (ROOT / path).stat().st_size == 0:
        raise PackingError(f"{path} is missing or empty; run scripts/prepare-resources.sh")
    (bundle / path).parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ROOT / path, bundle / path)


def copy_all(folder: Path, pattern: str, bundle: Path) -> None:
    """Copies the files of a folder that match, of which there must be some."""
    files = sorted((ROOT / folder).glob(pattern))
    if not files:
        raise PackingError(f"{folder} has no {pattern}; run scripts/prepare-resources.sh")
    for file in files:
        copy(file.relative_to(ROOT), bundle)


def pack_items(bundle: Path) -> int:
    """The item prices with the licenses they are used under. Returns how many items there are."""
    copy(ITEMS / "items.json", bundle)
    copy_all(ITEMS / "Licenses", "*.md", bundle)
    items = json.loads((bundle / ITEMS / "items.json").read_text())
    if not items:
        raise PackingError("items.json has no items")
    return len(items)


def pack_icon_table(bundle: Path) -> dict[str, str]:
    """The icon table, naming WebP files. Returns the original picture of each icon, by the icon's name without its
    suffix."""
    with open(ROOT / ICONS / "item-icons.tsv", newline="") as file:
        header, *rows = csv.reader(file, delimiter="\t", quoting=csv.QUOTE_NONE)
    pictures = {}
    for row in rows:
        stem, suffix = os.path.splitext(row[2])
        if suffix != ".heic":
            raise PackingError(f"item-icons.tsv names an icon that isn't HEIC: {row[2]}")
        pictures[stem] = row[1]
        row[2] = stem + ".webp"
    if not pictures:
        raise PackingError("item-icons.tsv names no icons")
    (bundle / ICONS).mkdir(parents=True)
    lines = ["\t".join(row) + "\n" for row in [header, *rows]]
    (bundle / ICONS / "item-icons.tsv").write_text("".join(lines))
    return pictures


def pack_icons(pictures: dict[str, str], packs: Path, bundle: Path, work: Path) -> None:
    """Makes every icon from its original picture: small ones first, as the app's own are made, then WebP."""
    originals, small = work / "originals", work / "small"
    originals.mkdir()
    small.mkdir()
    missing = [picture for picture in pictures.values() if not (packs / picture).is_file()]
    if missing:
        raise PackingError(f"{len(missing)} pictures aren't in {packs}, the first being {missing[0]}")
    for stem, picture in pictures.items():
        shutil.copyfile(packs / picture, originals / (stem + Path(picture).suffix.lower()))
    files = sorted(str(file) for file in originals.iterdir())
    for start in range(0, len(files), PICTURES_PER_SIPS):
        run("sips", "-Z", ICON_SIZE, "-s", "format", "png", *files[start:start + PICTURES_PER_SIPS],
            "--out", str(small))

    def convert(stem: str) -> None:
        icon = bundle / ICONS / (stem + ".webp")
        run("cwebp", "-quiet", "-q", WEBP_QUALITY, str(small / (stem + ".png")), "-o", str(icon))
        if not icon.is_file() or icon.stat().st_size == 0:
            raise PackingError(f"{icon.name} wasn't made")

    with ThreadPoolExecutor(os.cpu_count()) as pool:
        list(pool.map(convert, pictures))


def pack_skins(bundle: Path) -> int:
    """The painted skins' pieces and their data, and the rosette beside Fame. Returns the data's format."""
    copy_all(SKIN_ART, "*.png", bundle)
    copy(FAME, bundle)
    skins = bundle / SKIN_ART / "skins.json"
    run("swift", "run", "-c", "release", "ChronicleKeeperSkinsExport", str(skins))
    return json.loads(skins.read_text())["format"]


def kit_version() -> str:
    """The version of tabletop-kit this checkout is built with."""
    for pin in json.loads((ROOT / "Package.resolved").read_text())["pins"]:
        if pin["identity"] == "tabletop-kit":
            return pin["state"]["version"]
    raise PackingError("Package.resolved doesn't pin tabletop-kit")


def write_archive(bundle: Path, archive: Path) -> None:
    """Packs the folder with the manifest at its top, under exactly that name, by which it is read back."""
    def without_owner(entry: tarfile.TarInfo) -> tarfile.TarInfo:
        entry.uid = entry.gid = 0
        entry.uname = entry.gname = ""
        return entry

    with tarfile.open(archive, "w:gz") as tar:
        tar.add(bundle / "manifest.json", "manifest.json", filter=without_owner)
        tar.add(bundle / "Sources", "Sources", filter=without_owner)
    # What the kit's publish-android-bundle.sh reads after the upload. Here a mistake still stops the run in time.
    if json.loads(run("tar", "-xzOf", str(archive), "manifest.json"))["layout"] != LAYOUT:
        raise PackingError(f"the manifest of {archive.name} can't be read back")


def make_bundle(output: Path) -> str:
    """Writes the archive and returns its release tag."""
    if not shutil.which("cwebp"):
        raise PackingError("cwebp is missing; run brew install webp")
    packs = (ROOT / os.environ.get("REXARD_PACKS", "Artwork/rexard")).resolve()
    version, build = run("scripts/version.sh", "marketing"), run("scripts/version.sh", "build")
    commit, *releases = (ROOT / "pf2e.release").read_text().split()
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        bundle = work / "bundle"
        bundle.mkdir()
        item_count = pack_items(bundle)
        pictures = pack_icon_table(bundle)
        pack_icons(pictures, packs, bundle, work)
        manifest = {
            "layout": LAYOUT,
            "chronicleKeeperVersion": version,
            "chronicleKeeperCommit": run("git", "rev-parse", "HEAD"),
            "kitVersion": kit_version(),
            "pf2eRelease": {"commit": commit, "releases": releases},
            "itemCount": item_count,
            "iconCount": len(pictures),
            "skinsFormat": pack_skins(bundle),
        }
        (bundle / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
        output.mkdir(parents=True, exist_ok=True)
        write_archive(bundle, output / ARCHIVE)
    return f"bundle-{version}-{build}"


def main() -> None:
    """Packs the bundle into the folder named on the command line and prints its release tag."""
    if len(sys.argv) != 2:
        sys.exit("Usage: scripts/make-android-bundle.py <output folder>")
    try:
        print(make_bundle(Path(sys.argv[1]).resolve()))
    except (PackingError, OSError, ValueError, KeyError, IndexError) as error:
        sys.exit(f"Making the Android bundle failed: {error}")


if __name__ == "__main__":
    main()
