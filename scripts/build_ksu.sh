#!/usr/bin/env bash
# Galaxy A14 5G GKI 2.0 kernel builder
# Root flavors: KernelSU-Next, FinaSU, SukiSU-Nova, KazeSU, BakaSU, none.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_STARTED=$SECONDS
CURRENT_STAGE="initialization"
HOOKS_ACTIVE=0
KERNEL_SOURCE="${KERNEL_SOURCE:-6.6.89}"
SAMSUNG_SOURCE_DIR="${SAMSUNG_SOURCE_DIR:-$ROOT/out/samsung_a146u_kernel_source}"

case "$KERNEL_SOURCE" in
    6.6.89)
        KERNEL_DIR="${KERNEL_DIR:-$ROOT/kernel-6.6}"
        DM_DIR="${DM_DIR:-$ROOT/kernel/kernel_device_modules-6.6}"
        ;;
    6.6.127)
        KERNEL_DIR="${KERNEL_DIR:-$SAMSUNG_SOURCE_DIR/kernel-6.6}"
        DM_DIR="${DM_DIR:-$SAMSUNG_SOURCE_DIR/kernel/kernel_device_modules-6.6}"
        ;;
    *)
        echo "KERNEL_SOURCE must be 6.6.89 or 6.6.127" >&2
        exit 1
        ;;
esac
export KERNEL_DIR DM_DIR

KSU="${KSU:-next}"

case "$KSU" in
    sukisu)
        KSU_MODE="builtin"
        KSU_REF="${KSU_REF:-}"
        KSU_BRANCH="builtin"
        KSU_REPO="${KSU_REPO:-https://git.nya.shirkneko.top:20003/shirkneko/SukiSU.git}"
        KSU_DIRNAME="SukiSU-Nova"
        KSU_LABEL="SUKISU"
        ;;
    next)
        KSU_MODE="builtin"
        KSU_REF="${KSU_REF:-}"
        KSU_BRANCH="dev-susfs"
        KSU_REPO="${KSU_REPO:-https://github.com/pershoot/KernelSU-Next.git}"
        KSU_DIRNAME="KernelSU-Next"
        KSU_LABEL="NEXT"
        ;;
    finasu)
        KSU_MODE="builtin"
        FINASU_REF="${FINASU_REF:-}"
        FINASU_REPO="${FINASU_REPO:-https://github.com/LyraVoid/FinaSU.git}"
        KSU_DIRNAME="FinaSU"
        KSU_LABEL="FINASU"
        ;;
    kazesu)
        KSU_MODE="builtin"
        KAZESU_REF="${KAZESU_REF:-}"
        KAZESU_BRANCH="${KAZESU_BRANCH:-main}"
        KAZESU_REPO="${KAZESU_REPO:-https://github.com/KazeSU/KazeSU.git}"
        KSU_DIRNAME="KernelSU"
        KSU_LABEL="KAZESU"
        ;;
    bakasu)
        KSU_MODE="builtin"
        BAKASU_REF="${BAKASU_REF:-}"
        BAKASU_BRANCH="${BAKASU_BRANCH:-main}"
        BAKASU_REPO="${BAKASU_REPO:-https://github.com/Baka-SU/BakaSU.git}"
        KSU_DIRNAME="BakaSU"
        KSU_LABEL="BAKASU"
        ;;
     
     none)
        KSU_MODE="none"
        KSU_LABEL="NONE"
        ;;
    *)
        echo "KSU must be next, finasu, sukisu, kazesu or none" >&2
        exit 1
        ;;
esac

CLANG_DIR="${CLANG_DIR:-}"
JOBS="${JOBS:-$(nproc)}"
OUT_DIR="${OUT_DIR:-$ROOT/out}"
LOCALVERSION_SUFFIX="${LOCALVERSION_SUFFIX:-}"
EXTRA_CONFIG="${EXTRA_CONFIG:-}"
OPTIONAL_CONFIG="${OPTIONAL_CONFIG:-}"
KERNEL_VERSION="${KERNEL_VERSION:-$KERNEL_SOURCE}"

BUILD_OBJ="$OUT_DIR/obj"
DIST="$OUT_DIR/dist"
rm -rf "$DIST"
mkdir -p "$DIST"

source "$ROOT/scripts/kernel_identity.sh"
source "$ROOT/scripts/finasu_manager_identity.sh"

if [[ "$KERNEL_VERSION" != "$KERNEL_SOURCE" ]]; then
    echo "KERNEL_VERSION=$KERNEL_VERSION does not match KERNEL_SOURCE=$KERNEL_SOURCE" >&2
    exit 1
fi

log() {
    printf '\n\033[1;32m==> %s\033[0m\n' "$*"
}

report_stage() {
    bash "$ROOT/scripts/record_build_stage.sh" "$1" "$2"
}

report_exit() {
    local status=$?
    trap - EXIT
    if [[ "$HOOKS_ACTIVE" == "1" ]]; then
        restore_hooks
    fi
    if [[ "$status" -ne 0 ]]; then
        printf 'BUILD_FAILURE stage="%s" elapsed_seconds=%s exit_code=%s\n' \
            "$CURRENT_STAGE" "$((SECONDS - BUILD_STARTED))" "$status" >&2
    else
        report_stage "Total build" "$((SECONDS - BUILD_STARTED))"
    fi
    exit "$status"
}
trap report_exit EXIT

die() {
    printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2
    exit 1
}

if [[ "$KERNEL_SOURCE" == "6.6.127" && "$KSU" != "none" ]]; then
    case "$KSU" in
        sukisu)
            EXPECTED_KSU_REPO="https://git.nya.shirkneko.top:20003/shirkneko/SukiSU.git"
            CONFIGURED_KSU_REPO="$KSU_REPO"
            EXPECTED_ROOT_LABEL="SUKISU"
            ;;
        finasu)
            EXPECTED_KSU_REPO="https://github.com/LyraVoid/FinaSU.git"
            CONFIGURED_KSU_REPO="$FINASU_REPO"
            EXPECTED_ROOT_LABEL="FINASU"
            ;;
        next)
            EXPECTED_KSU_REPO="https://github.com/pershoot/KernelSU-Next.git"
            CONFIGURED_KSU_REPO="$KSU_REPO"
            EXPECTED_ROOT_LABEL="KSUN"
            ;;
        kazesu)
            EXPECTED_KSU_REPO="https://github.com/KazeSU/KazeSU.git"
            CONFIGURED_KSU_REPO="$KAZESU_REPO"
            EXPECTED_ROOT_LABEL="KAZESU"
            ;;
        bakasu)
            EXPECTED_KSU_REPO="https://github.com/Baka-SU/BakaSU.git"
            CONFIGURED_KSU_REPO="$BAKASU_REPO"
            EXPECTED_ROOT_LABEL="BAKASU"
            ;;
    esac
    [[ "$CONFIGURED_KSU_REPO" == "$EXPECTED_KSU_REPO" ]] ||
        die "Unexpected 6.6.127 $KSU repository URL: $CONFIGURED_KSU_REPO"
fi

if [ -z "$OPTIONAL_CONFIG" ]; then
    OPTIONAL_CONFIG="$OUT_DIR/optional-features.config"
    bash "$ROOT/scripts/generate_optional_features_config.sh" "$OPTIONAL_CONFIG"
fi

# ---------------------------------------------------------
# Validate source directories
# ---------------------------------------------------------

[ -d "$KERNEL_DIR" ] || die "Kernel source not found: $KERNEL_DIR"
[ -d "$DM_DIR" ] || die "Device modules source not found: $DM_DIR"

# Record the checked-out source identity BEFORE any intentional source edit.
KERNEL_COMMIT="$(git -C "$KERNEL_DIR" rev-parse --short=12 HEAD)"
KERNEL_DIRTY=""
if [ -n "$(git -C "$KERNEL_DIR" status --porcelain --untracked-files=no)" ]; then
    KERNEL_DIRTY="-dirty"
fi

# ---------------------------------------------------------
# Kernel source version
# ---------------------------------------------------------

KERNEL_MAKEFILE="$KERNEL_DIR/Makefile"
KERNEL_SOURCE_VERSION="$(
    kernel_source_validate_makefile "$KERNEL_SOURCE" "$KERNEL_MAKEFILE"
)" || die "Kernel source version validation failed"

log "Kernel source version: $KERNEL_SOURCE_VERSION"

# ---------------------------------------------------------
# Kernel branding
# ---------------------------------------------------------

LOCALVERSION_SUFFIX="${LOCALVERSION_SUFFIX#-}"
KERNEL_LOCALVERSION="$(kernel_source_localversion "$KERNEL_SOURCE")" ||
    die "Could not select the kernel release suffix"
EXPECTED_KERNEL_RELEASE="${KERNEL_SOURCE_VERSION}${KERNEL_LOCALVERSION}"

log "Kernel source commit: $KERNEL_COMMIT"
log "Kernel source status: ${KERNEL_DIRTY:-clean}"
log "Kernel release suffix: $KERNEL_LOCALVERSION"

# ---------------------------------------------------------
# Toolchain
# ---------------------------------------------------------

STAGE_STARTED=$SECONDS
CURRENT_STAGE="toolchain preparation"
if [[ "$KERNEL_SOURCE" == "6.6.89" ]]; then
    if [ -n "$CLANG_DIR" ]; then
        [ -x "$CLANG_DIR/bin/clang" ] || die "No clang found in $CLANG_DIR/bin"
        export PATH="$CLANG_DIR/bin:$PATH"
    fi

    command -v clang >/dev/null || die "clang not found"
    command -v ld.lld >/dev/null || die "ld.lld not found"

    log "Toolchain: $(clang --version | head -1)"
    if [[ -n "${CCACHE_DIR:-}" ]]; then
        command -v ccache >/dev/null || die "CCACHE_DIR is set but ccache is unavailable"
    fi
else
    log "Toolchain: Samsung KLEAF-managed"
fi
report_stage "Toolchain verification" "$((SECONDS - STAGE_STARTED))"
log "Root flavor: KSU=$KSU MODE=$KSU_MODE"

# ---------------------------------------------------------
# Generic manager source resolver
# ---------------------------------------------------------

resolve_source() {
    local source="$1"
    local repo="$2"
    local override="$3"
    local branch="${4:-}"
    local source_type="$5"

    if [ ! -d "$source/.git" ]; then
        [ ! -e "$source" ] || rm -rf "$source"

        log "Cloning source: $repo"
        git clone --quiet "$repo" "$source"
    fi

    git -C "$source" remote set-url origin "$repo"

    log "Fetching latest source information"

    git -C "$source" fetch --quiet --force --tags origin

    if [ -n "$branch" ]; then
        git -C "$source" fetch --quiet --force origin \
            "+refs/heads/$branch:refs/remotes/origin/$branch"
    fi

    if [ -n "$override" ]; then
        log "Using manually selected ref: $override"
        git -C "$source" checkout --quiet "$override"

    elif [ "$source_type" = "branch" ]; then
        [ -n "$branch" ] || die "Branch name is missing"

        git -C "$source" checkout --quiet -B "$branch" \
            "refs/remotes/origin/$branch"

        log "Tracking latest branch: $branch"

    elif [ "$source_type" = "release" ]; then
        local latest_tag

        latest_tag="$(
            git -C "$source" tag --list |
            grep -E '^v?[0-9]+(\.[0-9]+)*$' |
            sort -V |
            tail -n1 || true
        )"

        [ -n "$latest_tag" ] || die "No stable release tag found for $repo"

        git -C "$source" checkout --quiet "$latest_tag"
        log "Selected latest stable release: $latest_tag"
    else
        die "Unknown source type: $source_type"
    fi

    log "Selected version: $(git -C "$source" describe --tags --always)"
    log "Selected commit: $(git -C "$source" rev-parse HEAD)"
}


# ---------------------------------------------------------
# SukiSU-Nova kernel/manager version synchronization
# ---------------------------------------------------------

validate_sukisu_version() {
    local kbuild="$KSU_SRC/kernel/Kbuild"
    local version_mk="$KSU_SRC/kernel/kbuild-config/version.mk"

    log "Validating SukiSU-Nova upstream version configuration"

    [ -f "$kbuild" ] || die "SukiSU kernel/Kbuild missing: $kbuild"
    [ -f "$version_mk" ] || die "SukiSU version configuration missing: $version_mk"

    grep -Eq '^[[:space:]]*VERSION_BASE[[:space:]]*:?=[[:space:]]*[0-9]+$' "$version_mk" ||
        die "SukiSU VERSION_BASE missing"

    grep -Eq '^[[:space:]]*VERSION_OFFSET[[:space:]]*:?=[[:space:]]*[0-9]+$' "$version_mk" ||
        die "SukiSU VERSION_OFFSET missing"

    grep -Eq '^[[:space:]]*REPO_BRANCH[[:space:]]*:?=[[:space:]]*[A-Za-z0-9._/-]+$' "$version_mk" ||
        die "SukiSU REPO_BRANCH missing"

    grep -Eq 'KSU_VERSION[[:space:]]*:=.*VERSION_BASE.*LOCAL_COUNT.*VERSION_OFFSET' "$version_mk" ||
        die "Unrecognized SukiSU version formula"

    grep -Eq 'expr[[:space:]]+\$\(VERSION_BASE\)[[:space:]]+\+[[:space:]]+\$\(LOCAL_COUNT\)[[:space:]]+\+[[:space:]]+\$\(VERSION_OFFSET\)' "$version_mk" ||
        die "Unexpected SukiSU version calculation"

    log "SukiSU upstream version formula verified"
}
# ---------------------------------------------------------
# Built-in integration hooks
# ---------------------------------------------------------

restore_hooks() {
    sed -i '/^obj-$(CONFIG_KSU) += kernelsu\/$/d' \
        "$KERNEL_DIR/drivers/Makefile"

    sed -i '/^source "drivers\/kernelsu\/Kconfig"$/d' \
        "$KERNEL_DIR/drivers/Kconfig"
    HOOKS_ACTIVE=0
}

remove_builtin() {
    local integration="$KERNEL_DIR/drivers/kernelsu"
    if [ -L "$integration" ]; then
        rm -f "$integration"
    elif [ -f "$integration/.majesty-kernelsu-copy" ]; then
        rm -rf "$integration"
    elif [ -e "$integration" ]; then
        die "Refusing to replace existing $integration"
    fi
    restore_hooks
}

setup_builtin() {
    [ -d "$KSU_SRC/kernel" ] || \
        die "Root kernel directory not found: $KSU_SRC/kernel"

    remove_builtin

    if [[ "$KERNEL_SOURCE" == "6.6.127" ]]; then
        # kernel-6.6 is a local repository in KLEAF's manifest, so keep this
        # relative link inside that repository for sandboxed source discovery.
        bash "$ROOT/scripts/ensure_manager_kernel_link.sh" \
            "$KERNEL_DIR/drivers/kernelsu" "$KSU_SRC/kernel"
    else
        KSU_KERNEL_RELATIVE="$(realpath --relative-to="$KERNEL_DIR/drivers" "$KSU_SRC/kernel")"
        ln -sfn "$KSU_KERNEL_RELATIVE" "$KERNEL_DIR/drivers/kernelsu"
    fi

    HOOKS_ACTIVE=1

    grep -q 'kernelsu/' "$KERNEL_DIR/drivers/Makefile" || \
        printf 'obj-$(CONFIG_KSU) += kernelsu/\n' \
        >> "$KERNEL_DIR/drivers/Makefile"

    grep -q 'drivers/kernelsu/Kconfig' "$KERNEL_DIR/drivers/Kconfig" || \
        sed -i '/^endmenu/i source "drivers/kernelsu/Kconfig"' \
        "$KERNEL_DIR/drivers/Kconfig"
}

add_kleaf_manager_include_paths() {
    [[ "$KERNEL_SOURCE" == "6.6.127" && "$KSU" != "bakasu" && "$KSU" != "none" ]] || return 0

    local kbuild="$KERNEL_DIR/drivers/kernelsu/Kbuild"
    [[ -f "$kbuild" ]] || die "Root manager Kbuild is missing: $kbuild"

    local include_root
    for include_root in \
        "$KSU_DIRNAME" \
        "$KSU_DIRNAME/kernel" \
        "$KSU_DIRNAME/kernel/include" \
        "$KSU_DIRNAME/include"; do
        local include_line="subdir-ccflags-y += -I\$(srctree)/$include_root"
        if ! grep -Fq "$include_line" "$kbuild"; then
            printf '\n%s\n' "$include_line" >> "$kbuild"
        fi
    done

    if grep -q '^KSU_RUNNER_CFLAGS[[:space:]]*:=' "$kbuild"; then
        # Embedded preinit runners use a separate compiler command.
        local runner_include_line="KSU_RUNNER_CFLAGS += -I\$(srctree)/$KSU_DIRNAME"
        if ! grep -Fq "$runner_include_line" "$kbuild"; then
            printf '\n%s\n' "$runner_include_line" >> "$kbuild"
        fi
    fi
}

# ---------------------------------------------------------
# Root source selection
# ---------------------------------------------------------

STAGE_STARTED=$SECONDS
CURRENT_STAGE="root-manager source preparation"
KSU_SRC=""
KSU_VERSION="none"
KSU_COMMIT="none"
KSU_GIT_VERSION=""
KSU_GIT_TAG=""
KSU_VERSION_FULL=""
SUKISU_VERSION_CODE=""
KAZESU_VERSION_CODE=""

case "$KSU" in
    sukisu)
        KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"

        resolve_source \
            "$KSU_SRC" \
            "$KSU_REPO" \
            "$KSU_REF" \
            "$KSU_BRANCH" \
            branch

        validate_sukisu_version
        setup_builtin

        # Remove markers left by any previous local build so this run queries
        # the current upstream manager version.
        rm -f "$DIST/sukisu-version-code.txt" "$DIST/sukisu-source-commit.txt"

        # Resolve the numeric version code using the same upstream formula
        # as SukiSU-Nova/kernel/Makefile, before compiling the kernel.
        MANAGER_INFO="$(
            bash "$ROOT/scripts/resolve_manager_version.sh" "$ROOT" sukisu
        )"

        RESOLVED_LABEL=""
        RESOLVED_VERSION=""
        while IFS='=' read -r key value; do
            case "$key" in
                ROOT_LABEL) RESOLVED_LABEL="$value" ;;
                ROOT_VERSION) RESOLVED_VERSION="$value" ;;
            esac
        done <<< "$MANAGER_INFO"

        [[ "$RESOLVED_LABEL" == "SUKISU" ]] || \
            die "SukiSU version resolver returned an unexpected manager label"

        [[ "$RESOLVED_VERSION" =~ ^[0-9]+$ ]] || \
            die "SukiSU version resolver returned an invalid numeric version: $RESOLVED_VERSION"

        SUKISU_VERSION_CODE="$RESOLVED_VERSION"

        # Save the exact version and source commit used by this build. The
        # later workflow metadata step will read these markers, rather than
        # querying GitHub again and potentially reporting a different code.
        mkdir -p "$DIST"
        printf '%s\n' "$SUKISU_VERSION_CODE" > "$DIST/sukisu-version-code.txt"
        printf '%s\n' "$(git -C "$KSU_SRC" rev-parse HEAD)" > "$DIST/sukisu-source-commit.txt"

        log "SukiSU manager version code: $SUKISU_VERSION_CODE"
        log "This exact value will be passed to the kernel Makefile."
        ;;

    next)
        KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"

        resolve_source \
            "$KSU_SRC" \
            "$KSU_REPO" \
            "$KSU_REF" \
            "$KSU_BRANCH" \
            branch

        setup_builtin
        ;;

    finasu)
        if [[ "$KERNEL_SOURCE" == "6.6.127" ]]; then
            KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"
        else
            KSU_SRC="$ROOT/$KSU_DIRNAME"
        fi

        resolve_source \
            "$KSU_SRC" \
            "$FINASU_REPO" \
            "$FINASU_REF" \
            "" \
            release

        if [ -z "$FINASU_REF" ]; then
            FINASU_TAG="$(git -C "$KSU_SRC" describe --tags --exact-match HEAD 2>/dev/null || true)"
            [ -n "$FINASU_TAG" ] || die "Automatic FinaSU selection did not resolve to an exact release tag"
            log "Automatic FinaSU release selected: $FINASU_TAG"
        fi

        [ -f "$KSU_SRC/kernel/setup.sh" ] || \
            die "FinaSU kernel/setup.sh not found"

        log "Running official FinaSU kernel setup"

        (
            cd "$KERNEL_DIR"
            FINASU_DIR="$KSU_SRC" \
                "$KSU_SRC/kernel/setup.sh" --dir "$KSU_SRC"
        )

        if [[ "$KERNEL_SOURCE" == "6.6.127" ]]; then
            bash "$ROOT/scripts/ensure_manager_kernel_link.sh" \
                "$KERNEL_DIR/drivers/kernelsu" "$KSU_SRC/kernel"
        fi

        HOOKS_ACTIVE=1
        ;;

    kazesu)
        KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"

        resolve_source \
            "$KSU_SRC" \
            "$KAZESU_REPO" \
            "$KAZESU_REF" \
            "$KAZESU_BRANCH" \
            branch

        setup_builtin

        VERSION_INFO="$(
            bash "$ROOT/scripts/resolve_manager_version.sh" \
                "$ROOT" kazesu
        )"

        RESOLVED_LABEL=""
        RESOLVED_VERSION=""
        RESOLVED_COMMIT=""

        while IFS='=' read -r key value; do
            case "$key" in
                ROOT_LABEL) RESOLVED_LABEL="$value" ;;
                ROOT_VERSION) RESOLVED_VERSION="$value" ;;
                ROOT_COMMIT) RESOLVED_COMMIT="$value" ;;
            esac
        done <<< "$VERSION_INFO"

        [[ "$RESOLVED_LABEL" == "KAZESU" ]] || \
            die "Unexpected KazeSU root label"

        [[ "$RESOLVED_VERSION" =~ ^[0-9]+$ ]] || \
            die "Invalid KazeSU version code"

        [[ "$RESOLVED_COMMIT" == "$(git -C "$KSU_SRC" rev-parse HEAD)" ]] || \
            die "KazeSU source commit mismatch"

        KAZESU_VERSION_CODE="$RESOLVED_VERSION"

        log "KazeSU version code: $KAZESU_VERSION_CODE"
        log "KazeSU source commit: $RESOLVED_COMMIT"
        ;;
    
    bakasu)
        KSU_SRC="$KERNEL_DIR/$KSU_DIRNAME"

        if [[ "$KERNEL_SOURCE" == "6.6.127" ]]; then
            if [[ -e "$KSU_SRC" ]]; then
                [[ -f "$KSU_SRC/.git" ]] || \
                    die "BakaSU source exists but is not a Git submodule: $KSU_SRC"
                KERNEL_REPOSITORY_ROOT="$(git -C "$KERNEL_DIR" rev-parse --show-toplevel)"
                [[ "$(git -C "$KSU_SRC" rev-parse --show-superproject-working-tree)" == "$KERNEL_REPOSITORY_ROOT" ]] || \
                    die "BakaSU source is not registered as a submodule of $KERNEL_DIR"
            else
                git -C "$KERNEL_DIR" submodule add \
                    --branch "$BAKASU_BRANCH" "$BAKASU_REPO" "$KSU_DIRNAME"
            fi

            git -C "$KSU_SRC" remote set-url origin "$BAKASU_REPO"
            git -C "$KSU_SRC" fetch --quiet --force --tags origin
            git -C "$KSU_SRC" fetch --quiet --force origin \
                "+refs/heads/$BAKASU_BRANCH:refs/remotes/origin/$BAKASU_BRANCH"

            if [[ -n "$BAKASU_REF" ]]; then
                git -C "$KSU_SRC" checkout --quiet "$BAKASU_REF"
            else
                git -C "$KSU_SRC" checkout --quiet -B "$BAKASU_BRANCH" \
                    "refs/remotes/origin/$BAKASU_BRANCH"
            fi

            log "BakaSU submodule version: $(git -C "$KSU_SRC" describe --tags --always)"
            log "BakaSU submodule commit: $(git -C "$KSU_SRC" rev-parse HEAD)"
        else
            resolve_source \
                "$KSU_SRC" \
                "$BAKASU_REPO" \
                "$BAKASU_REF" \
                "$BAKASU_BRANCH" \
                branch
        fi

        setup_builtin
        ;;

    none)
        remove_builtin
        ;;
    
    esac

if [[ "$KERNEL_SOURCE" == "6.6.127" && "$KSU" != "none" ]]; then
    APP_PROFILE_HEADER=""
    for candidate in \
        "$KSU_SRC/uapi/app_profile.h" \
        "$KSU_SRC/include/uapi/app_profile.h" \
        "$KSU_SRC/kernel/uapi/app_profile.h" \
        "$KSU_SRC/kernel/include/uapi/app_profile.h"; do
        if [[ -f "$candidate" ]]; then
            APP_PROFILE_HEADER="$candidate"
            break
        fi
    done
    [[ -n "$APP_PROFILE_HEADER" ]] || \
        die "Selected manager's app_profile UAPI header is missing from its source tree"
    log "Manager app_profile UAPI source: $APP_PROFILE_HEADER"
fi

add_kleaf_manager_include_paths

if [[ "$KERNEL_SOURCE" == "6.6.127" && "$KSU" == "bakasu" ]]; then
    [[ -L "$KERNEL_DIR/drivers/kernelsu" ]] || \
        die "BakaSU KLEAF integration must remain a symlink to its submodule"
    [[ -f "$KSU_SRC/kernel/Kbuild" ]] || \
        die "BakaSU submodule kernel Kbuild is missing"
fi

if [[ "$KERNEL_SOURCE" == "6.6.127" && "$KSU" != "none" ]]; then
    ACTUAL_KSU_REPO="$(git -C "$KSU_SRC" remote get-url origin)"
    [[ "$ACTUAL_KSU_REPO" == "$EXPECTED_KSU_REPO" ]] ||
        die "6.6.127 $KSU checkout origin mismatch: $ACTUAL_KSU_REPO"
    [[ "$(git -C "$KSU_SRC" rev-parse --is-inside-work-tree)" == "true" ]] ||
        die "6.6.127 $KSU source lost Git metadata"
    [[ -L "$KERNEL_DIR/drivers/kernelsu" ]] ||
        die "6.6.127 $KSU integration must retain its source symlink and Git metadata"
    [[ "$(realpath "$KERNEL_DIR/drivers/kernelsu")" == \
       "$(realpath "$KSU_SRC/kernel")" ]] ||
        die "6.6.127 $KSU integration symlink does not target the resolved source"

    MANAGER_INFO="$(
        bash "$ROOT/scripts/resolve_manager_version.sh" "$ROOT" "$KSU"
    )"
    RESOLVED_LABEL=""
    RESOLVED_VERSION=""
    RESOLVED_COMMIT=""
    RESOLVED_GIT_VERSION=""
    RESOLVED_GIT_TAG=""
    RESOLVED_VERSION_FULL=""
    while IFS='=' read -r key value; do
        case "$key" in
            ROOT_LABEL) RESOLVED_LABEL="$value" ;;
            ROOT_VERSION) RESOLVED_VERSION="$value" ;;
            ROOT_COMMIT) RESOLVED_COMMIT="$value" ;;
            ROOT_GIT_VERSION) RESOLVED_GIT_VERSION="$value" ;;
            ROOT_GIT_TAG) RESOLVED_GIT_TAG="$value" ;;
            ROOT_VERSION_FULL) RESOLVED_VERSION_FULL="$value" ;;
        esac
    done <<< "$MANAGER_INFO"
    [[ "$RESOLVED_LABEL" == "$EXPECTED_ROOT_LABEL" ]] ||
        die "Unexpected $KSU manager label: $RESOLVED_LABEL"
    [[ "$RESOLVED_VERSION" =~ ^[0-9]+$ ]] ||
        die "Invalid resolved $KSU version: $RESOLVED_VERSION"
    [[ "$RESOLVED_COMMIT" == "$(git -C "$KSU_SRC" rev-parse HEAD)" ]] ||
        die "$KSU resolved commit does not match the source checkout"
    if [[ "$KSU" == "finasu" ]]; then
        [[ "$RESOLVED_GIT_VERSION" =~ ^[0-9]+$ ]] ||
            die "Invalid resolved FinaSU Git version: $RESOLVED_GIT_VERSION"
        [[ "$RESOLVED_GIT_TAG" =~ ^[A-Za-z0-9._+-]+$ ]] ||
            die "Invalid resolved FinaSU Git tag: $RESOLVED_GIT_TAG"
        [[ "$RESOLVED_VERSION" -eq "$((30000 + RESOLVED_GIT_VERSION))" ]] ||
            die "Resolved FinaSU version does not match its selected Git history"
        [[ "$RESOLVED_VERSION_FULL" == *"${RESOLVED_COMMIT:0:8}"* &&
           "$RESOLVED_VERSION_FULL" != *unknown* ]] ||
            die "Invalid resolved FinaSU full version: $RESOLVED_VERSION_FULL"
        KSU_GIT_VERSION="$RESOLVED_GIT_VERSION"
        KSU_GIT_TAG="$RESOLVED_GIT_TAG"
        KSU_VERSION_FULL="$RESOLVED_VERSION_FULL"
    elif [[ "$KSU" == "next" ]]; then
        [[ "$RESOLVED_GIT_VERSION" =~ ^[0-9]+$ ]] ||
            die "Invalid resolved KernelSU-Next Git version: $RESOLVED_GIT_VERSION"
        [[ "$RESOLVED_GIT_TAG" =~ ^v?[A-Za-z0-9._+-]+$ ]] ||
            die "Invalid resolved KernelSU-Next Git tag: $RESOLVED_GIT_TAG"
        [[ "$RESOLVED_VERSION" -eq "$((30000 + RESOLVED_GIT_VERSION))" ]] ||
            die "Resolved KernelSU-Next version does not match its selected Git history"
        KSU_GIT_VERSION="$RESOLVED_GIT_VERSION"
        KSU_GIT_TAG="$RESOLVED_GIT_TAG"
        KSU_VERSION_FULL="$RESOLVED_GIT_TAG"
    fi

    KSU_VERSION="$RESOLVED_VERSION"
    KSU_COMMIT="$RESOLVED_COMMIT"
    mkdir -p "$DIST"
    printf '%s\n' "$KSU" > "$DIST/root-manager.txt"
    printf '%s\n' "$EXPECTED_KSU_REPO" > "$DIST/root-manager-repository.txt"
    printf '%s\n' "$KSU_COMMIT" > "$DIST/root-manager-commit.txt"
    printf '%s\n' "$KSU_VERSION" > "$DIST/root-manager-version.txt"
    printf '%s\n' "$KSU_VERSION_FULL" > "$DIST/root-manager-full-version.txt"
    SOURCE_BRANCH="$(git -C "$KSU_SRC" branch --show-current)"
    printf '%s\n' "${SOURCE_BRANCH:-DETACHED}" > "$DIST/root-manager-branch.txt"
    SOURCE_TAG="$(git -C "$KSU_SRC" describe --tags --exact-match HEAD 2>/dev/null || true)"
    printf '%s\n' "${SOURCE_TAG:-none}" > "$DIST/root-manager-tag.txt"
    printf '%s\n' "$(git -C "$KSU_SRC" describe --tags --always)" \
        > "$DIST/root-manager-ref.txt"
    log "$KSU source repository: $EXPECTED_KSU_REPO"
    log "$KSU source commit: $KSU_COMMIT"
    log "$KSU expected manager/kernel version: $KSU_VERSION"
fi
report_stage "Source preparation" "$((SECONDS - STAGE_STARTED))"

# ---------------------------------------------------------
# SUSFS preparation
# ---------------------------------------------------------

STAGE_STARTED=$SECONDS
CURRENT_STAGE="SUSFS and kernel dependency preparation"
SUSFS_ENABLED=0

if [ "${SKIP_SUSFS:-0}" != 1 ]; then
    case "$KSU" in
        finasu|sukisu|next)
            SUSFS_ENABLED=1
            ;;
        kazesu)
            log "SUSFS skipped for KazeSU"
            ;;
        bakasu)
            SUSFS_ENABLED=1
            ;;
    esac
fi

if [ "$KSU" = "bakasu" ] && [ "$SUSFS_ENABLED" != 1 ]; then
    die "BakaSU's checked-in integration requires SUSFS"
fi

if [ "$SUSFS_ENABLED" = 1 ]; then
    log "Preparing SUSFS for $KSU"

    bash "$ROOT/scripts/susfs/prepare_susfs.sh" \
        "$KERNEL_DIR" "$KSU_SRC" "$KSU"
fi

# ---------------------------------------------------------
# Droidspaces integration
# ---------------------------------------------------------

if [ "${DROIDSPACES_ENABLED:-false}" = "true" ]; then
    log "Applying Droidspaces compatibility patch"

    DROIDSPACES_PATCH="$ROOT/scripts/patches/droidspaces-fix-sysvipc-kabi.patch"

    git -C "$KERNEL_DIR" apply --unidiff-zero --check --directory=kernel-6.6 "$DROIDSPACES_PATCH" ||
        die "Droidspaces SYSVIPC ABI patch does not apply cleanly to $KERNEL_SOURCE"

    git -C "$KERNEL_DIR" apply --unidiff-zero --directory=kernel-6.6 "$DROIDSPACES_PATCH" ||
        die "Could not apply Droidspaces SYSVIPC ABI patch"

    grep -q 'ANDROID_KABI_USE(6, struct sysv_sem sysvsem)' \
        "$KERNEL_DIR/include/linux/sched.h" ||
        die "Droidspaces SYSVIPC ABI patch verification failed"

    log "Droidspaces SYSVIPC ABI patch applied"
fi

# ---------------------------------------------------------
# NoMount integration
# ---------------------------------------------------------

if [ "${NOMOUNT_ENABLED:-false}" = "true" ]; then
    log "Applying NoMount kernel integration"

    NOMOUNT_REF="${NOMOUNT_REF:-v2.3.1}"
    NOMOUNT_SETUP="$OUT_DIR/nomount-setup.sh"
    mkdir -p "$OUT_DIR"
    curl -fL --retry 3 \
        "https://raw.githubusercontent.com/maxsteeel/nomount/v2.3.1/kernel/setup.sh" \
        -o "$NOMOUNT_SETUP"

    chmod +x "$NOMOUNT_SETUP"
    (
        cd "$KERNEL_DIR"
        bash "$NOMOUNT_SETUP" "$NOMOUNT_REF"
    )

    [ -f "$KERNEL_DIR/fs/nomount/Kconfig" ] ||
        die "NoMount setup did not create fs/nomount/Kconfig"
    [ -f "$KERNEL_DIR/fs/nomount/Makefile" ] ||
        die "NoMount setup did not create fs/nomount/Makefile"
    [ -L "$KERNEL_DIR/fs/nomount" ] ||
        die "NoMount setup did not create the fs/nomount symlink"
    grep -q 'config NOMOUNT' "$KERNEL_DIR/fs/nomount/Kconfig" ||
        die "NoMount CONFIG_NOMOUNT definition was not found"

    if [[ "$KERNEL_SOURCE" == "6.6.127" && -L "$KERNEL_DIR/fs/nomount" ]]; then
        NOMOUNT_SOURCE="$(realpath "$KERNEL_DIR/fs/nomount")"
        rm "$KERNEL_DIR/fs/nomount"
        cp -a "$NOMOUNT_SOURCE" "$KERNEL_DIR/fs/nomount"
    fi

    log "NoMount integration source verified"
fi
report_stage "Dependency preparation" "$((SECONDS - STAGE_STARTED))"

# ---------------------------------------------------------
# Build arguments
# ---------------------------------------------------------

MAKE_ARGS=(
    -C "$KERNEL_DIR"
    O="$BUILD_OBJ"
    ARCH=arm64
    LLVM=1
    LLVM_IAS=1
    CROSS_COMPILE=aarch64-linux-gnu-
    KCFLAGS="-D__ANDROID_COMMON_KERNEL__"
    DEVICE_MODULES_REL_DIR="$DM_DIR"
    KCONFIG_EXT_PREFIX="$(realpath --relative-to="$KERNEL_DIR" "$DM_DIR")/"
    LOCALVERSION="$KERNEL_LOCALVERSION"
    -j"$JOBS"
)
if [[ "$KERNEL_SOURCE" == "6.6.89" && -n "${CCACHE_DIR:-}" ]]; then
    MAKE_ARGS+=(CC="ccache clang")
fi

# KSU_VERSION is a make command-line variable, so it takes precedence over
# the automatic calculation in SukiSU-Nova/kernel/Makefile and is propagated
# to recursive kernel make calls through MAKEFLAGS.
if [ "$KSU" = "sukisu" ]; then
    [ -n "$SUKISU_VERSION_CODE" ] || \
        die "SukiSU version code was not resolved"

    MAKE_ARGS+=("KSU_VERSION=$SUKISU_VERSION_CODE")
    log "SukiSU KSU_VERSION: $SUKISU_VERSION_CODE"

elif [ "$KSU" = "kazesu" ]; then
    [ -n "$KAZESU_VERSION_CODE" ] || \
        die "KazeSU version code was not resolved"

    MAKE_ARGS+=("KSU_VERSION=$KAZESU_VERSION_CODE")
    log "KazeSU KSU_VERSION: $KAZESU_VERSION_CODE"
fi

if [ "$KSU" = finasu ]; then
    MAKE_ARGS+=(
        KSU_REQUIRE_PREINIT=1
        "KSU_EXPECTED_SIZE2=$FINASU_MANAGER_SIGNATURE_SIZE"
        "KSU_EXPECTED_HASH2=$FINASU_MANAGER_SIGNATURE_HASH"
        KSU_SECOND_SIGNATURE_RELEASE=1
        "KSU_MANAGER_PACKAGE=$FINASU_MANAGER_PACKAGE"
    )
fi

export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-build}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-a14xm}"

mkdir -p "$BUILD_OBJ" "$DIST"

# ---------------------------------------------------------
# Configuration fragments
# ---------------------------------------------------------

STAGE_STARTED=$SECONDS
CURRENT_STAGE="kernel configuration"
FRAGMENTS=(
    "$KERNEL_DIR/arch/arm64/configs/gki_defconfig"
    "$DM_DIR/arch/arm64/configs/mediatek-bazel_defconfig"
    "$DM_DIR/kernel/configs/mt6833_overlay.config"
    "$DM_DIR/kernel/configs/S96901AA1.config"
    "$DM_DIR/kernel/configs/S96901AA1_debug.config"
)

case "$KSU" in
    finasu)
        FRAGMENTS+=("$ROOT/scripts/configs/finasu.config")
        ;;
    sukisu)
        FRAGMENTS+=("$ROOT/scripts/configs/sukisu.config")
        ;;
    kazesu)
        FRAGMENTS+=("$ROOT/scripts/configs/kazesu.configs")
        ;;
    next)
        FRAGMENTS+=("$ROOT/scripts/configs/ksu.config")
        ;;
  bakasu)
        FRAGMENTS+=("$ROOT/scripts/configs/bakasu.config")
        ;;
esac

FRAGMENTS+=("$ROOT/scripts/configs/mountify.config")

if [ "$SUSFS_ENABLED" = 1 ]; then
    FRAGMENTS+=("$ROOT/scripts/configs/susfs.config")
fi

[ -n "$EXTRA_CONFIG" ] && FRAGMENTS+=("$EXTRA_CONFIG")
[ -n "$OPTIONAL_CONFIG" ] && FRAGMENTS+=("$OPTIONAL_CONFIG")
FRAGMENTS+=("$ROOT/scripts/configs/samsung-security.config")

SAMSUNG_ROOT_SECURITY_CONFIG="$BUILD_OBJ/samsung-root-security.config"
bash "$ROOT/scripts/generate_samsung_security_config.sh" \
    "$SAMSUNG_ROOT_SECURITY_CONFIG" "$KSU"
FRAGMENTS+=("$SAMSUNG_ROOT_SECURITY_CONFIG")

for fragment in "${FRAGMENTS[@]}"; do
    [ -f "$fragment" ] || die "Config fragment not found: $fragment"
done

log "Generating kernel configuration"

if [[ "$KERNEL_SOURCE" == "6.6.127" ]]; then
    KLEAF_OVERLAY_NAME="majesty-workflow.config"
    KLEAF_OVERLAY="$DM_DIR/kernel/configs/$KLEAF_OVERLAY_NAME"
    : > "$KLEAF_OVERLAY"

    for fragment in "${FRAGMENTS[@]:5}"; do
        cat "$fragment" >> "$KLEAF_OVERLAY"
        printf '\n' >> "$KLEAF_OVERLAY"
    done
    printf 'CONFIG_LOCALVERSION="%s"\n' "$KERNEL_LOCALVERSION" >> "$KLEAF_OVERLAY"
    printf '# CONFIG_LOCALVERSION_AUTO is not set\n' >> "$KLEAF_OVERLAY"

    KLEAF_OVERLAY_NAME="$KLEAF_OVERLAY_NAME" \
        CONFIG_ONLY=1 \
        bash "$ROOT/scripts/build_samsung_kleaf.sh" \
            "$SAMSUNG_SOURCE_DIR" "$BUILD_OBJ" "$DIST"
    cp "$DIST/kernel.config" "$BUILD_OBJ/.config"
else
    KCONFIG_CONFIG="$BUILD_OBJ/.config" \
        "$KERNEL_DIR/scripts/kconfig/merge_config.sh" \
        -m -O "$BUILD_OBJ" "${FRAGMENTS[@]}" >/dev/null

    "$KERNEL_DIR/scripts/config" \
        --file "$BUILD_OBJ/.config" --set-str LOCALVERSION ""
    "$KERNEL_DIR/scripts/config" \
        --file "$BUILD_OBJ/.config" --disable LOCALVERSION_AUTO
    make "${MAKE_ARGS[@]}" olddefconfig >/dev/null
fi

grep -Fxq '# CONFIG_LOCALVERSION_AUTO is not set' "$BUILD_OBJ/.config" ||
    die "CONFIG_LOCALVERSION_AUTO must be disabled"
if [[ "$KERNEL_SOURCE" == "6.6.89" ]]; then
    grep -Fxq 'CONFIG_LOCALVERSION=""' "$BUILD_OBJ/.config" ||
        die "6.6.89 config contains an unexpected CONFIG_LOCALVERSION"
else
    grep -Fxq "CONFIG_LOCALVERSION=\"$KERNEL_LOCALVERSION\"" "$BUILD_OBJ/.config" ||
        die "6.6.127 config does not contain the expected CONFIG_LOCALVERSION"
fi

# ---------------------------------------------------------
# Configuration verification
# ---------------------------------------------------------

log "Performance config verification"

for cfg in CPU_FREQ_GOV_SCHEDUTIL CPU_FREQ_GOV_PERFORMANCE PSI UCLAMP_TASK UCLAMP_TASK_GROUP SCHEDSTATS; do
    "$KERNEL_DIR/scripts/config" --file "$BUILD_OBJ/.config" --state "$cfg"
done

log "Validating kernel configuration"

bash "$ROOT/scripts/check_kernel_config.sh" \
    "$BUILD_OBJ/.config" "$KSU" "$SUSFS_ENABLED"

bash "$ROOT/scripts/verify_optional_features_config.sh" \
    "$BUILD_OBJ/.config"

check_cfg() {
    local got

    got=$("$KERNEL_DIR/scripts/config" \
        --file "$BUILD_OBJ/.config" --state "$1")

    [ "$got" = "$2" ] || \
        die "CONFIG_$1=$got (expected $2)"
}

check_cfg MODVERSIONS y
check_cfg KPROBES y

check_cfg OVERLAY_FS y
check_cfg TMPFS_XATTR y
check_cfg TMPFS_POSIX_ACL y

case "$KSU" in
    finasu)
        check_cfg KSU y
        check_cfg KALLSYMS_ALL y
        check_cfg EXT4_FS y
        check_cfg HEADERS_INSTALL y
        check_cfg SECURITY_DEFEX n

        if [ "$SUSFS_ENABLED" = 1 ]; then
            check_cfg KSU_SUSFS y
            check_cfg KSU_SUSFS_PRIORITY_UID_FILTER y
        fi
        ;;

    sukisu)
        check_cfg KSU y
        check_cfg SECURITY_DEFEX n

        if [ "$SUSFS_ENABLED" = 1 ]; then
            check_cfg KSU_SUSFS y
            check_cfg KSU_SUSFS_INLINE_HOOK y
            check_cfg KSU_SUSFS_PRIORITY_UID_FILTER y
        fi
        ;;

    kazesu)
        check_cfg KSU y
        check_cfg KPM y
        check_cfg KALLSYMS_ALL y
        check_cfg SECURITY_DEFEX n
        ;;

    next)
        check_cfg KSU y
        check_cfg SECURITY_DEFEX n

        if [ "$SUSFS_ENABLED" = 1 ]; then
            check_cfg KSU_SUSFS y
            check_cfg KSU_SUSFS_PRIORITY_UID_FILTER y
        fi
        ;;

    bakasu)
        check_cfg KSU y
        check_cfg KSU_SUSFS y
        check_cfg KSU_TRACEPOINT_HOOK n
        check_cfg KSU_SUSFS_PRIORITY_UID_FILTER y
        check_cfg KALLSYMS_ALL y
        check_cfg KPROBES y
        check_cfg EXT4_FS y
        check_cfg SECURITY_DEFEX n
        ;;
    
    none)
        check_cfg KSU undef
        ;;
esac
report_stage "Kernel configuration" "$((SECONDS - STAGE_STARTED))"

# ---------------------------------------------------------
# Config-only mode
# ---------------------------------------------------------

if [ "${CONFIG_ONLY:-0}" = 1 ]; then
    cp "$BUILD_OBJ/.config" "$DIST/kernel.config"
    log "CONFIG_ONLY=1: configuration generated"
    exit 0
fi

# ---------------------------------------------------------
# Kernel build
# ---------------------------------------------------------

STAGE_STARTED=$SECONDS
CURRENT_STAGE="kernel compilation"
if [[ "$KERNEL_SOURCE" == "6.6.89" ]]; then
    log "Building vmlinux with $JOBS jobs"

    LINK_STARTED=$SECONDS
    make "${MAKE_ARGS[@]}" vmlinux
    report_stage "Kernel compilation and linking/BTF" "$((SECONDS - LINK_STARTED))"

    IMAGE_STARTED=$SECONDS
    log "Generating Image and Image.gz"
    make "${MAKE_ARGS[@]}" Image Image.gz
    cp "$BUILD_OBJ/arch/arm64/boot/Image" "$DIST/"
    cp "$BUILD_OBJ/arch/arm64/boot/Image.gz" "$DIST/"
    cp "$BUILD_OBJ/.config" "$DIST/kernel.config"
    cp "$BUILD_OBJ/System.map" "$DIST/"

    if command -v lz4 >/dev/null; then
        lz4 -f -l -12 --favor-decSpeed \
            "$DIST/Image" "$DIST/Image.lz4" >/dev/null
    fi
    report_stage "Image generation" "$((SECONDS - IMAGE_STARTED))"
    report_stage "Module staging" 0
else
    KLEAF_KSU_SRC=""
    KLEAF_KSU_VERSION=""
    KLEAF_KSU_GIT_VERSION=""
    KLEAF_KSU_GIT_TAG=""
    KLEAF_KSU_VERSION_FULL=""
    KLEAF_KSU_EXPECTED_SIZE2=""
    KLEAF_KSU_EXPECTED_HASH2=""
    KLEAF_KSU_SECOND_SIGNATURE_RELEASE=""
    KLEAF_KSU_MANAGER_PACKAGE=""
    if [[ "$KERNEL_SOURCE" == "6.6.127" && "$KSU" != "none" ]]; then
        KLEAF_KSU_VERSION="$KSU_VERSION"
    fi
    if [[ "$KERNEL_SOURCE" == "6.6.127" &&
          ( "$KSU" == "finasu" || "$KSU" == "next" ) ]]; then
        KLEAF_KSU_GIT_VERSION="$KSU_GIT_VERSION"
        KLEAF_KSU_GIT_TAG="$KSU_GIT_TAG"
        if [[ "$KSU" == "finasu" ]]; then
            KLEAF_KSU_VERSION_FULL="$KSU_VERSION_FULL"
        fi
    fi
    if [[ "$KERNEL_SOURCE" == "6.6.127" && "$KSU" == "finasu" ]]; then
        KLEAF_KSU_EXPECTED_SIZE2="$FINASU_MANAGER_SIGNATURE_SIZE"
        KLEAF_KSU_EXPECTED_HASH2="$FINASU_MANAGER_SIGNATURE_HASH"
        KLEAF_KSU_SECOND_SIGNATURE_RELEASE="1"
        KLEAF_KSU_MANAGER_PACKAGE="$FINASU_MANAGER_PACKAGE"
    fi
    if [[ "$KERNEL_SOURCE" == "6.6.127" &&
          ( "$KSU" == "kazesu" || "$KSU" == "bakasu" ) ]]; then
        KLEAF_KSU_SRC="$KSU_SRC/kernel"
    fi

    KLEAF_OVERLAY_NAME="majesty-workflow.config" \
        KLEAF_KSU_SRC="$KLEAF_KSU_SRC" \
        KLEAF_KSU_VERSION="$KLEAF_KSU_VERSION" \
        KLEAF_KSU_GIT_VERSION="$KLEAF_KSU_GIT_VERSION" \
        KLEAF_KSU_GIT_TAG="$KLEAF_KSU_GIT_TAG" \
        KLEAF_KSU_VERSION_FULL="$KLEAF_KSU_VERSION_FULL" \
        KLEAF_KSU_EXPECTED_SIZE2="$KLEAF_KSU_EXPECTED_SIZE2" \
        KLEAF_KSU_EXPECTED_HASH2="$KLEAF_KSU_EXPECTED_HASH2" \
        KLEAF_KSU_SECOND_SIGNATURE_RELEASE="$KLEAF_KSU_SECOND_SIGNATURE_RELEASE" \
        KLEAF_KSU_MANAGER_PACKAGE="$KLEAF_KSU_MANAGER_PACKAGE" \
        CONFIG_ONLY=0 \
        bash "$ROOT/scripts/build_samsung_kleaf.sh" \
            "$SAMSUNG_SOURCE_DIR" "$BUILD_OBJ" "$DIST"
    report_stage "KLEAF compilation/linking/BTF/module staging/image generation" \
        "$((SECONDS - STAGE_STARTED))"

    if [[ "$KERNEL_SOURCE" == "6.6.127" && "$KSU" != "none" ]]; then
        KLEAF_OUT="$SAMSUNG_SOURCE_DIR/out/target/product/a14xm/obj/KLEAF_OBJ"
        VMLINUX="$(find -L "$KLEAF_OUT" -type f -name vmlinux -print -quit)"
        [[ -n "$VMLINUX" ]] || die "KLEAF did not retain the linked vmlinux for root validation"
        [[ -s "$DIST/System.map" ]] || die "KLEAF did not provide System.map for root validation"
        bash "$ROOT/scripts/validate_6_6_127_root.sh" \
            "$KSU" "$EXPECTED_KSU_REPO" "$KSU_COMMIT" "$KSU_VERSION" \
            "$KSU_SRC" "$KERNEL_DIR/drivers/kernelsu" \
            "$DIST/kernel.config" "$DIST/Image" "$VMLINUX" "$DIST/System.map" \
            "$DIST/kleaf-build.log" "$KSU_VERSION_FULL"
    fi
fi

if [[ "$KERNEL_SOURCE" == "6.6.89" ]]; then
    RELEASE="$(cat "$BUILD_OBJ/include/config/kernel.release")"
else
    RELEASE="$(cat "$DIST/kernel.release")"
fi
[[ "$RELEASE" == "$EXPECTED_KERNEL_RELEASE" ]] ||
    die "Kernel release mismatch: expected $EXPECTED_KERNEL_RELEASE, found $RELEASE"
echo "$RELEASE" > "$DIST/kernel.release"

# ---------------------------------------------------------
# Build manifest (optional)
# ---------------------------------------------------------

if [ "${GENERATE_MANIFEST:-1}" = "1" ]; then

    get_revision() {
        local dir="$1"

        if git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
            git -C "$dir" rev-parse HEAD
        else
            echo "unknown"
        fi
    }

    {
        echo "Device: Samsung Galaxy A14 5G"
        echo "Model: SM-A146P"
        echo "Platform: MT6833"
        echo "Android target: 15"
        echo "Kernel target: 6.6"
        echo "Kernel source selection: $KERNEL_SOURCE"
        echo "Kernel version: $KERNEL_VERSION"
        echo "Kernel source version: $KERNEL_SOURCE_VERSION"
        echo "Root flavor: $KSU"
        echo "Root version: $KSU_VERSION"

        if [ "$KSU" = "sukisu" ]; then
            echo "SukiSU kernel version code: $SUKISU_VERSION_CODE"
        elif [ "$KSU" = "kazesu" ]; then
            echo "KazeSU kernel/Manager expected version code: $KAZESU_VERSION_CODE"
        fi

        echo "Root source revision: $KSU_COMMIT"
        if [[ "$KERNEL_SOURCE" == "6.6.127" && "$KSU" != "none" ]]; then
            echo "Root source repository: $(cat "$DIST/root-manager-repository.txt")"
            echo "Root selected ref: $(cat "$DIST/root-manager-ref.txt")"
            echo "Root source branch: $(cat "$DIST/root-manager-branch.txt")"
            echo "Root source tag: $(cat "$DIST/root-manager-tag.txt")"
            echo "Root expected compiled version: $KSU_VERSION"
            echo "Root compiled full version: $(cat "$DIST/root-manager-full-version.txt")"
            echo "Root KLEAF build log: $DIST/kleaf-build.log"
        fi
        echo "SUSFS enabled: $SUSFS_ENABLED"
        echo "Kernel release: $RELEASE"
        echo "Kernel source revision: $(get_revision "$KERNEL_DIR")"
        echo "Device modules revision: $(get_revision "$DM_DIR")"
        echo "Compiler: $(clang --version | head -n1)"
        echo "Build date UTC: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo "GitHub run number: ${GITHUB_RUN_NUMBER:-local}"
        echo "GitHub run attempt: ${GITHUB_RUN_ATTEMPT:-local}"
        echo "Config SHA256:"
        sha256sum "$BUILD_OBJ/.config"

    } > "$DIST/build-manifest.txt"

    log "Build manifest generated: $DIST/build-manifest.txt"

else
    rm -f "$DIST/build-manifest.txt"
    log "Build manifest generation disabled"
fi

log "Build completed successfully"
