"""Build the DuckDB warehouse with dbt: silver and gold from bronze.

Usage:
    uv run python -m pipeline.warehouse          # dbt build: run every model + every test
    uv run python -m pipeline.warehouse run      # any dbt command and args pass through

`dbt build` runs models and their tests in dependency order, and stops a
branch of the graph at the first failed test, so a broken silver table never
feeds gold.
"""

import os
import sys

from dbt.cli.main import dbtRunner

from pipeline.config import DATA_DIR

PROJECT_DIR = DATA_DIR.parent / "warehouse"


def main(args: list[str]) -> int:
    os.environ.setdefault("FITNESS_DATA_DIR", str(DATA_DIR))
    command = args or ["build"]
    result = dbtRunner().invoke(
        [*command, "--project-dir", str(PROJECT_DIR), "--profiles-dir", str(PROJECT_DIR)]
    )
    return 0 if result.success else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
