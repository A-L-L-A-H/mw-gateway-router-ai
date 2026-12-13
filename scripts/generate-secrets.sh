#!/usr/bin/env bash
#
# Fills the three secrets Bifrost needs in .env:
#
#   BIFROST_ENCRYPTION_KEY   protects the persisted configuration
#   BIFROST_ADMIN_PASSWORD   the dashboard's admin password
#   BIFROST_SETUP_TOKEN      the bootstrap secret for the first admin account
#
#   ./scripts/generate-secrets.sh              # fill the empty ones in .env
#   ./scripts/generate-secrets.sh --force      # replace all of them
#
# The encryption key must stay the same across restarts, upgrades, backups
# and restores: changing it makes the stored provider credentials unreadable.
# The script therefore only writes a value that is still empty, unless it is
# told to replace them.

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
env_file="$repo_root/.env"

force=0
case "${1:-}" in
  --force|-f) force=1 ;;
  "") ;;
  *)
    echo "usage: $(basename "$0") [--force]" >&2
    exit 2
    ;;
esac

if command -v openssl >/dev/null 2>&1; then
  random_hex() { openssl rand -hex 32; }
  random_password() { openssl rand -base64 24 | tr -d '\n'; }
elif [ -r /dev/urandom ]; then
  random_hex() { od -An -tx1 -N32 /dev/urandom | tr -d ' \n'; echo; }
  random_password() { od -An -tx1 -N24 /dev/urandom | tr -d ' \n'; echo; }
else
  echo "generate-secrets: need openssl or /dev/urandom" >&2
  exit 1
fi

if [ ! -f "$env_file" ]; then
  cp "$repo_root/.env.example" "$env_file"
  echo "generate-secrets: wrote .env from the template"
fi

# set_var NAME VALUE — writes the value into .env, replacing the line if it is
# there. A value that is already set is kept, unless --force was given.
set_var() {
  local name="$1" value="$2" current
  current="$(grep "^$name=" "$env_file" | head -n1 | cut -d= -f2-)"
  if [ -n "$current" ] && [ "$force" -eq 0 ]; then
    return 0
  fi
  if grep -q "^$name=" "$env_file"; then
    sed -i "s|^$name=.*|$name=$value|" "$env_file"
  else
    printf '\n%s=%s\n' "$name" "$value" >>"$env_file"
  fi
  echo "generate-secrets: set $name"
}

set_var BIFROST_ENCRYPTION_KEY "$(random_hex)"
set_var BIFROST_ADMIN_PASSWORD "$(random_password)"
set_var BIFROST_SETUP_TOKEN "$(random_hex)"
set_var BIFROST_VK_DEFAULT "sk-bf-$(random_hex)"

chmod 600 "$env_file"
echo "generate-secrets: done. The admin password is in .env."
