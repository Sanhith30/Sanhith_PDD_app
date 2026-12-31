from test_cases import run_mobile_suite
from report_generator import generate_report


def main():
    results = run_mobile_suite()
    generate_report(results, "Mobile_Smoke_Report.xlsx")
    for row in results:
        print(row["status"], row["description"])
    if not results or any(r["status"] != "PASS" for r in results):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
