
#!/usr/bin/env bash
# MAJESTY - Root manager build metadata resolver
# Reports the exact manager source revision used by the build.
# Does not change or update the checked-out source.

set -euo pipefail

ROOT="${1:-.}"
FLAVOR="${2:-next}"

case "$FLAVOR" in
    next)
        SOURCE="$ROOT/kernel-6.6/KernelSU-Next"
        LABEL="NEXT"
        ;;
    sukisu)
        SOURCE="$ROOT/kernel-6.6/SukiSU-Ultra"
        LABEL="SUKISU"
        ;;
    finasu)
        SOURCE="$ROOT/FinaSU"
        LABEL="FINASU"
        ;;
    kazesu)
        SOURCE="$ROOT/kernel-6.6/KernelSU"
        LABEL="KAZESU"
        ;;
    none)
        echo "ROOT_LABEL=NONE"
        echo "ROOT_VERSION=none"
        echo "ROOT_COMMIT=none"
        exit 0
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
TAG="$(git -C "$SOURCE" describe --tags --exact-match HEAD 2>/dev/null || true)"

if [[ -n "$TAG" ]]; then
    VERSION="$TAG"
else
    VERSION="commit-${SHORT_COMMIT}"
fi

echo "ROOT_LABEL=$LABEL"
echo "ROOT_VERSION=$VERSION"
echo "ROOT_COMMIT=$COMMIT"

echo "Manager: $LABEL"
echo "Version: $VERSION"
echo "Commit: $COMMIT"
