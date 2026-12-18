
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

    # Reuse the exact version code from the kernel build.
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

        # Official SukiSU repository:
        # https://git.zako.shirkneko.top:20004/shirkneko/SukiSU
        #
        # Do NOT use the GitHub mirror's commit count here.
        # Resolve the official main branch commit count instead.

        API_URL="${SUKISU_VERSION_API_URL:-https://git.nya.shirkneko.top:20003/api/v1/repos/shirkneko/SukiSU/commits?sha=main&limit=1}"
        
        echo "Resolving SukiSU version from official Forgejo API"
        echo "API: $API_URL"

        API_HEADERS="$(
            curl -fsSL \
                --retry 3 \
                --retry-delay 2 \
                --connect-timeout 15 \
                --max-time 60 \
                -H "Accept: application/json" \
                -H "User-Agent: MAJESTY-Kernel-Version-Resolver" \
                -D - \
                -o /dev/null \
                "$API_URL"
        )" || {
            echo "ERROR: Could not query the official SukiSU Forgejo API." >&2
            echo "Refusing to use an outdated GitHub mirror count." >&2
            exit 1
        }

        # First choice: Forgejo/Gitea total-count header.
        COUNT="$(
            printf '%s\n' "$API_HEADERS" |
                tr -d '\r' |
                awk '
                    tolower($1) == "x-total-count:" {
                        value = $2
                    }
                    END {
                        print value
                    }
                '
        )"

        # Second choice: pagination Link header.
        if [[ ! "$COUNT" =~ ^[0-9]+$ ]]; then
            COUNT="$(
                printf '%s\n' "$API_HEADERS" |
                    tr -d '\r' |
                    grep -i '^link:' |
                    sed -nE \
                        's/.*[?&]page=([0-9]+)[^>]*>;[[:space:]]*rel="last".*/\1/p' |
                    tail -n 1
            )"
        fi

        [[ "$COUNT" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Could not resolve the official SukiSU main branch commit count." >&2
            echo "Forgejo did not return a valid X-Total-Count or last-page Link header." >&2
            exit 1
        }

        # Match the SukiSU builtin-new kernel Makefile:
        # VERSION_BASE=30000
        # VERSION_OFFSET=4001
        VERSION_BASE=30000
        VERSION_OFFSET=4001

        VERSION=$((VERSION_BASE + COUNT - VERSION_OFFSET))

        (( VERSION > 0 )) || {
            echo "ERROR: Invalid SukiSU version calculated: $VERSION" >&2
            exit 1
        }

        # Safety check: do not silently build with the old 30007 value.
        # The currently installed Manager reports version code 41184.
        if (( VERSION < 40000 )); then
            echo "ERROR: Resolved SukiSU version is unexpectedly low: $VERSION" >&2
            echo "Expected the current 4xxxx Manager version series." >&2
            echo "Refusing to build a potentially mismatched kernel." >&2
            exit 1
        fi

        echo "SukiSU official main commit count: $COUNT"
        echo "SukiSU version calculation: $VERSION_BASE + $COUNT - $VERSION_OFFSET"
    fi

elif [[ "$FLAVOR" == "kazesu" ]]; then

    COUNT="$(
        {
            curl -fsS -D - -o /dev/null \
                "https://git.nya.shirkneko.top:20003/api/v1/repos/KazeSU/KazeSU/commits?sha=main&limit=1" \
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
