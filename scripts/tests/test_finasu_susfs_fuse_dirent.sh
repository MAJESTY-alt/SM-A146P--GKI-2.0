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
static DEFINE_MUTEX(susfs_mutex_lock_sus_path);
static LIST_HEAD(LH_SUS_PATH_LOOP);

void susfs_add_sus_path(void __user **user_info) {
    if (fuse_path) {
        set_bit(AS_FLAGS_SUS_PATH, &fi->inode.i_state);
        set_bit(AS_FLAGS_SUS_PATH, &inode->i_state);
        info.err = 0;
        goto out_path_put_path;
    }
    set_bit(AS_FLAGS_SUS_PATH, &inode->i_state);
    info.err = 0;
}

void susfs_add_sus_path_loop(void __user **user_info) {
    strncpy(new_list->target_pathname, info.target_pathname, SUSFS_MAX_LEN_PATHNAME - 1);
    INIT_LIST_HEAD(&new_list->list);
    list_add_tail_rcu(&new_list->list, &LH_SUS_PATH_LOOP);
}

static void susfs_run_sus_path_loop(void)
{
}

bool susfs_is_uid_allowed_for_sus_path(uid_t uid);
#endif
C
printf 'extern bool susfs_is_fuse_dirent_sus_path(struct super_block *sb, u64 ino);\n' \
    > "$FINASU_DIR/kernel/feature/path_hide.c"

bash "$FIXER" "$KERNEL_DIR" "$FINASU_DIR"
grep -Fq 'struct susfs_fuse_dirent_path' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'susfs_record_fuse_dirent_path(info.target_pathname)' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'list_add_tail_rcu(&new_entry->list, &LH_SUSFS_FUSE_DIRENT_PATHS)' \
    "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'kern_path(entry->pathname, LOOKUP_FOLLOW, &path)' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'inode->i_sb == sb && inode->i_ino == ino' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'susfs_is_uid_allowed_for_sus_path(uid)' "$KERNEL_DIR/fs/susfs.c"
grep -Fq 'uid_t uid = current_uid().val % 100000' "$KERNEL_DIR/fs/susfs.c"
[[ "$(grep -Fc 'susfs_record_fuse_dirent_path(info.target_pathname)' "$KERNEL_DIR/fs/susfs.c")" -eq 2 ]]

bash "$FIXER" "$KERNEL_DIR" "$FINASU_DIR"
[[ "$(grep -Fc 'bool susfs_is_fuse_dirent_sus_path(' "$KERNEL_DIR/fs/susfs.c")" -eq 1 ]]
[[ "$(grep -Fc 'struct susfs_fuse_dirent_path {' "$KERNEL_DIR/fs/susfs.c")" -eq 1 ]]

echo "FinaSU SUSFS FUSE dirent integration passed"
