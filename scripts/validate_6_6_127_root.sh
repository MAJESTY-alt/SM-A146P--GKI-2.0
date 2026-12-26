#!/usr/bin/env bash
set -euo pipefail

MANAGER="${1:?Usage: $0 <manager> <repository> <commit> <version> <source> <integration> <config> <Image> <vmlinux> <System.map> <build-log>}"
REPOSITORY="${2:?Missing repository URL}"
COMMIT="${3:?Missing resolved commit}"
VERSION="${4:?Missing expected version}"
SOURCE="${5:?Missing manager source}"
INTEGRATION="${6:?Missing kernel integration path}"
CONFIG="${7:?Missing resolved kernel config}"
IMAGE="${8:?Missing final kernel Image}"
VMLINUX="${9:?Missing linked vmlinux}"
SYSTEM_MAP="${10:?Missing final System.map}"
BUILD_LOG="${11:?Missing KLEAF build log}"
EXPECTED_FULL_VERSION="${12:-}"

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

[[ "$MANAGER" =~ ^(sukisu|finasu|next|kazesu|bakasu)$ ]] ||
    die "Unsupported 6.6.127 manager: $MANAGER"
[[ "$COMMIT" =~ ^[0-9a-f]{40}$ ]] || die "Invalid source commit: $COMMIT"
[[ "$VERSION" =~ ^[0-9]+$ ]] || die "Invalid expected manager version: $VERSION"

ACTUAL_REPOSITORY="$(git -C "$SOURCE" remote get-url origin)"
[[ "$ACTUAL_REPOSITORY" == "$REPOSITORY" ]] ||
    die "Manager source origin mismatch: $ACTUAL_REPOSITORY"
[[ "$(git -C "$SOURCE" rev-parse HEAD)" == "$COMMIT" ]] ||
    die "Manager source commit changed during the build"
[[ -L "$INTEGRATION" ]] ||
    die "Built-in manager integration is not a source symlink"
[[ "$(realpath "$INTEGRATION")" == "$(realpath "$SOURCE/kernel")" ]] ||
    die "Built-in manager integration does not point at the resolved checkout"
grep -Eq 'module_init[[:space:]]*\([[:space:]]*kernelsu_init[[:space:]]*\)' \
    "$SOURCE/kernel/core/init.c" ||
    die "$MANAGER source has no built-in kernelsu_init registration"

grep -Fxq 'CONFIG_KSU=y' "$CONFIG" ||
    die "The final config does not enable built-in CONFIG_KSU"
for artifact in "$IMAGE" "$VMLINUX" "$SYSTEM_MAP" "$BUILD_LOG"; do
    [[ -s "$artifact" ]] || die "Required root validation artifact is missing: $artifact"
done
grep -Eq '[[:space:]][tT][[:space:]]kernelsu_init$' "$SYSTEM_MAP" ||
    die "The linked kernel has no kernelsu_init symbol"

if grep -Eiq \
    'KSU_GIT_VERSION not defined|version fallback|v0\.0\.0-00000000@unknown|unknown@unknown' \
    "$BUILD_LOG"; then
    die "$MANAGER Kbuild reported missing or fallback version metadata"
fi

case "$MANAGER" in
    finasu)
        [[ -n "$EXPECTED_FULL_VERSION" ]] ||
            die "FinaSU expected full version metadata is missing"
        VERSION_PATTERN="KernelSU version:[[:space:]]+$VERSION([^0-9]|$)"
        FULL_VERSION="$(
            sed -nE 's/^.*KernelSU version full:[[:space:]]*([^[:space:]]+).*$/\1/p' \
                "$BUILD_LOG" | tail -n1
        )"
        ;;
    next)
        VERSION_PATTERN="KernelSU-Next version:[[:space:]]+$VERSION([^0-9]|$)"
        FULL_VERSION="$(
            sed -nE 's/^.*KernelSU-Next tag:[[:space:]]*([^[:space:]]+).*$/\1/p' \
                "$BUILD_LOG" | tail -n1
        )"
        ;;
    sukisu)
        VERSION_PATTERN="(SukiSU|KernelSU)[^[:cntrl:]]*version[^0-9]*$VERSION([^0-9]|$)"
        FULL_VERSION="$(
            sed -nE 's/^.*version full:[[:space:]]*([^[:space:]]+).*$/\1/p' \
                "$BUILD_LOG" | tail -n1
        )"
        ;;
    kazesu)
        VERSION_PATTERN="KazeSU version:[[:space:]]+$VERSION[[:space:]]+\\["
        FULL_VERSION="$(
            sed -nE 's/^.*KazeSU version:[[:space:]]*[0-9]+[[:space:]]+\[([^]]+)\].*$/\1/p' \
                "$BUILD_LOG" | tail -n1
        )"
        ;;
    bakasu)
        VERSION_PATTERN="BakaSU version code:[[:space:]]+$VERSION([^0-9]|$)"
        FULL_VERSION="$(
            sed -nE 's/^.*BakaSU version name:[[:space:]]*([^[:space:]]+).*$/\1/p' \
                "$BUILD_LOG" | tail -n1
        )"
        ;;
esac

grep -Eiq "$VERSION_PATTERN" "$BUILD_LOG" ||
    die "$MANAGER Kbuild did not report the expected compiled version $VERSION"
grep -Fq "KLEAF root version argument: $VERSION" "$BUILD_LOG" ||
    die "KLEAF did not receive the expected root version argument $VERSION"
[[ -n "$FULL_VERSION" ]] ||
    die "$MANAGER Kbuild did not report compiled version metadata"
[[ "$FULL_VERSION" != *unknown* && "$FULL_VERSION" != *00000000* ]] ||
    die "$MANAGER compiled full version is a fallback: $FULL_VERSION"
if [[ "$MANAGER" == "finasu" && "$FULL_VERSION" != "$EXPECTED_FULL_VERSION" ]]; then
    die "FinaSU compiled full version does not match the selected source: $FULL_VERSION"
fi

if [[ "$MANAGER" != "next" ]]; then
    [[ "$FULL_VERSION" == *"${COMMIT:0:7}"* ]] ||
        die "$MANAGER compiled metadata does not identify source commit $COMMIT"
fi
grep -aFq -- "$FULL_VERSION" "$VMLINUX" ||
    die "$MANAGER compiled full version is absent from linked vmlinux"
grep -aFq -- "$FULL_VERSION" "$IMAGE" ||
    die "$MANAGER compiled full version is absent from the final Image"

printf '%s\n' "$FULL_VERSION" > "$(dirname "$IMAGE")/root-manager-full-version.txt"
printf '6.6.127 root integration validated: manager=%s repository=%s commit=%s version=%s full=%s\n' \
    "$MANAGER" "$REPOSITORY" "$COMMIT" "$VERSION" "$FULL_VERSION"
