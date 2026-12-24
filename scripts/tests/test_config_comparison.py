#!/usr/bin/env python3
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
COMPARATOR = ROOT / "scripts/compare_kernel_configs.py"
REQUIRED = """\
CONFIG_ZRAM=y
CONFIG_ZSMALLOC=y
CONFIG_ZRAM_WRITEBACK=y
"""


class ConfigComparisonTest(unittest.TestCase):
    def write_artifact(self, root, version, config, manager="next"):
        manager_dir = (
            root / f"MAJESTY-CONFIG-INPUT-{version}-{manager}" / version / manager
        )
        manager_dir.mkdir(parents=True)
        (manager_dir / "kernel.config").write_text(REQUIRED + config)
        (manager_dir / "config-report.txt").write_text(f"Source: {version}\n")

    def test_builds_comparison_archive_with_differences(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            artifacts = root / "artifacts"
            self.write_artifact(
                artifacts,
                "6.6.89",
                "CONFIG_SHARED=y\nCONFIG_OLD_ONLY=y\nCONFIG_MODE=y\n",
            )
            self.write_artifact(
                artifacts,
                "6.6.127",
                "CONFIG_SHARED=y\n# CONFIG_MODE is not set\nCONFIG_NEW_ONLY=m\n",
            )
            for version in ("6.6.89", "6.6.127"):
                self.write_artifact(artifacts, version, "CONFIG_VARIANT=y\n", "finasu")
            output = root / "output"
            subprocess.run(
                [sys.executable, str(COMPARATOR), str(artifacts), str(output)],
                check=True,
                capture_output=True,
                text=True,
            )

            archive = output / "MAJESTY-CONFIG-AUDIT.zip"
            self.assertTrue(archive.is_file())
            with zipfile.ZipFile(archive) as config_zip:
                names = set(config_zip.namelist())
                self.assertIn("6.6.89/next/kernel.config", names)
                self.assertIn("6.6.127/next/config-report.txt", names)
                self.assertIn("6.6.89/finasu/kernel.config", names)
                self.assertIn("6.6.127/finasu/config-report.txt", names)
                diff = config_zip.read(
                    "comparison/cross-version-diff.txt"
                ).decode()
                summary = config_zip.read("comparison/summary.txt").decode()
            self.assertIn("CONFIG_OLD_ONLY: 6.6.89=built-in (y); 6.6.127=unavailable", diff)
            self.assertIn("CONFIG_NEW_ONLY: 6.6.89=unavailable; 6.6.127=module (m)", diff)
            self.assertIn("CONFIG_MODE: 6.6.89=built-in (y); 6.6.127=disabled (n)", diff)
            self.assertIn("CONFIG_ZRAM: 6.6.89=built-in (y); 6.6.127=built-in (y)", diff)
            self.assertIn("every difference is surfaced for review", summary)

    def test_rejects_module_mode_zram(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            artifacts = root / "artifacts"
            self.write_artifact(
                artifacts,
                "6.6.89",
                "CONFIG_ZRAM=m\nCONFIG_SHARED=y\n",
            )
            self.write_artifact(artifacts, "6.6.127", "CONFIG_SHARED=y\n")
            result = subprocess.run(
                [sys.executable, str(COMPARATOR), str(artifacts), str(root / "output")],
                capture_output=True,
                text=True,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("CONFIG_ZRAM=m, expected y", result.stderr)


if __name__ == "__main__":
    unittest.main()
