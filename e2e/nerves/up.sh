#!/bin/sh
# Nerves for the tests of the legs' bridge: a NATS with JetStream on
# loopback, with no accounts, which is nerves of wand's own. Nothing leaves
# the machine; `down.sh` stops it.
#
#   sh e2e/nerves/up.sh      prints its address on its last line
#
# Needs docker. The port is WAND_NERVES_PORT, else 4229.
set -eu
port=${WAND_NERVES_PORT:-4229}
name=${WAND_NERVES_NAME:-wand-nerves-scratch}
docker rm -f "$name" >/dev/null 2>&1 || true
docker run -d --name "$name" -p "127.0.0.1:$port:4222" nats:2.11-alpine -js >/dev/null
tries=0
until docker logs "$name" 2>&1 | grep -q "Server is ready"; do
  tries=$((tries + 1))
  if [ "$tries" -gt 100 ]; then
    echo "the nerves did not come up" >&2
    docker logs "$name" >&2 || true
    exit 1
  fi
  sleep 0.2
done
echo "nats://127.0.0.1:$port"
