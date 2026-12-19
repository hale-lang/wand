#!/bin/sh
# Stop the store's test Postgres (up.sh) and, given its directory, remove what it kept.
docker rm -f "${WAND_STORE_NAME:-wand-store-scratch}" >/dev/null 2>&1 || true
if [ -n "${1:-}" ] && [ -f "$1/tls/ca.pem" ]; then rm -rf "$1/tls" "$1/vault"; fi
