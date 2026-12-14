#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
args=()
for arg in "$@"; do
  case "$arg" in
    --repo-only) echo 'Repository migration is retired; no files changed.' >&2; exit 2 ;;
    --system-only|-y|--yes) ;; # Compatibility only; no system changes are made.
    --dry-run|--keep-lua|--review-lua|-h|--help) args+=("$arg") ;;
    *) echo "Unknown legacy migration option: $arg" >&2; exit 2 ;;
  esac
done
exec bash "$repo/install.sh" "${args[@]}"
