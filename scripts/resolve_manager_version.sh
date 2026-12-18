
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

        echo "Using saved SukiSU version code: $VERSION" >&2

    else

        MAKEFILE="$SOURCE/kernel/Makefile"

        [[ -f "$MAKEFILE" ]] || {
            echo "ERROR: SukiSU kernel Makefile not found." >&2
            exit 1
        }

        # Read the version constants from the actual upstream Makefile.
        VERSION_BASE="$(
            sed -nE \
                's/^VERSION_BASE[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' \
                "$MAKEFILE" | head -n1
        )"

        VERSION_OFFSET="$(
            sed -nE \
                's/^VERSION_OFFSET[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' \
                "$MAKEFILE" | head -n1
        )"

        [[ "$VERSION_BASE" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Could not read SukiSU VERSION_BASE." >&2
            exit 1
        }

        [[ "$VERSION_OFFSET" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Could not read SukiSU VERSION_OFFSET." >&2
            exit 1
        }

        echo "SukiSU version constants: BASE=$VERSION_BASE OFFSET=$VERSION_OFFSET" >&2

        # Upstream uses the SukiSU-Nova GitHub main branch.
        # It checks the GitHub pagination Link header first.
        API_URL="https://api.github.com/repos/SukiSU-Nova/SukiSU-Nova/commits?sha=main&per_page=1"

        echo "Resolving SukiSU version using upstream GitHub API method." >&2

        AUTH_HEADER=()

        if [[ -n "${GITHUB_TOKEN:-}" ]]; then
            AUTH_HEADER=(-H "Authorization: Bearer $GITHUB_TOKEN")
        elif [[ -n "${GH_TOKEN:-}" ]]; then
            AUTH_HEADER=(-H "Authorization: Bearer $GH_TOKEN")
        fi

        API_HEADERS=""

        if API_HEADERS="$(
            curl -fsSI \
                --retry 3 \
                --retry-delay 2 \
                --connect-timeout 15 \
                --max-time 60 \
                -H "Accept: application/vnd.github+json" \
                -H "User-Agent: MAJESTY-Kernel-Version-Resolver" \
                "${AUTH_HEADER[@]}" \
                "$API_URL" 2>/dev/null
        )"; then

            COUNT="$(
                printf '%s\n' "$API_HEADERS" |
                    tr -d '\r' |
                    grep -i '^link:' |
                    sed -nE \
                        's/.*[?&]page=([0-9]+)[^>]*>;[[:space:]]*rel="last".*/\1/p' |
                    tail -n1
            )"

        else
            COUNT=""
            echo "WARNING: GitHub API request failed; trying local Git count." >&2
        fi

        COUNT_SOURCE="GitHub API"

        # Match upstream's local Git fallback if the API count is unavailable.
        if [[ ! "$COUNT" =~ ^[0-9]+$ ]]; then

            echo "GitHub pagination count unavailable." >&2
            echo "Fetching upstream SukiSU main branch for local fallback." >&2

            git -C "$SOURCE" fetch --quiet --force origin \
                "+refs/heads/main:refs/remotes/origin/main" 2>/dev/null || true

            if git -C "$SOURCE" rev-parse --verify --quiet \
                refs/remotes/origin/main >/dev/null; then

                COUNT="$(
                    git -C "$SOURCE" rev-list --count refs/remotes/origin/main
                )"

            elif git -C "$SOURCE" rev-parse --verify --quiet \
                refs/heads/main >/dev/null; then

                COUNT="$(
                    git -C "$SOURCE" rev-list --count refs/heads/main
                )"

            else
                COUNT=""
            fi

            COUNT_SOURCE="local Git main branch"
        fi

        [[ "$COUNT" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Unable to resolve SukiSU main branch commit count." >&2
            echo "Neither GitHub pagination nor local Git fallback worked." >&2
            exit 1
        }

        (( COUNT > VERSION_OFFSET )) || {
            echo "ERROR: SukiSU commit count is too low: $COUNT" >&2
            exit 1
        }

        # Exact upstream formula:
        # KSU_VERSION = VERSION_BASE + LOCAL_COUNT - VERSION_OFFSET
        VERSION=$((VERSION_BASE + COUNT - VERSION_OFFSET))

        [[ "$VERSION" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Invalid calculated SukiSU version: $VERSION" >&2
            exit 1
        }

        (( VERSION >= 40000 )) || {
            echo "ERROR: Resolved SukiSU version is unexpectedly low: $VERSION" >&2
            echo "Refusing to build a potentially mismatched kernel." >&2
            exit 1
        }

        echo "SukiSU count source: $COUNT_SOURCE" >&2
        echo "SukiSU main commit count: $COUNT" >&2
        echo "SukiSU version calculation: $VERSION_BASE + $COUNT - $VERSION_OFFSET" >&2
        echo "Resolved SukiSU version code: $VERSION" >&2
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
