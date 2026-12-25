#!/usr/bin/env bash
set -euo pipefail

fetch_project() {
  local path url revision repo_root
  path="$(realpath -m "$1")"
  url="$2"
  revision="$3"

  mkdir -p "$path"
  repo_root="$(git -C "$path" rev-parse --show-toplevel 2>/dev/null || true)"
  if [[ "$repo_root" == "$path" ]]; then
    if git -C "$path" remote get-url origin >/dev/null 2>&1; then
      git -C "$path" remote set-url origin "$url"
    else
      git -C "$path" remote add origin "$url"
    fi
    if [[ "$revision" =~ ^[0-9a-f]{40}$ ]] &&
      [[ "$(git -C "$path" rev-parse HEAD 2>/dev/null || true)" == "$revision" ]]; then
      echo "KLEAF_PROJECT_CACHE_HIT path=$path revision=$revision"
      return 0
    fi
  else
    git -C "$path" init --quiet
    git -C "$path" remote add origin "$url"
  fi

  local attempt=1
  until git -C "$path" fetch --depth=1 origin "$revision"; do
    if [[ "$attempt" -ge 3 ]]; then
      echo "ERROR: Failed to fetch $revision from $url after $attempt attempts" >&2
      return 1
    fi
    echo "Retrying KLEAF dependency fetch ($attempt/3): $path" >&2
    sleep "$((attempt * 5))"
    attempt=$((attempt + 1))
  done
  git -C "$path" checkout --force --detach FETCH_HEAD
}
