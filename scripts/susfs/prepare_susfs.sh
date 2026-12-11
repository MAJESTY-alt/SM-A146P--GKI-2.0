
#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

KERNEL_DIR="${1:-$ROOT/kernel-6.6}"
KSU_SRC="${2:-$KERNEL_DIR/KernelSU-Next}"

SUSFS_REPO="${SUSFS_REPO:-https://gitlab.com/simonpunk/susfs4ksu.git}"
SUSFS_BRANCH="${SUSFS_BRANCH:-gki-android15-6.6}"
SUSFS_REF="${SUSFS_REF:-f98f082}"
SUSFS_SRC="${SUSFS_SRC:-$ROOT/out/susfs4ksu}"

PATCH_FILE="$SUSFS_SRC/kernel_patches/50_add_susfs_in_gki-android15-6.6.patch"

die() {
    echo "ERROR: $*" >&2
    exit 1
}

echo "==> Preparing SUSFS for Android 15 / Linux 6.6"

[ -d "$KERNEL_DIR/fs" ] || die "Kernel fs directory missing"
[ -d "$KERNEL_DIR/include/linux" ] || die "Kernel headers missing"
[ -d "$KSU_SRC/kernel" ] || die "KernelSU source missing"

grep -q 'config KSU_SUSFS' "$KSU_SRC/kernel/Kconfig" ||
    die "Selected KernelSU source has no SUSFS Kconfig"

grep -q 'fs/susfs.c' "$KSU_SRC/kernel/Kbuild" ||
    die "Selected KernelSU source does not expect fs/susfs.c"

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
    die "Android 15 6.6 kernel patch missing"

[ ! -e "$KERNEL_DIR/fs/susfs.c" ] ||
    die "fs/susfs.c already exists; refusing duplicate integration"

echo "==> Normalizing Samsung kernel include context"

python3 - "$KERNEL_DIR" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])

# namespace.c: relocate Samsung's conditional include block
# so the SUSFS patch context remains contiguous.
path = root / "fs/namespace.c"
data = path.read_text()

block = (
    "#ifdef CONFIG_PROC_STLOG\n"
    "#include <linux/fslog.h>\n"
    "#endif\n"
)

if block in data:
    data = data.replace(block, "", 1)
    anchor = "#include <linux/fs_context.h>\n"
    if anchor not in data:
        raise SystemExit("ERROR: namespace.c anchor missing")
    data = data.replace(anchor, block + anchor, 1)

path.write_text(data)

# base.c: restore the include expected by the SUSFS patch.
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

cp "$SUSFS_SRC/kernel_patches/fs/susfs.c" \
   "$KERNEL_DIR/fs/susfs.c"

cp "$SUSFS_SRC/kernel_patches/include/linux/susfs.h" \
   "$KERNEL_DIR/include/linux/susfs.h"

cp "$SUSFS_SRC/kernel_patches/include/linux/susfs_def.h" \
   "$KERNEL_DIR/include/linux/susfs_def.h"

echo "==> Checking kernel patch compatibility"

patch --dry-run -p1 -d "$KERNEL_DIR" < "$PATCH_FILE" ||
    die "SUSFS patch does not match this kernel source"

patch --batch -p1 -d "$KERNEL_DIR" < "$PATCH_FILE"

grep -q 'CONFIG_KSU_SUSFS' "$KERNEL_DIR/fs/Makefile" ||
    die "SUSFS filesystem build entry missing"

echo "SUSFS source revision: $(git -C "$SUSFS_SRC" rev-parse --short HEAD)"
echo "SUSFS source files copied and kernel patch applied"
