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
INIT_REGISTRATION="$(
    bash "$(dirname "$0")/check_manager_init_registration.sh" "$SOURCE/kernel"
)" || die "$MANAGER source has no built-in kernelsu_init registration"
printf 'Expected initialization registration: %s\n' "$INIT_REGISTRATION"

grep -Fxq 'CONFIG_KSU=y' "$CONFIG" ||
    die "The final config does not enable built-in CONFIG_KSU"
for artifact in "$IMAGE" "$VMLINUX" "$SYSTEM_MAP" "$BUILD_LOG"; do
    [[ -s "$artifact" ]] || die "Required root validation artifact is missing: $artifact"
done
grep -Eq '[[:space:]][tT][[:space:]]kernelsu_init$' "$SYSTEM_MAP" ||
    die "The linked kernel has no kernelsu_init symbol"
grep -Eq '[[:space:]][bBdDgGrR][[:space:]]ksu_cred$' "$SYSTEM_MAP" ||
    die "The linked kernel has no ksu_cred symbol"
nm -A --defined-only "$VMLINUX" |
    awk '$NF == "kernelsu_init" { found = 1 } END { exit !found }' ||
    die "The linked vmlinux has no defined kernelsu_init symbol"
nm -A --defined-only "$VMLINUX" |
    awk '$NF == "ksu_cred" { found = 1 } END { exit !found }' ||
    die "The linked vmlinux has no defined ksu_cred symbol"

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
            sed -nE \
                's/^.*SukiSU version:[[:space:]]*[0-9]+[[:space:]]+\[([^]]+)\].*$/\1/p' \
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
if [[ "$MANAGER" == "finasu" ]]; then
    GIT_VERSION="$(git -C "$SOURCE" rev-list --count HEAD)"
    GIT_TAG="$(
        git -C "$SOURCE" describe --tags --abbrev=0 HEAD | sed 's/^v//'
    )"
    grep -Fq "KLEAF root Git version argument: $GIT_VERSION" "$BUILD_LOG" ||
        die "KLEAF did not receive FinaSU's resolved Git version"
    grep -Fq "KLEAF root Git tag argument: $GIT_TAG" "$BUILD_LOG" ||
        die "KLEAF did not receive FinaSU's resolved Git tag"
fi
[[ -n "$FULL_VERSION" ]] ||
    die "$MANAGER Kbuild did not report compiled version metadata"
[[ "$FULL_VERSION" != *unknown* && "$FULL_VERSION" != *00000000* ]] ||
    die "$MANAGER compiled full version is a fallback: $FULL_VERSION"
if [[ "$MANAGER" == "finasu" && "$FULL_VERSION" != "$EXPECTED_FULL_VERSION" ]]; then
    die "FinaSU compiled full version does not match the selected source: $FULL_VERSION"
fi
if [[ "$MANAGER" == "next" && "$FULL_VERSION" != "$EXPECTED_FULL_VERSION" ]]; then
    die "KernelSU-Next compiled tag does not match the selected source: $FULL_VERSION"
fi

if [[ "$MANAGER" != "next" && "$MANAGER" != "sukisu" ]]; then
    [[ "$FULL_VERSION" == *"${COMMIT:0:7}"* ]] ||
        die "$MANAGER compiled metadata does not identify source commit $COMMIT"
fi
grep -aFq -- "$FULL_VERSION" "$VMLINUX" ||
    die "$MANAGER compiled full version is absent from linked vmlinux"
grep -aFq -- "$FULL_VERSION" "$IMAGE" ||
    die "$MANAGER compiled full version is absent from the final Image"
if [[ "$MANAGER" == "next" ]]; then
    grep -Fq "KLEAF root Git version argument: $((VERSION - 30000))" "$BUILD_LOG" ||
        die "KLEAF did not receive KernelSU-Next's resolved Git version"
    grep -Fq "KLEAF root Git tag argument: $EXPECTED_FULL_VERSION" "$BUILD_LOG" ||
        die "KLEAF did not receive KernelSU-Next's resolved tag"
fi

printf '%s\n' "$FULL_VERSION" > "$(dirname "$IMAGE")/root-manager-full-version.txt"
printf '6.6.127 root integration validated: manager=%s repository=%s commit=%s version=%s full=%s\n' \
    "$MANAGER" "$REPOSITORY" "$COMMIT" "$VERSION" "$FULL_VERSION"
