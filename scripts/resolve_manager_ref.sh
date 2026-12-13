
#!/usr/bin/env bash
set -euo pipefail

FLAVOR="${1:?Missing root flavor}"
SOURCE="${2:?Missing source directory}"
OVERRIDE="${3:-}"

cd "$SOURCE"

git fetch --quiet --tags origin

if [[ -n "$OVERRIDE" ]]; then
    echo "Using manually selected ref: $OVERRIDE"
    git checkout --quiet "$OVERRIDE"
    exit 0
fi

case "$FLAVOR" in
    finasu|kazesu)
        LATEST_TAG="$(git tag --list 'v[0-9]*' \
            --sort=-version:refname | head -n1)"

        [[ -n "$LATEST_TAG" ]] || {
            echo "ERROR: No stable version tags found" >&2
            exit 1
        }

        git checkout --quiet "$LATEST_TAG"
        echo "Selected release: $LATEST_TAG"
        ;;

    sukisu)
        git fetch --quiet origin builtin-new
        git checkout --quiet -B builtin-new FETCH_HEAD
        echo "Selected branch: builtin-new"
        ;;

    next)
        git fetch --quiet origin dev-susfs
        git checkout --quiet -B dev-susfs FETCH_HEAD
        echo "Selected branch: dev-susfs"
        ;;

    *)
        echo "ERROR: Unknown root flavor: $FLAVOR" >&2
        exit 1
        ;;
esac

echo "Selected commit: $(git rev-parse HEAD)"
echo "Selected version: $(git describe --tags --always)"
