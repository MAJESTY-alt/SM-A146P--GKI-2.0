
#!/usr/bin/env bash
set -euo pipefail

ROOT="${1:-.}"
FLAVOR="${2:-next}"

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
    # Match SukiSU-Nova kernel/Kbuild.
    COUNT="$(
        curl -fsS -D - -o /dev/null \
            "https://git.zako.shirkneko.top:20004/api/v1/repos/shirkneko/SukiSU/commits?sha=main&limit=1" 2>/dev/null |
        tr -d '\r' |
        sed -n 's/^[Xx]-[Tt]otal-[Cc]ount:[[:space:]]*\([0-9][0-9]*\).*/\1/p' |
        tail -n 1
    )"

    if [[ -z "$COUNT" ]]; then
        COUNT="$(
            git -C "$SOURCE" rev-list --count main 2>/dev/null ||
            git -C "$SOURCE" rev-list --count refs/remotes/origin/main 2>/dev/null ||
            true
        )"
    fi

    if [[ -n "$COUNT" ]]; then
        VERSION=$((30000 + COUNT + 996))
    else
        VERSION=30000
    fi
 
 elif [[ "$FLAVOR" == "kazesu" ]]; then
    # Match KazeSU kernel/Kbuild.
    # Try the upstream commit-count API first.
    # If it fails, fall back to the local Git history.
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
