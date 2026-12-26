#!/usr/bin/env python3
import sys
from pathlib import Path


def fail(message):
    raise SystemExit(f"ERROR: {message}")


def read_stages(path):
    stages = {}
    for line_number, line in enumerate(path.read_text().splitlines(), start=1):
        fields = line.split("\t")
        if len(fields) != 2 or not fields[1].isdigit():
            fail(f"Invalid timing record at {path}:{line_number}")
        name, duration = fields
        stages[name] = stages.get(name, 0) + int(duration)
    if not stages:
        fail(f"No stage timings found in {path}")
    return stages


def main():
    if len(sys.argv) != 3:
        fail("Usage: compare_build_timing.py <current.tsv> <baseline.tsv>")
    current_path, baseline_path = map(Path, sys.argv[1:])
    current = read_stages(current_path)
    baseline = read_stages(baseline_path)
    shared = sorted(current.keys() & baseline.keys())

    print("## Previous full-build timing comparison")
    print()
    print("Same kernel target and root-manager variant; source/config/cache states may differ.")
    print("Interpret elapsed and stage deltas together with the recorded cache state.")
    print()
    print("| Stage | Baseline (s) | Current (s) | Change (s) | Change (%) |")
    print("| --- | ---: | ---: | ---: | ---: |")
    for name in shared:
        old = baseline[name]
        new = current[name]
        delta = new - old
        percent = "n/a" if old == 0 else f"{delta * 100 / old:+.1f}%"
        print(f"| {name} | {old} | {new} | {delta:+d} | {percent} |")

    unmatched_current = sorted(current.keys() - baseline.keys())
    unmatched_baseline = sorted(baseline.keys() - current.keys())
    if unmatched_current or unmatched_baseline:
        print()
        if unmatched_current:
            print(f"Stages only in current: {', '.join(unmatched_current)}")
        if unmatched_baseline:
            print(f"Stages only in baseline: {', '.join(unmatched_baseline)}")


if __name__ == "__main__":
    main()
