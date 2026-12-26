import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


SCRIPT = Path(__file__).resolve().parents[1] / "compare_build_timing.py"


class BuildTimingTests(unittest.TestCase):
    def test_compares_shared_stages_and_reports_new_stages(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            temp = Path(temp_dir)
            current = temp / "current.tsv"
            baseline = temp / "baseline.tsv"
            current.write_text("compile\t90\npackage\t12\nnew stage\t3\n")
            baseline.write_text("compile\t100\npackage\t10\nold stage\t6\n")

            result = subprocess.run(
                [sys.executable, str(SCRIPT), str(current), str(baseline)],
                check=True,
                capture_output=True,
                text=True,
            )

        self.assertIn("| compile | 100 | 90 | -10 | -10.0% |", result.stdout)
        self.assertIn("Stages only in current: new stage", result.stdout)
        self.assertIn("Stages only in baseline: old stage", result.stdout)

    def test_aggregates_repeated_stage_names(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            current = Path(temp_dir) / "current.tsv"
            baseline = Path(temp_dir) / "baseline.tsv"
            current.write_text("compile\t90\ncompile\t80\n")
            baseline.write_text("compile\t100\n")

            result = subprocess.run(
                [sys.executable, str(SCRIPT), str(current), str(baseline)],
                check=True,
                capture_output=True,
                text=True,
            )

        self.assertIn("| compile | 100 | 170 | +70 | +70.0% |", result.stdout)


if __name__ == "__main__":
    unittest.main()
