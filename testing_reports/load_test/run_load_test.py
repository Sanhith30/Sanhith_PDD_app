"""Measure only a local health endpoint. No generated timings or cloud requests."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from time import perf_counter
import requests
import openpyxl


def sample(index):
    start = perf_counter()
    try:
        result = requests.get("http://127.0.0.1:5000/", timeout=5, allow_redirects=False)
        status = result.status_code
        success = status == 200 and result.json().get("status") == "healthy"
    except (requests.RequestException, ValueError, AttributeError):
        success, status = False, "Unavailable"
    return index, status, (perf_counter() - start) * 1000, success


def main():
    start = perf_counter()
    with ThreadPoolExecutor(max_workers=4) as pool:
        rows = list(pool.map(sample, range(1, 41)))
    elapsed = perf_counter() - start
    book = openpyxl.Workbook()
    sheet = book.active
    sheet.title = "Local health check"
    sheet.append(["Requests", "Successful", "Workers", "Elapsed seconds", "Requests per second"])
    passed = sum(r[3] for r in rows)
    sheet.append([len(rows), passed, 4, elapsed, len(rows) / elapsed])
    log = book.create_sheet("Requests")
    log.append(["Index", "HTTP status", "Latency ms", "Healthy"])
    for row in rows:
        log.append(row)
    book.save(Path(__file__).with_name("Local_Health_Benchmark.xlsx"))
    print(f"{passed}/{len(rows)} healthy responses in {elapsed:.3f}s")
    if passed != len(rows):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
