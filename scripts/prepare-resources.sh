#!/bin/sh
# Writes what the app's builds bundle but git doesn't hold: the Rexard art and the item price list.
# Used by scripts/build-app.sh (the Mac app) and scripts/install-device.sh (an iPhone or iPad).
#
# CHANNEL        "appstore" for a store build, which always imports the items and fails without them
# REXARD_PACKS   folder of Rexard packs the app's art must come from (scripts/add-artwork.sh)
set -eu

cd "$(dirname "$0")/.."

# The Rexard art, where this checkout has it (REXARD_PACKS makes it required).
scripts/add-artwork.sh

# The item prices the purchase ledger searches. Other builds than a store build reuse a list newer than
# pf2e.release and the kit's version (`make items` imports it again), and build without one if the import can't run (no network, say).
ITEMS=Sources/ChronicleKeeperKit/Resources/Items/items.json
if [ "${CHANNEL:-}" = "appstore" ]; then
    scripts/import-items.sh
elif [ -f "$ITEMS" ] && [ "$ITEMS" -nt pf2e.release ] && [ "$ITEMS" -nt Package.resolved ]; then
    echo "Using the item price list from $(date -r "$ITEMS" '+%Y-%m-%d %H:%M'); make items imports it again."
else
    scripts/import-items.sh || echo "Warning: no item price list; the ledger can't suggest items." >&2
fi
