#!/bin/sh
# Writes the item price list the purchase ledger searches, Resources/Items/items.json, with the ORC and OGL
# notices it is used under, which name every source book of the items. The import fails when a book isn't in
# tabletop-kit's source catalog: add it there. The repository leaves them out; a store build fails without them.
#
# PF2E_REPO  a pf2e system repository to read instead of the release in pf2e.release, which is fetched into
#            build/pf2e (scripts/fetch-pf2e.sh); release builds always use that release
set -eu

cd "$(dirname "$0")/.."

if [ -z "${PF2E_REPO:-}" ]; then
    scripts/fetch-pf2e.sh build/pf2e
    PF2E_REPO=build/pf2e
else
    echo "Reading $PF2E_REPO; release builds read $(cut -d ' ' -f 2- pf2e.release) instead." >&2
fi

swift build -c release --product ItemPrices
ITEMS=Sources/ChronicleKeeperKit/Resources/Items
"$(swift build -c release --show-bin-path)/ItemPrices" --pf2e "$PF2E_REPO" --out "$ITEMS"

# The notices are made from the kit's source catalog, which build-app.sh also copies into the Mac app with the other
# resource bundles. A list that fails the check doesn't stay for a later build to reuse.
scripts/check-notices.sh "$ITEMS" .build/checkouts/tabletop-kit/Sources/SourceAttribution || {
    rm -rf "$ITEMS/items.json" "$ITEMS/Licenses"
    exit 1
}
