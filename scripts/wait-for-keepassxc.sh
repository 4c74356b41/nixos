#!/usr/bin/env bash
set -euo pipefail

wait_keypass=false
wait_network=false

while [ "$#" -gt 0 ]; do
  case "$1" in
    --wait-keypass)
      wait_keypass=true
      shift
      ;;
    --wait-network)
      wait_network=true
      shift
      ;;
    --)
      shift
      break
      ;;
    *)
      break
      ;;
  esac
done

if [ "$wait_keypass" = true ]; then
  while true; do
    if [ "$(busctl --user get-property org.freedesktop.secrets /org/freedesktop/secrets/aliases/default org.freedesktop.Secret.Collection Locked 2>/dev/null || true)" = "b false" ]; then
      break
    fi
    sleep 10
  done
fi

if [ "$wait_network" = true ]; then
  while ! curl -fsS --max-time 3 -o /dev/null https://www.google.com/generate_204 2>/dev/null; do
    sleep 3
  done
fi

exec "$@"
