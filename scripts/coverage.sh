#!/bin/sh
# Runs the tests with coverage, writes coverage/sonar-coverage.xml for SonarCloud, and fails when line or region
# coverage of a package with logic in it is below the threshold. Each is held to it by itself, so that a large one
# can't hide a small one. Swift's coverage tooling doesn't report branch coverage; region coverage is the closest
# measure.
set -eu

THRESHOLD="${COVERAGE_THRESHOLD:-80}"
# Every folder in Sources is measured but these, so that a new package can't be forgotten: SwiftUI views, which the UI
# tests see (ChronicleKeeperUI, ChronicleKeeperLedgerUI, ChronicleKeeperSkinUI), the Mac app's entry point
# (ChronicleKeeper), and the tools that aren't in the app (ItemPriceImport, ItemPrices, ChronicleKeeperSkinsExport).
LEFT_OUT="ChronicleKeeperUI ChronicleKeeperLedgerUI ChronicleKeeperSkinUI ChronicleKeeper
    ItemPriceImport ItemPrices ChronicleKeeperSkinsExport"
cd "$(dirname "$0")/.."

# The import check fails the build when a target imports a module that neither Package.swift lists for it nor
# one of its listed dependencies brings along.
swift test --explicit-target-dependency-import-check error --enable-code-coverage --quiet

BIN_PATH="$(swift build --show-bin-path)"
PROFILE="$BIN_PATH/codecov/default.profdata"
# Newer SwiftPM makes a test bundle for each test target, and these measure the packages above. Older SwiftPM makes a
# single bundle, named after the package.
binary() { echo "$BIN_PATH/$1.xctest/Contents/MacOS/$1"; }
if [ -f "$(binary ChronicleKeeperKitTests)" ]; then
    set -- "${1:-}" "$(binary ChronicleKeeperKitTests)" \
        -object "$(binary RecordFilesTests)" -object "$(binary RecordImportTests)" \
        -object "$(binary ZipFilesTests)"
else
    set -- "${1:-}" "$(binary ChronicleKeeperPackageTests)"
fi
MODE="$1"
shift

xcrun llvm-cov export -summary-only -instr-profile "$PROFILE" "$@" > "$BIN_PATH/coverage.json"

# SonarCloud's generic coverage format, with paths relative to the repository so that the
# report can be read on another machine than the one that ran the tests.
mkdir -p coverage
xcrun llvm-cov export -format=lcov -instr-profile "$PROFILE" "$@" | awk -v root="$PWD/" '
    BEGIN { print "<coverage version=\"1\">" }
    /^SF:/ {
        file = substr($0, 4)
        if (index(file, root) == 1) file = substr(file, length(root) + 1)
        keep = (file ~ /^Sources\//)
        if (keep) printf "  <file path=\"%s\">\n", file
    }
    /^DA:/ && keep {
        split(substr($0, 4), parts, ",")
        printf "    <lineToCover lineNumber=\"%s\" covered=\"%s\"/>\n", parts[1], (parts[2] > 0 ? "true" : "false")
    }
    /^end_of_record/ { if (keep) print "  </file>"; keep = 0 }
    END { print "</coverage>" }
' > coverage/sonar-coverage.xml

/usr/bin/python3 - "$BIN_PATH/coverage.json" "$THRESHOLD" "$MODE" "$LEFT_OUT" <<'PYTHON'
import json
import pathlib
import sys

report_path, threshold, mode = sys.argv[1], float(sys.argv[2]), sys.argv[3]
entries = json.load(open(report_path))["data"][0]["files"]


def percent(files, kind):
    covered = sum(entry["summary"][kind]["covered"] for entry in files)
    count = sum(entry["summary"][kind]["count"] for entry in files)
    return 100.0 * covered / count if count else 0.0


def passes(package):
    folder = f"/Sources/{package}/"
    files = [entry for entry in entries if folder in entry["filename"]]
    if mode == "--files":
        for entry in sorted(files, key=lambda entry: entry["summary"]["regions"]["percent"]):
            name, summary = entry["filename"].split(folder)[1], entry["summary"]
            print(f"{summary['lines']['percent']:6.1f}% lines {summary['regions']['percent']:6.1f}% regions  {name}")
    lines, regions = percent(files, "lines"), percent(files, "regions")
    print(f"{package} coverage: {lines:.1f}% lines, {regions:.1f}% regions (threshold {threshold:.0f}%)")
    return lines >= threshold and regions >= threshold


left_out = set(sys.argv[4].split())
packages = sorted(folder.name for folder in pathlib.Path("Sources").iterdir() if folder.is_dir())
if left_out - set(packages):
    sys.exit(f"Measuring the coverage failed: no such package: {sorted(left_out - set(packages))}")
# All of them, so that one that fails doesn't hide the next.
results = [passes(package) for package in packages if package not in left_out]
sys.exit(0 if all(results) else 1)
PYTHON
