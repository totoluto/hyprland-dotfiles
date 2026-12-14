#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
case "${1:-}" in
  --doctor|--packages|--services)
    [[ $# == 1 ]] || { echo "$1 must be used on its own." >&2; exit 2; }
    exec bash "$repo/scripts/session.sh" "$1"
    ;;
esac
exec python3 -B "$repo/scripts/deploy.py" "$@"
