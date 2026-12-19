#!/bin/sh
# A Postgres as an organism's habitat hands one to a heart, for the store's
# tests: a role with a password (SCRAM) kept in a vault slot, and a server
# verified by a CA. Everything is made under the directory given and
# nothing leaves the machine; `down.sh` stops it.
#
#   sh e2e/store/up.sh /tmp/wand-store      prints the DSN on its last line
#
# Needs docker and openssl. The port is WAND_STORE_PORT, else 54329.
set -eu
dir=${1:?"a directory for the CA, the vault and the server files"}
port=${WAND_STORE_PORT:-54329}
name=${WAND_STORE_NAME:-wand-store-scratch}
mkdir -p "$dir/tls" "$dir/vault"
cd "$dir"
if [ ! -f tls/ca.pem ]; then
    openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj "/CN=wand store test CA" \
        -keyout tls/ca.key -out tls/ca.pem >/dev/null 2>&1
    openssl req -newkey rsa:2048 -nodes -subj "/CN=localhost" \
        -keyout tls/server.key -out tls/server.csr >/dev/null 2>&1
    printf 'subjectAltName=DNS:localhost,IP:127.0.0.1\n' > tls/san.cnf
    openssl x509 -req -in tls/server.csr -CA tls/ca.pem -CAkey tls/ca.key -CAcreateserial \
        -days 30 -extfile tls/san.cnf -out tls/server.crt >/dev/null 2>&1
fi
# the role's password: made here, kept in the vault slot, never printed
if [ ! -f vault/postgres-wand ]; then
    (umask 077; openssl rand -hex 16 | tr -d '\n' > vault/postgres-wand)
fi
chmod 600 vault/postgres-wand
docker rm -f "$name" >/dev/null 2>&1 || true
# the server's key must be its own user's, so the files are copied in before it starts
docker run -d --rm --name "$name" \
    -e POSTGRES_USER=wand -e POSTGRES_DB=wandtest -e POSTGRES_PASSWORD_FILE=/in/vault/postgres-wand \
    -e POSTGRES_INITDB_ARGS=--auth-host=scram-sha-256 \
    -v "$dir/tls:/in/tls:ro" -v "$dir/vault:/in/vault:ro" \
    -p "127.0.0.1:$port:5432" \
    --entrypoint sh postgres:16-alpine -c '
        mkdir -p /srv && cp /in/tls/server.crt /in/tls/server.key /srv/ &&
        chown postgres /srv/server.crt /srv/server.key && chmod 600 /srv/server.key &&
        exec docker-entrypoint.sh postgres -c ssl=on -c ssl_cert_file=/srv/server.crt -c ssl_key_file=/srv/server.key
    ' >/dev/null
tries=0
until docker exec "$name" pg_isready -q -U wand -d wandtest -h 127.0.0.1 >/dev/null 2>&1; do
    tries=$((tries + 1))
    [ "$tries" -lt 60 ] || { echo "the store's Postgres did not come up" >&2; docker logs "$name" 2>&1 | tail -20 >&2; exit 1; }
    sleep 1
done
sleep 1
ca=$(printf '%s' "$dir/tls/ca.pem" | sed 's|/|%2F|g')
echo "postgres://wand@localhost:$port/wandtest?sslmode=verify-full&sslrootcert=$ca&vault=postgres-wand"
