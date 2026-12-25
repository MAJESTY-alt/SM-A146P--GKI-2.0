#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FIXER="$ROOT/scripts/susfs/ensure_finasu_fuse_dirent.sh"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

KERNEL_DIR="$TMP_DIR/kernel"
FINASU_DIR="$TMP_DIR/FinaSU"
mkdir -p "$KERNEL_DIR/fs" "$FINASU_DIR/kernel/feature"

cat > "$KERNEL_DIR/fs/susfs.c" <<'C'
// SPDX-License-Identifier: GPL-2.0
static spinlock_t susfs_spin_lock;
static LIST_HEAD(LH_SUS_PATH_LOOP);
static LIST_HEAD(LH_SUS_PATH_ANDROID_DATA);
static LIST_HEAD(LH_SUS_PATH_SDCARD);
struct st_susfs_sus_path_list;
static bool is_i_uid_not_allowed(uid_t uid);
C
printf 'extern bool susfs_is_fuse_dirent_sus_path(struct super_block *, u64);\n' \
    > "$FINASU_DIR/kernel/feature/path_hide.c"

bash "$FIXER" "$KERNEL_DIR" "$FINASU_DIR"
grep -Fq '#include <linux/magic.h>' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'sb->s_magic != FUSE_SUPER_MAGIC' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'entry->info.target_ino == ino' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'is_i_uid_not_allowed(entry->info.i_uid)' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'LH_SUS_PATH_LOOP' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'LH_SUS_PATH_ANDROID_DATA' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'LH_SUS_PATH_SDCARD' "$KERNEL_DIR/fs/susfs.c"
bash "$FIXER" "$KERNEL_DIR" "$FINASU_DIR"
[[ "$(grep -Fc 'bool susfs_is_fuse_dirent_sus_path(' "$KERNEL_DIR/fs/susfs.c")" -eq 1 ]]

echo "FinaSU SUSFS FUSE dirent integration passed"
