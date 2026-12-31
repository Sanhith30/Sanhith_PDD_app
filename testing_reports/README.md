# Test evidence

All original workbooks, CSV reports and narrative security reports in this tree and the two top-level Appium folders are historical simulations or planning examples. Do not cite their pass totals, timings or security claims as observed results.

- Run `python backend/run_functionality_tests.py` at the project root for isolated API tests.
- Run `flutter test` inside frontend for widget and client checks.
- Each UI runner runs one real startup check and requires its configured browser or device. Running it produces a distinct smoke report.
- The load runner measures 40 health requests with four workers against a server already running on loopback port 5000. It does not measure AI throughput.
- Scenario generators now export plans marked NOT RUN. They do not rewrite test code or overwrite old spreadsheets.
