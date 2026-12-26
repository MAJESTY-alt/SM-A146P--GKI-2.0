#!/usr/bin/env bash
set -euo pipefail

MANAGER="${1:?Usage: $0 <manager> <kernel-source> <kernel-commit> <kernel-release> <manager-version> <manager-full-version> <manager-source> <config> <Image> <vmlinux> <System.map> <build-log> <ZIP> <AnyKernel-script> <report>}"
KERNEL_SOURCE="${2:?Missing kernel source selection}"
KERNEL_COMMIT="${3:?Missing kernel source commit}"
KERNEL_RELEASE="${4:?Missing kernel release}"
MANAGER_VERSION="${5:?Missing manager numeric version}"
MANAGER_FULL_VERSION="${6:?Missing manager full version}"
MANAGER_SOURCE="${7:?Missing root manager source}"
CONFIG="${8:?Missing final kernel config}"
IMAGE="${9:?Missing final kernel Image}"
VMLINUX="${10:?Missing linked vmlinux}"
SYSTEM_MAP="${11:?Missing final System.map}"
BUILD_LOG="${12:?Missing kernel build log}"
ZIP_FILE="${13:?Missing AnyKernel ZIP}"
ANYKERNEL_SCRIPT="${14:?Missing checked-in AnyKernel installer script}"
REPORT="${15:?Missing report output path}"

die() {
    printf 'ERROR: root artifact audit (%s/%s): %s\n' \
        "$KERNEL_SOURCE" "$MANAGER" "$*" >&2
    exit 1
}

[[ "$MANAGER" =~ ^(next|finasu|sukisu|kazesu|bakasu)$ ]] ||
    die "unsupported root manager: $MANAGER"
[[ "$KERNEL_SOURCE" =~ ^6\.6\.(89|127)$ ]] ||
    die "unsupported kernel source: $KERNEL_SOURCE"
[[ "$KERNEL_COMMIT" =~ ^[0-9a-f]{40}$ ]] ||
    die "invalid kernel source commit: $KERNEL_COMMIT"
[[ "$MANAGER_VERSION" =~ ^[0-9]+$ ]] ||
    die "invalid manager version: $MANAGER_VERSION"
[[ -n "$MANAGER_FULL_VERSION" ]] ||
    die "resolved full manager version is missing"

MANAGER_REPOSITORY="$(git -C "$MANAGER_SOURCE" remote get-url origin)"
MANAGER_COMMIT="$(git -C "$MANAGER_SOURCE" rev-parse HEAD)"
MANAGER_REF="$(git -C "$MANAGER_SOURCE" describe --tags --always)"
case "$MANAGER" in
    next) EXPECTED_REPOSITORY="https://github.com/pershoot/KernelSU-Next.git" ;;
    finasu) EXPECTED_REPOSITORY="https://github.com/LyraVoid/FinaSU.git" ;;
    sukisu) EXPECTED_REPOSITORY="https://git.nya.shirkneko.top:20003/shirkneko/SukiSU.git" ;;
    kazesu) EXPECTED_REPOSITORY="https://github.com/KazeSU/KazeSU.git" ;;
    bakasu) EXPECTED_REPOSITORY="https://github.com/Baka-SU/BakaSU.git" ;;
esac
[[ "$MANAGER_REPOSITORY" == "$EXPECTED_REPOSITORY" ]] ||
    die "manager source repository is $MANAGER_REPOSITORY, expected $EXPECTED_REPOSITORY"
[[ "$MANAGER_REPOSITORY" == "$(cat "$(dirname "$REPORT")/root-manager-repository.txt")" ]] ||
    die "manager source repository differs from the recorded build repository"
[[ "$MANAGER_COMMIT" == "$(cat "$(dirname "$REPORT")/root-manager-commit.txt")" ]] ||
    die "manager source commit differs from the recorded build commit"
[[ "$MANAGER_VERSION" == "$(cat "$(dirname "$REPORT")/root-manager-version.txt")" ]] ||
    die "manager version differs from the recorded build version"
[[ "$MANAGER_FULL_VERSION" == "$(cat "$(dirname "$REPORT")/root-manager-full-version.txt")" ]] ||
    die "compiled manager version differs from the recorded build version"
[[ -s "$(dirname "$REPORT")/root-manager-version-name.txt" ]] ||
    die "manager source/app version name was not recorded"

for artifact in "$CONFIG" "$IMAGE" "$VMLINUX" "$SYSTEM_MAP" "$BUILD_LOG" "$ZIP_FILE"; do
    [[ -s "$artifact" ]] || die "required build artifact is missing: $artifact"
done
grep -Fxq 'CONFIG_KSU=y' "$CONFIG" ||
    die "final config does not enable built-in CONFIG_KSU=y"

INIT_REGISTRATION="$(
    bash "$(dirname "$0")/check_manager_init_registration.sh" "$MANAGER_SOURCE/kernel"
)" || die "source has no built-in kernelsu_init registration"

grep -Eq '[[:space:]][tT][[:space:]]kernelsu_init$' "$SYSTEM_MAP" ||
    die "System.map does not define kernelsu_init"
grep -Eq '[[:space:]][bBdDgGrR][[:space:]]ksu_cred$' "$SYSTEM_MAP" ||
    die "System.map does not define ksu_cred"
VMLINUX_SYMBOLS="$(nm -A --defined-only "$VMLINUX")" ||
    die "cannot read symbols from linked vmlinux"
grep -Eq '[[:space:]][tT][[:space:]]kernelsu_init$' <<< "$VMLINUX_SYMBOLS" ||
    die "linked vmlinux does not define kernelsu_init"
grep -Eq '[[:space:]][bBdDgGrR][[:space:]]ksu_cred$' <<< "$VMLINUX_SYMBOLS" ||
    die "linked vmlinux does not define ksu_cred"

case "$MANAGER" in
    next)
        VERSION_PATTERN="KernelSU-Next version:[[:space:]]+$MANAGER_VERSION([^0-9]|$)"
        ;;
    finasu)
        VERSION_PATTERN="KernelSU version:[[:space:]]+$MANAGER_VERSION([^0-9]|$)"
        ;;
    sukisu)
        VERSION_PATTERN="SukiSU version:[[:space:]]+$MANAGER_VERSION[[:space:]]+\\["
        ;;
    kazesu)
        VERSION_PATTERN="KazeSU version:[[:space:]]+$MANAGER_VERSION[[:space:]]+\\["
        ;;
    bakasu)
        VERSION_PATTERN="BakaSU version code:[[:space:]]+$MANAGER_VERSION([^0-9]|$)"
        ;;
esac
grep -Eiq "$VERSION_PATTERN" "$BUILD_LOG" ||
    die "compiled manager version does not match $MANAGER_VERSION"
grep -aFq -- "$MANAGER_FULL_VERSION" "$VMLINUX" ||
    die "compiled full manager version is absent from linked vmlinux"
grep -aFq -- "$MANAGER_FULL_VERSION" "$IMAGE" ||
    die "compiled full manager version is absent from the final Image"

[[ "$(basename "$ZIP_FILE")" == "$(cat "$(dirname "$REPORT")/anykernel-filename.txt")" ]] ||
    die "ZIP filename does not match the recorded artifact name"
unzip -t "$ZIP_FILE" >/dev/null ||
    die "AnyKernel ZIP integrity test failed"
unzip -p "$ZIP_FILE" Image | cmp - "$IMAGE" ||
    die "AnyKernel packaged Image differs from the compiled Image"
unzip -p "$ZIP_FILE" anykernel.sh | cmp - "$ANYKERNEL_SCRIPT" ||
    die "AnyKernel installer script differs from the checked-in script"
unzip -p "$ZIP_FILE" anykernel.sh | grep -Fxq 'device.name1=a14xm' ||
    die "AnyKernel installer metadata does not target a14xm"

MANAGER_SIGNATURES="$(
    grep -E 'KernelSU Manager (signature|package name|second signature)' "$BUILD_LOG" |
        sed 's/^[[:space:]]*//' | sort -u || true
)"
[[ -n "$MANAGER_SIGNATURES" ]] ||
    MANAGER_SIGNATURES="Not reported by the selected manager Kbuild"
FINASU_APK_REPORT=""
if [[ "$MANAGER" == "finasu" ]]; then
    FINASU_APK_REPORT="$(
        bash "$(dirname "$0")/verify_finasu_manager_apk.sh" \
            "$MANAGER_SOURCE" "$MANAGER_VERSION" \
            "$(cat "$(dirname "$REPORT")/root-manager-tag.txt")" "$BUILD_LOG"
    )" || die "selected FinaSU manager APK does not match the kernel integration"
fi

IMAGE_SHA256="$(sha256sum "$IMAGE" | cut -d' ' -f1)"
CONFIG_SHA256="$(sha256sum "$CONFIG" | cut -d' ' -f1)"
ZIP_SHA256="$(sha256sum "$ZIP_FILE" | cut -d' ' -f1)"
ROOT_SYMBOLS="$(grep -E '[[:space:]](kernelsu_init|ksu_cred)$' "$SYSTEM_MAP")"
VMLINUX_ROOT_SYMBOLS="$(
    grep -E '[[:space:]](kernelsu_init|ksu_cred)$' <<< "$VMLINUX_SYMBOLS"
)"
MANAGER_BRANCH="$(git -C "$MANAGER_SOURCE" branch --show-current)"
[[ -n "$MANAGER_BRANCH" ]] || MANAGER_BRANCH=DETACHED

{
    echo "ROOT INTEGRATION AUDIT: PASS"
    echo "Configuration identity: ${KERNEL_SOURCE}-${MANAGER}-${KERNEL_RELEASE}"
    echo "Kernel version: $KERNEL_SOURCE ($KERNEL_RELEASE)"
    echo "Kernel source commit: $KERNEL_COMMIT"
    echo "Root manager: $MANAGER"
    echo "Root manager repository: $MANAGER_REPOSITORY"
    echo "Root manager selected ref: $(cat "$(dirname "$REPORT")/root-manager-ref.txt")"
    echo "Root manager resolved ref: $MANAGER_REF"
    echo "Root manager source commit: $MANAGER_COMMIT"
    echo "Root manager branch: $MANAGER_BRANCH"
    echo "Numeric manager/kernel version: $MANAGER_VERSION"
    echo "Manager source/app version name: $(cat "$(dirname "$REPORT")/root-manager-version-name.txt")"
    echo "Compiled full manager version: $MANAGER_FULL_VERSION"
    echo "Built-in root configuration: CONFIG_KSU=y"
    echo "Expected initialization registration: $INIT_REGISTRATION"
    echo "Required System.map symbols:"
    printf '%s\n' "$ROOT_SYMBOLS"
    echo "Required linked vmlinux symbols:"
    printf '%s\n' "$VMLINUX_ROOT_SYMBOLS"
    echo "Manager signature metadata:"
    printf '%s\n' "$MANAGER_SIGNATURES"
    if [[ -n "$FINASU_APK_REPORT" ]]; then
        echo "$FINASU_APK_REPORT"
    fi
    echo "Final Image SHA-256: $IMAGE_SHA256"
    echo "Final configuration SHA-256: $CONFIG_SHA256"
    echo "AnyKernel ZIP integrity: PASS (unzip -t)"
    echo "Packaged Image matches compiled Image: PASS"
    echo "AnyKernel installation device: a14xm"
    echo "AnyKernel ZIP SHA-256: $ZIP_SHA256"
    echo "Final artifact filename: $(basename "$ZIP_FILE")"
    echo "Configuration identity SHA-256: $(printf '%s\n' \
        "$KERNEL_SOURCE" "$KERNEL_COMMIT" "$MANAGER" "$MANAGER_COMMIT" \
        "$MANAGER_VERSION" "$MANAGER_FULL_VERSION" "$CONFIG_SHA256" |
        sha256sum | cut -d' ' -f1)"
} > "$REPORT"

cat "$REPORT"
