#!/usr/bin/env bash
set -euo pipefail

KERNEL_SOURCE="${1:?Usage: $0 <manager-kernel-source>}"
[[ -d "$KERNEL_SOURCE" ]] || {
    echo "ERROR: Manager kernel source is missing: $KERNEL_SOURCE" >&2
    exit 1
}

python3 - "$KERNEL_SOURCE" <<'PY'
from pathlib import Path
import re
import sys

root = Path(sys.argv[1])
function = re.compile(
    r"\b(?:static\s+)?[A-Za-z_][A-Za-z0-9_\s*]*\bkernelsu_init\s*"
    r"\([^;{}]*\)\s*\{",
)
registration = re.compile(
    r"\b(module_init|early_initcall|core_initcall|postcore_initcall|"
    r"arch_initcall|subsys_initcall|fs_initcall|rootfs_initcall|"
    r"device_initcall|late_initcall)\s*\(\s*kernelsu_init\s*\)",
)
string_or_char = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'')
comments = re.compile(r"/\*.*?\*/|//[^\n]*", re.DOTALL)
definitions = []
registrations = []

for path in sorted(root.rglob("*.c")):
    text = path.read_text(errors="replace")
    text = string_or_char.sub(" ", text)
    text = comments.sub("", text)
    if function.search(text):
        definitions.append(path)
    for match in registration.finditer(text):
        line = text.count("\n", 0, match.start()) + 1
        registrations.append((path, line, match.group(1)))

if not definitions:
    raise SystemExit("ERROR: Manager source does not define kernelsu_init")
if not registrations:
    raise SystemExit(
        "ERROR: Manager source does not register kernelsu_init with a built-in initcall"
    )

path, line, macro = registrations[0]
print(f"{path}:{line}: {macro}(kernelsu_init)")
PY
