#!/usr/bin/env bash
# Downloads and imports one Wiktionary edition into the existing wiktionary.db,
# without the --fresh footgun: import_data.ts's makeDatabase() runs
# `DROP TABLE IF EXISTS entries` whenever --fresh is passed, with no awareness
# of --edition, so it would wipe every other edition's rows too. This script
# never passes --fresh, so existing editions are always preserved.
#
# (packages/docs/guides/updating-data.md's "Partial updates" section claims
# --fresh is edition-scoped — it isn't; don't follow that section as written.)
#
# Uses `pnpm run <script>` (not bare `pnpm <script>`) throughout, since
# `pnpm import` is itself a reserved built-in pnpm command (it converts a
# lockfile) that would otherwise silently shadow this repo's own `import`
# script in package.json.
#
# Usage: ./scripts/add_edition_to_db.sh <edition-code>
# Example: ./scripts/add_edition_to_db.sh de

set -euo pipefail

EDITION="${1:-}"
if [[ -z "$EDITION" ]]; then
  echo "Usage: $0 <edition-code>" >&2
  echo "Example: $0 de" >&2
  exit 1
fi

# Always run from packages/api, regardless of where this script is invoked from.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR/.."

DB_PATH="data/wiktionary.db"

# Guard against the no-UNIQUE-constraint duplicate-row footgun: re-importing
# an edition that's already present (without --fresh) would insert every row
# a second time, since entries has no dedup key beyond its own auto id.
if command -v sqlite3 >/dev/null 2>&1 && [[ -f "$DB_PATH" ]]; then
  EXISTING=$(sqlite3 "$DB_PATH" "SELECT COUNT(*) FROM entries WHERE edition = '$EDITION';" 2>/dev/null || echo 0)
  if [[ "$EXISTING" -gt 0 ]]; then
    echo "Edition '$EDITION' already has $EXISTING rows in $DB_PATH."
    echo "Re-importing would duplicate every one of them (no UNIQUE constraint on entries)."
    read -rp "Continue anyway? [y/N] " CONFIRM
    if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
      echo "Aborted."
      exit 1
    fi
  fi
fi

echo "==> Downloading edition '$EDITION'..."
pnpm run download -- --editions "$EDITION"

echo "==> Importing edition '$EDITION' (no --fresh — existing editions are preserved)..."
pnpm run import -- --edition "$EDITION"

echo "==> Rebuilding indexes..."
pnpm run index

echo "==> Reclaiming space (VACUUM)..."
sqlite3 "$DB_PATH" "VACUUM;"

echo "==> Row counts per edition:"
sqlite3 "$DB_PATH" "SELECT edition, COUNT(*) FROM entries GROUP BY edition;"

echo "==> Final database size:"
ls -lh "$DB_PATH"
