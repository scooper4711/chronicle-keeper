#!/bin/sh
# Prints the identifier of a simulator of the given kind (iPad or iPhone): the one named by SIMULATOR, or
# otherwise one of that kind on the newest installed iOS version. Among iPads that is an iPad (A16) where there is
# one, and an iPad mini only where there is no other: simctl lists the devices in another order on each Mac, so the
# UI tests ran on a mini on one CI Mac and not on the other. The same order as tabletop-kit's run-ipad-uitests.sh.
# Prints the device's name to standard error, and nothing at all when there is none.
#
#   scripts/simulator-id.sh iPad|iPhone
set -eu

KIND="${1:?Usage: scripts/simulator-id.sh iPad|iPhone}"

xcrun simctl list devices available --json | KIND="$KIND" /usr/bin/python3 -c '
import json
import os
import sys

kind = os.environ["KIND"]
wanted = os.environ.get("SIMULATOR", "")
runtimes = json.load(sys.stdin)["devices"]


def version(runtime):
    digits = runtime.rsplit("iOS-", 1)[-1].split("-")
    return [int(part) for part in digits if part.isdigit()]


def rank(candidate):
    installed, device = candidate
    if kind != "iPad":
        return (installed,)
    return ("mini" not in device["name"], installed, device["name"] == "iPad (A16)")


candidates = [
    (version(runtime), device)
    for runtime, devices in runtimes.items() if "iOS" in runtime
    for device in devices if device["name"].startswith(kind)
    and (not wanted or device["name"] == wanted)
]
candidates.sort(key=rank)
if candidates:
    installed, device = candidates[-1]
    print("The simulator chosen is", device["name"], "on iOS", ".".join(map(str, installed)) + ".", file=sys.stderr)
    print(device["udid"])
'
