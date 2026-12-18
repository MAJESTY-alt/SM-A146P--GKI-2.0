#!/usr/bin/env bash
set -euo pipefail

ROOT="${1:-.}"
FLAVOR="${2:-next}"

ROOT="$(cd "$ROOT" && pwd)"

case "$FLAVOR" in
    next)
        SOURCE="$ROOT/kernel-6.6/KernelSU-Next"
        LABEL="KSUN"
        ;;
    sukisu)
        SOURCE="$ROOT/kernel-6.6/SukiSU-Nova"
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

[[ -d "$SOURCE/.git" ]] || {
    echo "ERROR: Manager source not found: $SOURCE" >&2
    exit 1
}

COMMIT="$(git -C "$SOURCE" rev-parse HEAD)"

if [[ "$FLAVOR" == "finasu" ]]; then
    VERSION="$(git -C "$SOURCE" describe --tags --always)"
    VERSION="${VERSION#v}"

elif [[ "$FLAVOR" == "sukisu" ]]; then
    # Reuse the exact version code from the build that compiled this source
    # tree, so the workflow's later metadata step cannot report a different
    # version if upstream changes while the job is running.
    BUILD_VERSION_FILE="$ROOT/out/dist/sukisu-version-code.txt"
    BUILD_COMMIT_FILE="$ROOT/out/dist/sukisu-source-commit.txt"

    SAVED_COMMIT=""
    if [[ -s "$BUILD_COMMIT_FILE" ]]; then
        SAVED_COMMIT="$(cat "$BUILD_COMMIT_FILE")"
    fi

    if [[ -s "$BUILD_VERSION_FILE" && "$SAVED_COMMIT" == "$COMMIT" ]]; then
        VERSION="$(cat "$BUILD_VERSION_FILE")"
        [[ "$VERSION" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Saved SukiSU version code is invalid: $VERSION" >&2
            exit 1
        }
    else
        # Match SukiSU-Nova/kernel/Makefile exactly:
        # VERSION_BASE=30000, VERSION_OFFSET=4001,
        # and commit count from the upstream GitHub "main" branch.
        # Never fall back to a local/shallow clone count: that can silently
        # produce an outdated value such as 30007.
        API_URL="https://api.github.com/repos/SukiSU-Nova/SukiSU-Nova/commits?sha=main&per_page=1"

        API_HEADERS="$(
            curl -fsSIL \
                --retry 3 \
                --retry-delay 2 \
                --connect-timeout 15 \
                --max-time 60 \
                -H "Accept: application/vnd.github+json" \
                -H "X-GitHub-Api-Version: 2022-11-28" \
                "$API_URL" 2>/dev/null
        )" || {
            echo "ERROR: Could not query SukiSU-Nova GitHub commit pagination." >&2
            echo "Refusing to build with a guessed or outdated KSU_VERSION." >&2
            exit 1
        }

        COUNT="$(
            printf '%s\n' "$API_HEADERS" |
                tr -d '\r' |
                grep -i '^link:' |
                sed -nE 's/.*[?&]page=([0-9]+)>;[[:space:]]*rel="last".*/\1/p' |
                tail -n 1
        )"

        [[ "$COUNT" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Could not read the latest SukiSU-Nova commit count from GitHub." >&2
            echo "GitHub response did not contain a valid last-page Link header." >&2
            exit 1
        }

        VERSION_BASE=30000
        VERSION_OFFSET=4001
        VERSION=$((VERSION_BASE + COUNT - VERSION_OFFSET))

        (( VERSION > 0 )) || {
            echo "ERROR: Invalid SukiSU-Nova version calculated: $VERSION" >&2
            exit 1
        }
    fi

elif [[ "$FLAVOR" == "kazesu" ]]; then
    # Match the existing KazeSU version calculation.
    COUNT="$(
        {
            curl -fsS -D - -o /dev/null \
                "https://git.zako.shirkneko.top:20004/api/v1/repos/KazeSU/KazeSU/commits?sha=main&limit=1" \
                2>/dev/null || true
        } |
            tr -d '\r' |
            sed -n 's/^[Xx]-[Tt]otal-[Cc]ount:[[:space:]]*\([0-9][0-9]*\).*/\1/p' |
            tail -n 1
    )"

    if [[ -z "$COUNT" ]]; then
        COUNT="$(
            git -C "$SOURCE" rev-list --count main 2>/dev/null ||
            git -C "$SOURCE" rev-list --count refs/remotes/origin/main 2>/dev/null ||
            git -C "$SOURCE" rev-list --count HEAD
        )"
    fi

    [[ "$COUNT" =~ ^[0-9]+$ ]] || {
        echo "ERROR: Could not resolve KazeSU commit count: $COUNT" >&2
        exit 1
    }

    VERSION=$((30000 + COUNT + 996))

elif [[ "$FLAVOR" == "next" ]]; then
    BRANCH="$(git -C "$SOURCE" branch --show-current)"
    BASE_BRANCH="${BRANCH%%-*}"

    BASE_COMMIT="$(
        git -C "$SOURCE" merge-base HEAD "refs/remotes/origin/$BASE_BRANCH" 2>/dev/null ||
        git -C "$SOURCE" merge-base HEAD refs/remotes/origin/main 2>/dev/null ||
        git -C "$SOURCE" rev-parse HEAD
    )"

    COUNT="$(git -C "$SOURCE" rev-list --count "$BASE_COMMIT")"
    VERSION=$((30000 + COUNT))
fi

echo "ROOT_LABEL=$LABEL"
echo "ROOT_VERSION=$VERSION"
echo "ROOT_COMMIT=$COMMIT"
