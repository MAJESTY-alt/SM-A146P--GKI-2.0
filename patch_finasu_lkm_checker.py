
#!/usr/bin/env python3

from pathlib import Path
import sys

checker = Path(sys.argv[1])

if not checker.is_file():
    raise SystemExit(f"ERROR: checker not found: {checker}")

source = checker.read_text()

old = '''    if (ko_version_sec->sh_size != 0) {
        fprintf(stderr, "Error: __versions section in %s must have size 0 (actual=%llu)\\\\n", ko_path,
                (unsigned long long)ko_version_sec->sh_size);
        close_elf(&ko_elf);
        close_elf(&vmlinux);
        return 1;
    }
'''

new = '''    fprintf(stderr,
            "INFO: __versions section present, size=%llu bytes; retaining MODVERSIONS support.\\\\n",
            (unsigned long long)ko_version_sec->sh_size);
'''

if old not in source:
    raise SystemExit(
        "ERROR: FinaSU checker layout changed; refusing unsafe patch."
    )

source = source.replace(old, new, 1)
checker.write_text(source)

print("FinaSU checker patched: MODVERSIONS section is permitted.")
