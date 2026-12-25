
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
PATCH_COMPAT="$ROOT/out/50_add_susfs_samsung-compatible.patch"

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

        grep -RqsE --include='*.c' --include='*.h' \
            'susfs_init[[:space:]]*\(' "$KSU_SRC/kernel" ||
            die "Nova SUSFS initialization missing"

        grep -RqsE --include='*.c' --include='*.h' \
            'CMD_SUSFS_ADD_SUS_PATH' "$KSU_SRC/kernel" ||
            die "Nova SUSFS command handler missing"

        grep -RqsE --include='*.c' --include='*.h' \
            'CMD_SUSFS_SET_PRIORITY_UID_FILTER' "$KSU_SRC/kernel" ||
            die "Nova priority UID command handler missing"

        grep -RqsE --include='*.c' --include='*.h' \
            'extension/susfs_extension\.c' "$KSU_SRC/kernel" ||
            die "Nova unity-build extension include missing"
        ;;

      next)
        grep -q 'config KSU_SUSFS' "$KSU_SRC/kernel/Kconfig" ||
            die "KernelSU-Next SUSFS Kconfig missing"

        grep -q 'susfs_init();' "$KSU_SRC/kernel/core/init.c" ||
            die "KernelSU-Next SUSFS initialization missing"

        grep -q '#include <linux/susfs.h>' \
            "$KSU_SRC/kernel/core/init.c" ||
            die "KernelSU-Next SUSFS header integration missing"

        grep -q 'CONFIG_KSU_SUSFS' "$KSU_SRC/kernel/Kbuild" ||
            die "KernelSU-Next SUSFS Kbuild integration missing"
        ;;
    
    bakasu)
        grep -q 'config KSU_SUSFS' "$KSU_SRC/kernel/Kconfig" ||
            die "BakaSU SUSFS Kconfig missing"

        grep -q 'include.*inline_hook_check.mk' "$KSU_SRC/kernel/Kbuild" ||
            die "BakaSU inline-hook checker missing"

        grep -q 'include.*susfs_compat.mk' "$KSU_SRC/kernel/Kbuild" ||
            die "BakaSU SUSFS compatibility checker missing"

        grep -q 'susfs_init();' "$KSU_SRC/kernel/core/init.c" ||
            die "BakaSU SUSFS initialization missing"
        ;;
    
      *)
        die "SUSFS unsupported for root flavor: $KSU_FLAVOR"
        ;;
esac

echo "==> Fetching pinned SUSFS source"

if [ ! -d "$SUSFS_SRC/.git" ]; then
    mkdir -p "$(dirname "$SUSFS_SRC")"

    git clone --quiet --single-branch \
        --branch "$SUSFS_BRANCH" \
        "$SUSFS_REPO" "$SUSFS_SRC"
fi

if ! git -C "$SUSFS_SRC" cat-file -e "$SUSFS_REF^{commit}" 2>/dev/null; then
    git -C "$SUSFS_SRC" fetch --quiet --depth=1 origin "$SUSFS_REF"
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

echo "==> Preparing Samsung-compatible SUSFS patch"

mkdir -p "$ROOT/out"

python3 - "$KERNEL_DIR" "$PATCH_FILE" "$PATCH_COMPAT" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])
patch_file = Path(sys.argv[2])
compat_file = Path(sys.argv[3])

# Preserve Samsung's existing fslog.h block.
# Only add the missing dma-buf include to proc/base.c.

base = root / "fs/proc/base.c"
data = base.read_text()

if "#include <linux/dma-buf.h>" not in data:
    anchor = "#include <linux/cpufreq_times.h>\n"

    if anchor not in data:
        raise SystemExit("ERROR: base.c cpufreq include missing")

    data = data.replace(
        anchor,
        anchor + "#include <linux/dma-buf.h>\n",
        1
    )

base.write_text(data)

# Manually apply the additions from SUSFS namespace hunk #1.
# That hunk has incompatible context because Samsung added fslog.h.

namespace = root / "fs/namespace.c"
data = namespace.read_text()

include_anchor = "#include <linux/mnt_idmapping.h>\n"

include_addition = (
    "#ifdef CONFIG_KSU_SUSFS\n"
    "#include <linux/susfs_def.h>\n"
    "#endif // #ifdef CONFIG_KSU_SUSFS\n"
)

if "#include <linux/susfs_def.h>" not in data:
    if include_anchor not in data:
        raise SystemExit("ERROR: namespace.c mnt_idmapping anchor missing")

    data = data.replace(
        include_anchor,
        include_anchor + include_addition,
        1
    )

trace_anchor = "#include <trace/hooks/fs.h>\n"

mount_addition = (
    "\n"
    "#ifdef CONFIG_KSU_SUSFS_SUS_MOUNT\n"
    "extern bool susfs_is_current_ksu_domain(void);\n"
    "extern struct static_key_true susfs_is_sdcard_android_data_not_decrypted;\n"
    "\n"
    "#define CL_COPY_MNT_NS BIT(25) /* used by copy_mnt_ns() */\n"
    "#endif // #ifdef CONFIG_KSU_SUSFS_SUS_MOUNT\n"
)

if "CL_COPY_MNT_NS BIT(25)" not in data:
    if trace_anchor not in data:
        raise SystemExit("ERROR: namespace.c trace hook anchor missing")

    data = data.replace(
        trace_anchor,
        trace_anchor + mount_addition,
        1
    )

namespace.write_text(data)

# Remove ONLY the first namespace hunk from the SUSFS patch.
# Its changes have already been inserted above.
# Keep all remaining namespace hunks and every other file patch.

lines = patch_file.read_text().splitlines(keepends=True)

diff_start = next(
    (i for i, line in enumerate(lines)
     if line.startswith("diff --git a/fs/namespace.c b/fs/namespace.c")),
    None
)

if diff_start is None:
    raise SystemExit("ERROR: namespace.c diff not found in SUSFS patch")

first_hunk = next(
    (i for i in range(diff_start + 1, len(lines))
     if lines[i].startswith("@@ ")),
    None
)

if first_hunk is None:
    raise SystemExit("ERROR: first namespace hunk missing")

second_hunk = next(
    (i for i in range(first_hunk + 1, len(lines))
     if lines[i].startswith("@@ ")),
    None
)

if second_hunk is None:
    raise SystemExit("ERROR: remaining namespace hunks missing")

del lines[first_hunk:second_hunk]

compat_file.write_text("".join(lines))

print("Samsung fslog.h block preserved")
print("SUSFS namespace include inserted")
print("SUSFS mount declarations inserted")
print("Incompatible namespace hunk #1 removed")
print("Remaining SUSFS patch hunks preserved")
PY

echo "==> Checking SUSFS patch compatibility"

if ! patch --dry-run --batch -p1 -d "$KERNEL_DIR" < "$PATCH_COMPAT"; then
    die "Remaining SUSFS patch does not match this kernel source"
fi

echo "==> Applying SUSFS kernel patch"

patch --batch -p1 -d "$KERNEL_DIR" < "$PATCH_COMPAT"

echo "==> Copying SUSFS source files"

cp "$SUSFS_SRC/kernel_patches/fs/susfs.c" \
   "$KERNEL_DIR/fs/susfs.c"

cp "$SUSFS_SRC/kernel_patches/include/linux/susfs.h" \
   "$KERNEL_DIR/include/linux/susfs.h"

cp "$SUSFS_SRC/kernel_patches/include/linux/susfs_def.h" \
   "$KERNEL_DIR/include/linux/susfs_def.h"

if [ "$KSU_FLAVOR" = "finasu" ]; then
    bash "$ROOT/scripts/susfs/ensure_finasu_fuse_dirent.sh" \
        "$KERNEL_DIR" "$KSU_SRC"
fi

if ! grep -q '#include <linux/vmalloc.h>' "$KERNEL_DIR/fs/susfs.c"; then
    sed -i '1a #include <linux/vmalloc.h>' "$KERNEL_DIR/fs/susfs.c"
fi

grep -q 'susfs.o' "$KERNEL_DIR/fs/Makefile" ||
    die "SUSFS filesystem build entry missing"

echo "SUSFS source revision: $(git -C "$SUSFS_SRC" rev-parse HEAD)"
echo "SUSFS root flavor: $KSU_FLAVOR"

echo "========================================"
echo "SUSFS preparation completed successfully"
echo "========================================"
