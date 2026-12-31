"""Recompute the descriptive table for the supplied simulated cases."""
from pathlib import Path
import csv
from statistics import mean
from scipy.stats import ttest_ind


def main():
    with Path(__file__).with_name("comparison_data.csv").open(encoding="utf-8-sig") as data:
        rows = list(csv.DictReader(data))
    for metric in list(rows[0])[2:]:
        a, b = [[float(r[metric]) for r in rows if r["Platform"] == platform]
                for platform in ("Android", "Web")]
        p = ttest_ind(a, b, equal_var=True, alternative="two-sided").pvalue
        print(f"| {metric} | {mean(a):g} | {mean(b):g} | {p:.4g} |")


if __name__ == "__main__":
    main()
