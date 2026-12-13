#!/usr/bin/env bash
#
# Prints a MAGPIE_WEB_KEY for the browser UI, or writes it into .env.
#
#   ./scripts/generate-web-key.sh              # print the key
#   ./scripts/generate-web-key.sh --write      # set it in .env
#
# The key is 32 hex characters: 16 or more, which is what Magpie requires,
# drawn from the characters it allows (letters, digits, "-", ".", "_", "~").

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
env_file="$repo_root/.env"

generate() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 16
  elif command -v /dev/urandom >/dev/null 2>&1; then
    od -An -tx1 -N16 /dev/urandom | tr -d ' \n'
    echo
  else
    echo "generate-web-key: need openssl or /dev/urandom" >&2
    exit 1
  fi
}

case "${1:-}" in
  --write|-w)
    key="$(generate)"
    if [ -f "$env_file" ]; then
      # Replace the line if it is already there, so a second run does not
      # leave two MAGPIE_WEB_KEY entries for Docker to complain about.
      if grep -q '^MAGPIE_WEB_KEY=' "$env_file"; then
        sed -i "s|^MAGPIE_WEB_KEY=.*|MAGPIE_WEB_KEY=$key|" "$env_file"
      else
        printf '\nMAGPIE_WEB_KEY=%s\n' "$key" >>"$env_file"
      fi
    else
      cp "$repo_root/.env.example" "$env_file"
      sed -i "s|^MAGPIE_WEB_KEY=.*|MAGPIE_WEB_KEY=$key|" "$env_file"
    fi
    chmod 600 "$env_file"
    echo "generate-web-key: wrote MAGPIE_WEB_KEY to $(basename "$env_file")"
    ;;
  "")
    generate
    ;;
  *)
    echo "usage: $(basename "$0") [--write]" >&2
    exit 2
    ;;
esac
