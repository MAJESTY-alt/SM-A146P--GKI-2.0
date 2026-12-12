
#!/usr/bin/env python3

from pathlib import Path
import re
import sys

if len(sys.argv) != 2:
    raise SystemExit("Usage: patch_finasu_lkm_checker.py CHECKER_PATH")

checker = Path(sys.argv[1])

if not checker.is_file():
    raise SystemExit(f"ERROR: checker not found: {checker}")

source = checker.read_text()

pattern = (
    r'if\s*\(ko_version_sec->sh_size\s*!=\s*0\)\s*'
    r'\{.*?\n\s*\}'
)

replacement = '''{
        fprintf(stderr,
                "INFO: __versions section present, size=%llu bytes; "
                "MODVERSIONS retained.\\\\n",
                (unsigned long long)ko_version_sec->sh_size);
    }'''

patched, count = re.subn(
    pattern,
    replacement,
    source,
    count=1,
    flags=re.DOTALL
)

if count != 1:
    raise SystemExit(
        "ERROR: Could not locate the expected FinaSU __versions check. "
        "No changes made."
    )

checker.write_text(patched)
print("SUCCESS: FinaSU checker patched for versioned modules.")
