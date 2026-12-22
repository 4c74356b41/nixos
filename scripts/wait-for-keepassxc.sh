#!/usr/bin/env bash
set -euo pipefail

while true; do
  if [ "$(busctl --user get-property org.freedesktop.secrets /org/freedesktop/secrets/aliases/default org.freedesktop.Secret.Collection Locked 2>/dev/null || true)" = "b false" ]; then
    break
  fi
  sleep 10
done

exec "$@"
