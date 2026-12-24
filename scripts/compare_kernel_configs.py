#!/usr/bin/env python3
import re
import shutil
import sys
import zipfile
from pathlib import Path


VERSIONS = ("6.6.89", "6.6.127")
REQUIRED_ZRAM = ("ZRAM", "ZSMALLOC", "ZRAM_WRITEBACK")
SYMBOL_RE = re.compile(r"^CONFIG_([A-Z0-9_]+)=(.*)$")
DISABLED_RE = re.compile(r"^# CONFIG_([A-Z0-9_]+) is not set$")


def fail(message):
    raise SystemExit(f"ERROR: {message}")


def read_config(path):
    config = {}
    for line in path.read_text().splitlines():
        match = SYMBOL_RE.match(line)
        if match:
            config[match.group(1)] = match.group(2)
            continue
        match = DISABLED_RE.match(line)
        if match:
            config[match.group(1)] = "n"
    return config


def describe(value):
    if value is None:
        return "unavailable"
    if value == "y":
        return "built-in (y)"
    if value == "m":
        return "module (m)"
    if value == "n":
        return "disabled (n)"
    return value


def stage_configs(input_root, output_root):
    staged = {}
    for config_path in input_root.rglob("kernel.config"):
        version_dir = config_path.parent.parent
        version = version_dir.name
        manager = config_path.parent.name
        if version not in VERSIONS or not manager:
            fail(f"Unexpected staged config path: {config_path}")
        report_path = config_path.parent / "config-report.txt"
        if not report_path.is_file():
            fail(f"Missing config report next to {config_path}")
        key = (version, manager)
        if key in staged:
            fail(f"Duplicate config for {version}/{manager}")
        config = read_config(config_path)
        for symbol in REQUIRED_ZRAM:
            if config.get(symbol) != "y":
                fail(
                    f"{version}/{manager} has CONFIG_{symbol}="
                    f"{config.get(symbol, 'unavailable')}, expected y"
                )
        destination = output_root / version / manager
        destination.mkdir(parents=True, exist_ok=True)
        shutil.copy2(config_path, destination / "kernel.config")
        shutil.copy2(report_path, destination / "config-report.txt")
        staged[key] = config

    if not staged:
        fail(f"No staged kernel.config files under {input_root}")

    managers_by_version = {
        version: {manager for found_version, manager in staged if found_version == version}
        for version in VERSIONS
    }
    if managers_by_version[VERSIONS[0]] != managers_by_version[VERSIONS[1]]:
        fail(
            "Root-manager selections differ between targets: "
            f"{VERSIONS[0]}={sorted(managers_by_version[VERSIONS[0]])}, "
            f"{VERSIONS[1]}={sorted(managers_by_version[VERSIONS[1]])}"
        )
    return staged, managers_by_version[VERSIONS[0]]


def generate_reports(output_root, staged, managers):
    comparison_dir = output_root / "comparison"
    comparison_dir.mkdir(parents=True, exist_ok=True)
    diff_lines = []
    summary_lines = [
        "MAJESTY cross-version kernel configuration audit",
        "================================================",
        f"Targets: {VERSIONS[0]} and {VERSIONS[1]}",
        f"Matching root-manager variants: {', '.join(sorted(managers))}",
        "",
        "Required ZRAM settings (must be built-in in both configs):",
    ]
    for manager in sorted(managers):
        summary_lines.append(f"  {manager}:")
        for version in VERSIONS:
            config = staged[(version, manager)]
            values = ", ".join(f"CONFIG_{symbol}={config[symbol]}" for symbol in REQUIRED_ZRAM)
            summary_lines.append(f"    {version}: {values}")

    summary_lines.extend(
        [
            "",
            "Configuration differences:",
            "All differing symbols are listed in cross-version-diff.txt. No difference "
            "allowlist is applied, so every difference is surfaced for review.",
            "",
        ]
    )

    for manager in sorted(managers):
        older = staged[(VERSIONS[0], manager)]
        newer = staged[(VERSIONS[1], manager)]
        changed = [
            symbol for symbol in sorted(older.keys() | newer.keys())
            if older.get(symbol) != newer.get(symbol)
        ]
        zram_changed = [
            symbol for symbol in changed
            if symbol.startswith("ZRAM") or symbol.startswith("ZSMALLOC")
        ]
        only_older = [symbol for symbol in changed if symbol not in newer]
        only_newer = [symbol for symbol in changed if symbol not in older]
        summary_lines.extend(
            [
                f"{manager}: {len(changed)} differing symbols; "
                f"{len(only_older)} unavailable only in {VERSIONS[1]}; "
                f"{len(only_newer)} unavailable only in {VERSIONS[0]}; "
                f"{len(zram_changed)} ZRAM-related differences.",
            ]
        )
        diff_lines.extend(
            [
                f"Root manager: {manager}",
                f"{VERSIONS[0]} symbols: {len(older)}",
                f"{VERSIONS[1]} symbols: {len(newer)}",
                f"Differing symbols: {len(changed)}",
                "",
            ]
        )
        if not changed:
            diff_lines.append("No configuration differences.\n")
        for symbol in changed:
            diff_lines.append(
                f"CONFIG_{symbol}: {VERSIONS[0]}={describe(older.get(symbol))}; "
                f"{VERSIONS[1]}={describe(newer.get(symbol))}"
            )
        diff_lines.extend(["", "ZRAM-related settings:", ""])
        zram_symbols = sorted(
            symbol for symbol in older.keys() | newer.keys()
            if symbol.startswith("ZRAM") or symbol.startswith("ZSMALLOC")
        )
        for symbol in zram_symbols:
            diff_lines.append(
                f"CONFIG_{symbol}: {VERSIONS[0]}={describe(older.get(symbol))}; "
                f"{VERSIONS[1]}={describe(newer.get(symbol))}"
            )
        diff_lines.append("")

    (comparison_dir / "cross-version-diff.txt").write_text("\n".join(diff_lines))
    (comparison_dir / "summary.txt").write_text("\n".join(summary_lines) + "\n")


def main():
    if len(sys.argv) != 3:
        fail("Usage: compare_kernel_configs.py <downloaded-artifacts-dir> <output-dir>")
    input_root = Path(sys.argv[1]).resolve()
    output_root = Path(sys.argv[2]).resolve()
    if not input_root.is_dir():
        fail(f"Input directory does not exist: {input_root}")
    if output_root.exists() and any(output_root.iterdir()):
        fail(f"Output directory must be empty: {output_root}")
    output_root.mkdir(parents=True, exist_ok=True)

    staged, managers = stage_configs(input_root, output_root)
    generate_reports(output_root, staged, managers)
    archive_path = output_root / "MAJESTY-CONFIG-AUDIT.zip"
    with zipfile.ZipFile(archive_path, "w", zipfile.ZIP_DEFLATED) as archive:
        for path in sorted(output_root.rglob("*")):
            if path.is_file() and path != archive_path:
                archive.write(path, path.relative_to(output_root))
    print(f"Configuration comparison archive: {archive_path}")


if __name__ == "__main__":
    main()
