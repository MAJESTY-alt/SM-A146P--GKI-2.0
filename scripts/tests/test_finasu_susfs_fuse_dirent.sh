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
#ifdef CONFIG_KSU_SUSFS_SUS_PATH
DEFINE_STATIC_SRCU(susfs_srcu_sus_path_loop);
static LIST_HEAD(LH_SUS_PATH_LOOP);
struct st_susfs_sus_path_list {
    struct list_head list;
    char target_pathname[SUSFS_MAX_LEN_PATHNAME];
};
bool susfs_is_uid_allowed_for_sus_path(uid_t uid);
#endif
C
printf 'extern bool susfs_is_fuse_dirent_sus_path(struct super_block *sb, u64 ino);\n' \
    > "$FINASU_DIR/kernel/feature/path_hide.c"

bash "$FIXER" "$KERNEL_DIR" "$FINASU_DIR"
grep -Fq '#include <linux/magic.h>' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'struct st_susfs_sus_path_list *entry' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'list_for_each_entry_srcu(entry, &LH_SUS_PATH_LOOP, list,' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'kern_path(entry->target_pathname, LOOKUP_FOLLOW, &path)' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'inode->i_sb == sb && inode->i_ino == ino' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'saved = override_creds(ksu_cred)' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'revert_creds(saved)' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'susfs_is_uid_allowed_for_sus_path(uid)' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'uid_t uid = current_uid().val % 100000' "$KERNEL_DIR/fs/susfs.c"

bash "$FIXER" "$KERNEL_DIR" "$FINASU_DIR"
[[ "$(grep -Fc 'bool susfs_is_fuse_dirent_sus_path(' "$KERNEL_DIR/fs/susfs.c")" -eq 1 ]]
[[ "$(grep -Fc 'MAJESTY: FinaSU FUSE dirent SUSFS compatibility.' "$KERNEL_DIR/fs/susfs.c")" -eq 1 ]]

echo "FinaSU SUSFS FUSE dirent integration passed"
