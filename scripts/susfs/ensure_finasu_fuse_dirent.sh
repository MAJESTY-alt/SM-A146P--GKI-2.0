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
import sys

path = Path(sys.argv[1])
text = path.read_text()
marker = "/* MAJESTY: FinaSU FUSE dirent SUSFS compatibility. */"
if marker in text:
    raise SystemExit("FinaSU SUSFS compatibility marker exists without its implementation")

required = (
    "DEFINE_STATIC_SRCU(susfs_srcu_sus_path_loop);",
    "static LIST_HEAD(LH_SUS_PATH_LOOP);",
    "struct st_susfs_sus_path_list",
    "target_pathname",
    "bool susfs_is_uid_allowed_for_sus_path(uid_t uid);",
)
for token in required:
    if token not in text:
        raise SystemExit(f"Pinned SUSFS path implementation changed; missing {token}")

if "#include <linux/magic.h>" not in text:
    lines = text.splitlines(keepends=True)
    insert_at = 1 if lines and "SPDX-License-Identifier:" in lines[0] else 0
    lines.insert(insert_at, "#include <linux/magic.h>\n")
    text = "".join(lines)

text += r'''

/* MAJESTY: FinaSU FUSE dirent SUSFS compatibility. */
#ifdef CONFIG_KSU_SUSFS_SUS_PATH
bool susfs_is_fuse_dirent_sus_path(struct super_block *sb, u64 ino)
{
	struct st_susfs_sus_path_list *entry;
	struct inode *inode;
	struct path path;
	const struct cred *saved;
	int srcu_idx;
	bool hidden = false;
	uid_t uid = current_uid().val % 100000;

	if (!sb || sb->s_magic != FUSE_SUPER_MAGIC ||
	    susfs_is_uid_allowed_for_sus_path(uid))
		return false;

	saved = override_creds(ksu_cred);
	srcu_idx = srcu_read_lock(&susfs_srcu_sus_path_loop);
	list_for_each_entry_srcu(entry, &LH_SUS_PATH_LOOP, list,
				 srcu_read_lock_held(&susfs_srcu_sus_path_loop)) {
		if (kern_path(entry->target_pathname, LOOKUP_FOLLOW, &path))
			continue;

		inode = d_backing_inode(path.dentry);
		if (inode && inode->i_sb == sb && inode->i_ino == ino)
			hidden = true;

		path_put(&path);
		if (hidden)
			break;
	}
	srcu_read_unlock(&susfs_srcu_sus_path_loop, srcu_idx);
	revert_creds(saved);

	return hidden;
}
#endif
'''
path.write_text(text)
PY

echo "Added FinaSU FUSE dirent lookup against SUSFS path-loop entries and UID policy"
