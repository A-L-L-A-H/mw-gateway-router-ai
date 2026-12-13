#!/usr/bin/env bash
#
# Brings the gateway up and prints the URL to open.
#
#   ./scripts/start.sh
#
# Writes the .env from the template and fills the secrets first if .env is
# missing, so a first run needs nothing but this script.

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

if [ ! -f .env ]; then
  cp .env.example .env
  ./scripts/generate-secrets.sh
  echo "start.sh: wrote .env from the template with new secrets"
fi

# The compose file mounts config.json, so it has to be there.
if [ ! -f config.json ]; then
  cp config.json.example config.json
  echo "start.sh: wrote config.json from the template"
fi

docker compose up -d

bind="$(grep '^BIFROST_BIND=' .env | cut -d= -f2-)"
port="$(grep '^BIFROST_PORT=' .env | cut -d= -f2-)"

host="127.0.0.1"
if [ "$bind" != "127.0.0.1" ] && [ -n "$bind" ]; then
  host="$bind"
fi

echo
echo "Dashboard: http://$host:$port/"
echo "Health:    http://$host:$port/health"
echo
echo "Sign in with the admin account in .env. The password is the"
echo "BIFROST_ADMIN_PASSWORD value, and it is not printed here."
echo
echo "Keep the port on loopback, on a VPN, or behind a TLS reverse proxy."
