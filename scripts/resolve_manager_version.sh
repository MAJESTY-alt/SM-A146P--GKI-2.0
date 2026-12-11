
#!/usr/bin/env bash

set -euo pipefail

ROOT="${1:-.}"
FLAVOR="${2:-finasu}"

case "$FLAVOR" in
    sukisu)
        SOURCE="$ROOT/kernel-6.6/SukiSU-Nova"
        LABEL="SUKISU-NOVA"
        ;;
    finasu)
        SOURCE="$ROOT/FinaSU"
        LABEL="FINASU"
        ;;
    *)
        echo "ERROR: Unknown root flavor: $FLAVOR" >&2
        exit 1
        ;;
esac

if [[ ! -d "$SOURCE/.git" ]]; then
    echo "ERROR: Manager source not found: $SOURCE" >&2
    exit 1
fi

COMMIT="$(git -C "$SOURCE" rev-parse HEAD)"
SHORT_COMMIT="$(git -C "$SOURCE" rev-parse --short=12 HEAD)"

TAG="$(git -C "$SOURCE" describe \
    --tags --exact-match HEAD 2>/dev/null || true)"

if [[ -n "$TAG" ]]; then
    VERSION="$TAG"
else
    VERSION="commit-${SHORT_COMMIT}"
fi

echo "ROOT_LABEL=$LABEL"
echo "ROOT_VERSION=$VERSION"
echo "ROOT_COMMIT=$COMMIT"
