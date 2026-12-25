#!/usr/bin/env bash
set -euo pipefail

KERNEL_DIR="${1:?Usage: $0 <kernel-source> <finasu-source>}"
FINASU_DIR="${2:?Usage: $0 <kernel-source> <finasu-source>}"
SUSFS_C="$KERNEL_DIR/fs/susfs.c"
PATH_HIDE_C="$FINASU_DIR/kernel/feature/path_hide.c"

die() {
    echo "ERROR: $*" >&2
    exit 1
}

[[ -s "$SUSFS_C" ]] || die "SUSFS implementation is missing: $SUSFS_C"
[[ -s "$PATH_HIDE_C" ]] || die "FinaSU path-hide implementation is missing: $PATH_HIDE_C"

if ! grep -Fq 'susfs_is_fuse_dirent_sus_path' "$PATH_HIDE_C"; then
    exit 0
fi

if grep -Eq '^[[:space:]]*(bool|static[[:space:]]+bool)[[:space:]]+susfs_is_fuse_dirent_sus_path[[:space:]]*\(' "$SUSFS_C"; then
    echo "SUSFS already implements susfs_is_fuse_dirent_sus_path"
    exit 0
fi

python3 - "$SUSFS_C" <<'PY'
from pathlib import Path
import re
import sys

path = Path(sys.argv[1])
text = path.read_text()
marker = "/* MAJESTY: FinaSU FUSE dirent SUSFS compatibility. */"
if marker in text:
    raise SystemExit("FinaSU SUSFS compatibility marker exists without its implementation")

required = (
    "void susfs_add_sus_path(void __user **user_info) {",
    "bool susfs_is_uid_allowed_for_sus_path(uid_t uid);",
)
for token in required:
    if token not in text:
        raise SystemExit(f"Pinned SUSFS path implementation changed; missing {token}")

declaration_anchor = "void susfs_add_sus_path(void __user **user_info) {"
if text.count(declaration_anchor) != 1:
    raise SystemExit("Pinned SUSFS path implementation block changed")
text = text.replace(
    declaration_anchor,
    "static int susfs_record_fuse_dirent_path(const char *pathname);\n"
    + declaration_anchor,
    1,
)

sus_path_start = text.index("void susfs_add_sus_path(void __user **user_info) {")
sus_path_end = text.index("void susfs_add_sus_path_loop(void __user **user_info) {", sus_path_start)
sus_path = text[sus_path_start:sus_path_end]
inode_mark = re.compile(
    r"(?m)^([ \t]*)set_bit\(AS_FLAGS_SUS_PATH, &inode->i_state\);$"
)
sus_path, call_count = inode_mark.subn(
    lambda match: (
        f"{match.group(1)}info.err = "
        "susfs_record_fuse_dirent_path(info.target_pathname);\n"
        f"{match.group(1)}if (info.err)\n"
        f"{match.group(1)}\tgoto out_path_put_path;\n"
        f"{match.group(1)}set_bit(AS_FLAGS_SUS_PATH, &inode->i_state);"
    ),
    sus_path,
)
if call_count != 2:
    raise SystemExit(f"Expected two inode path-mark sites, found {call_count}")
text = text[:sus_path_start] + sus_path + text[sus_path_end:]

text += r'''

/* MAJESTY: FinaSU FUSE dirent SUSFS compatibility. */
#ifdef CONFIG_KSU_SUSFS_SUS_PATH
struct susfs_fuse_dirent_path {
	struct list_head list;
	char pathname[SUSFS_MAX_LEN_PATHNAME];
};

static DEFINE_STATIC_SRCU(susfs_srcu_fuse_dirent_paths);
static DEFINE_MUTEX(susfs_mutex_fuse_dirent_paths);
static LIST_HEAD(LH_SUSFS_FUSE_DIRENT_PATHS);

static int susfs_record_fuse_dirent_path(const char *pathname)
{
	struct susfs_fuse_dirent_path *entry;
	struct susfs_fuse_dirent_path *new_entry;

	if (!pathname || !*pathname)
		return -EINVAL;

	new_entry = kzalloc(sizeof(*new_entry), GFP_KERNEL);
	if (!new_entry)
		return -ENOMEM;

	if (strscpy(new_entry->pathname, pathname, sizeof(new_entry->pathname)) < 0) {
		kfree(new_entry);
		return -ENAMETOOLONG;
	}

	mutex_lock(&susfs_mutex_fuse_dirent_paths);
	list_for_each_entry(entry, &LH_SUSFS_FUSE_DIRENT_PATHS, list) {
		if (!strcmp(entry->pathname, new_entry->pathname)) {
			mutex_unlock(&susfs_mutex_fuse_dirent_paths);
			kfree(new_entry);
			return 0;
		}
	}
	list_add_tail_rcu(&new_entry->list, &LH_SUSFS_FUSE_DIRENT_PATHS);
	mutex_unlock(&susfs_mutex_fuse_dirent_paths);

	return 0;
}

bool susfs_is_fuse_dirent_sus_path(struct super_block *sb, u64 ino)
{
	struct susfs_fuse_dirent_path *entry;
	struct inode *inode;
	struct path path;
	int srcu_idx;
	bool hidden = false;
	uid_t uid = current_uid().val % 100000;

	if (!sb || sb->s_magic != FUSE_SUPER_MAGIC ||
	    susfs_is_uid_allowed_for_sus_path(uid))
		return false;

	srcu_idx = srcu_read_lock(&susfs_srcu_fuse_dirent_paths);
	list_for_each_entry_srcu(entry, &LH_SUSFS_FUSE_DIRENT_PATHS, list,
				 srcu_read_lock_held(&susfs_srcu_fuse_dirent_paths)) {
		if (kern_path(entry->pathname, LOOKUP_FOLLOW, &path))
			continue;

		inode = d_backing_inode(path.dentry);
		if (inode && inode->i_sb == sb && inode->i_ino == ino)
			hidden = true;

		path_put(&path);
		if (hidden)
			break;
	}
	srcu_read_unlock(&susfs_srcu_fuse_dirent_paths, srcu_idx);

	return hidden;
}
#endif
'''
path.write_text(text)
PY

echo "Added FinaSU FUSE dirent lookup using SUSFS-configured paths and UID policy"
