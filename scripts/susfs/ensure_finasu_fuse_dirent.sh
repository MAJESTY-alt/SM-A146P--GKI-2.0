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

for required in \
    'LH_SUS_PATH_LOOP' \
    'LH_SUS_PATH_ANDROID_DATA' \
    'LH_SUS_PATH_SDCARD' \
    'is_i_uid_not_allowed' \
    'struct st_susfs_sus_path_list'; do
    grep -Fq "$required" "$SUSFS_C" ||
        die "Cannot add the FinaSU FUSE path check: SUSFS lacks $required"
done

if ! grep -Fq '#include <linux/magic.h>' "$SUSFS_C"; then
    python3 - "$SUSFS_C" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
lines = path.read_text().splitlines(keepends=True)
insert_at = 1 if lines and "SPDX-License-Identifier:" in lines[0] else 0
lines.insert(insert_at, "#include <linux/magic.h>\n")
path.write_text("".join(lines))
PY
fi

cat >> "$SUSFS_C" <<'EOF'

#ifdef CONFIG_KSU_SUSFS_SUS_PATH
static bool susfs_fuse_dirent_matches(struct list_head *paths, u64 ino)
{
	struct st_susfs_sus_path_list *entry;

	list_for_each_entry(entry, paths, list) {
		if (entry->info.target_ino == ino &&
		    is_i_uid_not_allowed(entry->info.i_uid))
			return true;
	}
	return false;
}

bool susfs_is_fuse_dirent_sus_path(struct super_block *sb, u64 ino)
{
	bool hidden;

	if (!sb || sb->s_magic != FUSE_SUPER_MAGIC)
		return false;

	spin_lock(&susfs_spin_lock);
	hidden = susfs_fuse_dirent_matches(&LH_SUS_PATH_LOOP, ino) ||
		 susfs_fuse_dirent_matches(&LH_SUS_PATH_ANDROID_DATA, ino) ||
		 susfs_fuse_dirent_matches(&LH_SUS_PATH_SDCARD, ino);
	spin_unlock(&susfs_spin_lock);

	return hidden;
}
#endif
EOF

echo "Added FinaSU FUSE dirent lookup against SUSFS path entries"
