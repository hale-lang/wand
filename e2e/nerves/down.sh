#!/bin/sh
# Stop the tests' nerves (up.sh).
docker rm -f "${WAND_NERVES_NAME:-wand-nerves-scratch}" >/dev/null 2>&1 || true
