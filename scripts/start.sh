#!/usr/bin/env bash
#
# Brings the gateway up and prints the URL to open.
#
#   ./scripts/start.sh
#
# Writes the .env from the template first if it is missing, so a first run
# needs nothing but this script.

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

if [ ! -f .env ]; then
  cp .env.example .env
  ./scripts/generate-web-key.sh --write
  echo "start.sh: wrote .env from the template with a new web key"
fi

docker compose up -d

key="$(grep '^MAGPIE_WEB_KEY=' .env | cut -d= -f2-)"
bind="$(grep '^MAGPIE_UI_BIND=' .env | cut -d= -f2-)"
port="$(grep '^MAGPIE_UI_PORT=' .env | cut -d= -f2-)"

host="127.0.0.1"
if [ "$bind" != "127.0.0.1" ] && [ -n "$bind" ]; then
  host="$bind"
fi

echo
echo "Gateway:  http://$host:${MAGPIE_GATEWAY_PORT:-3425}"
echo "Browser: http://$host:$port/?k=$key"
echo
echo "The link carries the web key in plain HTTP. Keep it on loopback, on a"
echo "VPN, or behind a TLS reverse proxy."
