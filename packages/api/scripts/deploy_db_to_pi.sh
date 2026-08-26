#!/usr/bin/env bash
# Ships the locally-built wiktionary.db to the Raspberry Pi, verifies it
# arrived byte-for-byte intact, and restarts the wiktapi container so it
# picks up the new data.
#
# scp can fail silently — a dropped connection can leave a truncated file
# behind while still reporting success — so this script never restarts the
# container unless the local and remote SHA-256 hashes match exactly. A
# corrupt/incomplete wiktionary.db reaching a live restart is worse than the
# stale data staying up a bit longer.
#
# Usage: ./scripts/deploy_db_to_pi.sh [pi-host]
# Example: ./scripts/deploy_db_to_pi.sh pi@raspberrypi.local
#
# Override the remote path or container name via env vars if your setup
# differs from the defaults used throughout this project's deployment.md:
#   REMOTE_DB_PATH=~/wiktapi-data/wiktionary.db ./scripts/deploy_db_to_pi.sh
#   CONTAINER_NAME=wiktapi ./scripts/deploy_db_to_pi.sh

set -euo pipefail

PI_HOST="${1:-pi@raspberrypi.local}"
REMOTE_DB_PATH="${REMOTE_DB_PATH:-~/wiktapi-data/wiktionary.db}"
CONTAINER_NAME="${CONTAINER_NAME:-wiktapi}"

# Always run from packages/api, regardless of where this script is invoked from.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR/.."

LOCAL_DB_PATH="data/wiktionary.db"

if [[ ! -f "$LOCAL_DB_PATH" ]]; then
  echo "No database found at $LOCAL_DB_PATH — build one first (see scripts/add_edition.sh)." >&2
  exit 1
fi

# macOS ships `shasum`, not `sha256sum`; fall back if this ever runs on Linux.
sha256_of() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  else
    sha256sum "$1" | awk '{print $1}'
  fi
}

echo "==> Hashing local database..."
LOCAL_HASH="$(sha256_of "$LOCAL_DB_PATH")"
echo "    $LOCAL_HASH"

echo "==> Copying to $PI_HOST:$REMOTE_DB_PATH..."
scp "$LOCAL_DB_PATH" "$PI_HOST:$REMOTE_DB_PATH"

echo "==> Hashing remote database..."
REMOTE_HASH="$(ssh "$PI_HOST" "sha256sum $REMOTE_DB_PATH" | awk '{print $1}')"
echo "    $REMOTE_HASH"

if [[ "$LOCAL_HASH" != "$REMOTE_HASH" ]]; then
  echo "Hash mismatch — the transfer is corrupt or incomplete. NOT restarting $CONTAINER_NAME." >&2
  echo "Re-run this script (scp overwrites, no cleanup needed first)." >&2
  exit 1
fi
echo "==> Hashes match — transfer verified intact."

echo "==> Restarting $CONTAINER_NAME on $PI_HOST..."
ssh "$PI_HOST" "docker restart $CONTAINER_NAME"

echo "==> Verifying — editions currently served:"
ssh "$PI_HOST" 'curl -s "http://localhost:3000/v1/editions"'
echo
