
#!/usr/bin/env bash
# Resolve and validate the GitHub release tag.
# Usage: bash scripts/resolve_release_tag.sh MODE CUSTOM_TAG
# MODE: stable or prerelease
# CUSTOM_TAG: optional, e.g. 1.0.2 or v1.0.2

set -euo pipefail

MODE="${1:-}"
CUSTOM_TAG="${2:-}"

die() {
    echo "::error::$*"
    exit 1
}

[[ "$MODE" == "stable" || "$MODE" == "prerelease" ]] ||
    die "Release mode must be stable or prerelease."

git fetch --force --tags origin

if [[ -n "$CUSTOM_TAG" ]]; then
    VERSION="${CUSTOM_TAG#v}"
    VERSION="${VERSION#-}"

    [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z.-]+)?$ ]] ||
        die "Invalid release version: $CUSTOM_TAG"

    if [[ "$MODE" == "stable" && "$VERSION" == *-* ]]; then
        die "Stable releases cannot contain prerelease suffixes."
    fi

    RELEASE_TAG="v${VERSION}"

else
    [[ "$MODE" == "stable" ]] ||
        die "Enter a custom prerelease tag, e.g. 1.0.2-beta.1."

    LATEST="$(
        git tag --list |
        sed -E 's/^v-?/v/' |
        grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' |
        sed 's/^v//' |
        sort -V |
        tail -n 1 || true
    )"

    if [[ -z "$LATEST" ]]; then
        NEXT="1.0.0"
    else
        IFS='.' read -r MAJOR MINOR PATCH <<< "$LATEST"
        PATCH=$((PATCH + 1))
        NEXT="${MAJOR}.${MINOR}.${PATCH}"
    fi

    RELEASE_TAG="v${NEXT}"
fi

if git ls-remote --exit-code --tags origin \
    "refs/tags/${RELEASE_TAG}" >/dev/null 2>&1; then
    die "Release tag already exists: $RELEASE_TAG"
fi

echo "Resolved release tag: $RELEASE_TAG"

if [[ -n "${GITHUB_ENV:-}" ]]; then
    echo "RELEASE_TAG=$RELEASE_TAG" >> "$GITHUB_ENV"
fi
