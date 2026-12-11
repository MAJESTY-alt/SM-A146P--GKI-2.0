
#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

KERNEL_DIR="${1:-$ROOT/kernel-6.6}"
KSU_SRC="${2:-$KERNEL_DIR/KernelSU-Next}"
KSU_FLAVOR="${3:-${KSU:-next}}"

SUSFS_REPO="${SUSFS_REPO:-https://gitlab.com/simonpunk/susfs4ksu.git}"
SUSFS_BRANCH="${SUSFS_BRANCH:-gki-android15-6.6}"
SUSFS_REF="${SUSFS_REF:-f98f08223bbf469cc0a1542166383d253557fc32}"
SUSFS_SRC="${SUSFS_SRC:-$ROOT/out/susfs4ksu}"

PATCH_FILE="$SUSFS_SRC/kernel_patches/50_add_susfs_in_gki-android15-6.6.patch"

die() {
    echo "ERROR: $*" >&2
    exit 1
}

echo "==> Preparing SUSFS v2.4.0"
echo "==> Root flavor: $KSU_FLAVOR"

[ -d "$KERNEL_DIR/fs" ] || die "Kernel fs directory missing"
[ -d "$KERNEL_DIR/include/linux" ] || die "Kernel headers missing"
[ -d "$KSU_SRC/kernel" ] || die "Selected root source missing"

case "$KSU_FLAVOR" in
    finasu)
        grep -q 'config KSU_SUSFS' "$KSU_SRC/kernel/Kconfig" ||
            die "FinaSU SUSFS Kconfig missing"

        grep -q 'extension/susfs.o' "$KSU_SRC/kernel/Kbuild" ||
            die "FinaSU SUSFS object entry missing"
        ;;
    sukisu)
        grep -q 'config KSU_SUSFS' "$KSU_SRC/kernel/Kconfig" ||
            die "Nova SUSFS Kconfig missing"

        grep -q 'config KSU_SUSFS_INLINE_HOOK' "$KSU_SRC/kernel/Kconfig" ||
            die "Nova inline-hook Kconfig missing"

        grep -q 'susfs_init();' "$KSU_SRC/kernel/ksu.c" ||
            die "Nova SUSFS initialization missing"

        grep -q 'CMD_SUSFS_ADD_SUS_PATH' "$KSU_SRC/kernel/supercall/supercall.c" ||
            die "Nova SUSFS command handler missing"

        grep -q 'CMD_SUSFS_SET_PRIORITY_UID_FILTER' "$KSU_SRC/kernel/supercall/supercall.c" ||
            die "Nova priority UID command handler missing"

        grep -q 'extension/susfs_extension.c' "$KSU_SRC/kernel/ksu.c" ||
            die "Nova unity-build extension include missing"
        ;;
    *)
        die "SUSFS integration is currently supported only for FinaSU and SukiSU-Nova"
        ;;
esac

echo "==> Fetching pinned SUSFS source"

if [ ! -d "$SUSFS_SRC/.git" ]; then
    mkdir -p "$(dirname "$SUSFS_SRC")"

    git clone --quiet --single-branch \
        --branch "$SUSFS_BRANCH" \
        "$SUSFS_REPO" "$SUSFS_SRC"
else
    git -C "$SUSFS_SRC" fetch --quiet --unshallow origin "$SUSFS_BRANCH" \
        || git -C "$SUSFS_SRC" fetch --quiet origin "$SUSFS_BRANCH"
fi

git -C "$SUSFS_SRC" checkout --quiet "$SUSFS_REF"

[ -s "$SUSFS_SRC/kernel_patches/fs/susfs.c" ] ||
    die "SUSFS source file missing"

[ -s "$SUSFS_SRC/kernel_patches/include/linux/susfs.h" ] ||
    die "SUSFS header missing"

[ -s "$SUSFS_SRC/kernel_patches/include/linux/susfs_def.h" ] ||
    die "SUSFS definitions header missing"

[ -s "$PATCH_FILE" ] ||
    die "Android 15 / 6.6 kernel patch missing"

[ ! -e "$KERNEL_DIR/fs/susfs.c" ] ||
    die "fs/susfs.c already exists; refusing duplicate integration"

echo "==> Normalizing Samsung kernel include context"

python3 - "$KERNEL_DIR" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])

path = root / "fs/namespace.c"
data = path.read_text()

block = (
    "#ifdef CONFIG_PROC_STLOG\n"
    "#include <linux/fslog.h>\n"
    "#endif\n"
)

data = data.replace(block, "")

anchor = "#include <linux/syscalls.h>\n"

if anchor not in data:
    raise SystemExit("ERROR: namespace.c syscalls include missing")

data = data.replace(anchor, block + "\n" + anchor, 1)
path.write_text(data)

path = root / "fs/proc/base.c"
data = path.read_text()

if "#include <linux/dma-buf.h>" not in data:
    anchor = "#include <linux/cpufreq_times.h>\n"

    if anchor not in data:
        raise SystemExit("ERROR: base.c cpufreq include missing")

    data = data.replace(
        anchor,
        anchor + "#include <linux/dma-buf.h>\n",
        1
    )

path.write_text(data)

print("Samsung include context normalized")
PY

echo "==> Copying SUSFS source files"

cp "$SUSFS_SRC/kernel_patches/fs/susfs.c" \
   "$KERNEL_DIR/fs/susfs.c"

cp "$SUSFS_SRC/kernel_patches/include/linux/susfs.h" \
   "$KERNEL_DIR/include/linux/susfs.h"

cp "$SUSFS_SRC/kernel_patches/include/linux/susfs_def.h" \
   "$KERNEL_DIR/include/linux/susfs_def.h"

# SUSFS v2.4.0 uses vmalloc()/vfree(); include the declaration explicitly.
if ! grep -q '#include <linux/vmalloc.h>' "$KERNEL_DIR/fs/susfs.c"; then
    sed -i '1a #include <linux/vmalloc.h>' "$KERNEL_DIR/fs/susfs.c"
fi

echo "==> Checking kernel patch compatibility"

if ! patch --dry-run --batch -p1 -d "$KERNEL_DIR" < "$PATCH_FILE"; then
    die "SUSFS patch does not match this kernel source"
fi

echo "==> Applying SUSFS kernel patch"

patch --batch -p1 -d "$KERNEL_DIR" < "$PATCH_FILE"

grep -q 'susfs.o' "$KERNEL_DIR/fs/Makefile" ||
    die "SUSFS filesystem build entry missing"

echo "SUSFS source revision: $(git -C "$SUSFS_SRC" rev-parse HEAD)"
echo "SUSFS root flavor: $KSU_FLAVOR"
echo "========================================"
echo "SUSFS preparation completed successfully"
echo "========================================"
