"""Run isolated API checks, returning the actual test process exit status."""
from pathlib import Path
import subprocess
import sys


if __name__ == "__main__":
    root = next(p for p in Path(__file__).resolve().parents if (p / "backend/test_assessments.py").exists())
    sys.exit(subprocess.call([sys.executable, "-m", "unittest", "-v", "test_assessments"], cwd=root / "backend"))
