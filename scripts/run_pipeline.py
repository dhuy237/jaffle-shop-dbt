"""Run everything from an empty warehouse and save each output in outputs/.

    python scripts/run_pipeline.py    # with the virtual environment active
"""
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUTPUTS = ROOT / "outputs"

DBT = ["dbt", "--no-use-colors"]
PYTHON = [sys.executable]

# Unit tests check the code, not the data, so they run once in their own step
BUILD = [*DBT, "build", "--exclude-resource-type", "unit_test"]

STEPS = [
    # Finance's file covers 10 to 16 Apr. Batch 1 ends on 13 Apr, so the Finance tests cannot pass yet.
    ("1_build_after_batch_1.txt", [
        [*PYTHON, "scripts/load_raw.py", "--batch", "1"],
        [*BUILD, "--exclude", "tag:finance_check"],
    ]),
    ("2_build_after_batch_2.txt", [
        [*PYTHON, "scripts/load_raw.py", "--batch", "2"],
        BUILD,
        [*DBT, "test", "--select", "test_type:unit"],
    ]),
    ("3_results.txt", [
        [*PYTHON, "scripts/show_results.py"],
    ]),
    ("4_full_refresh_comparison.txt", [
        [*PYTHON, "scripts/compare_full_refresh.py", "save"],
        [*BUILD, "--full-refresh"],
        [*PYTHON, "scripts/compare_full_refresh.py", "compare"],
    ]),
]


def main():
    env = os.environ.copy()
    env.setdefault("PII_HASH_SALT", "local-dev-only")
    env["PYTHONUTF8"] = "1"
    OUTPUTS.mkdir(exist_ok=True)

    for file_name, commands in STEPS:
        with open(OUTPUTS / file_name, "w", encoding="utf-8") as output:
            for command in commands:
                shown = " ".join(command).replace(sys.executable, "python").replace(" --no-use-colors", "")
                print(f"$ {shown}")
                result = subprocess.run(
                    command, cwd=ROOT, env=env, text=True, encoding="utf-8",
                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                )
                output.write(f"$ {shown}\n{result.stdout}\n")
                if result.returncode != 0:
                    print(result.stdout)
                    raise SystemExit(f"Failed. See outputs/{file_name}")
        print(f"  saved outputs/{file_name}")


if __name__ == "__main__":
    main()
