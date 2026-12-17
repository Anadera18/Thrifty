# Thrifty QA Deliverables

This folder contains the fresh QA outputs from the 17 December 2026 run on the Thrifty devel branch.

## Summary

| Test level | Total | Passed | Failed | Pass rate |
|---|---:|---:|---:|---:|
| Appium UI automation | 29 | 29 | 0 | 100.0% |
| Flutter unit and widget tests | 51 | 51 | 0 | 100.0% |
| API contract tests | 29 | 29 | 0 | 100.0% |
| End-to-end journey | 10 | 10 | 0 | 100.0% |
| Black-box checklist | 24 | 24 | 0 | 100.0% |
| Automated total | 119 | 119 | 0 | 100.0% |

## Main files

- `Thrifty_Appium_Test_Report.docx` - full QA report in English, with Politeknik Negeri Malang cover, Appium, Flutter, API, E2E and black-box results, real terminal screenshots, emulator screenshots and script listings.
- `Thrifty_Blackbox_Test_Checklist.docx` - standalone 24 item black-box checklist with evidence screenshots.
- `Thrifty_QA_Demo_Script.md` and `.docx` - presentation and live demo runbook.
- `scripts/` - runnable Appium, Flutter, API, E2E and black-box verification scripts plus report builder and terminal capture helper.
- `evidence/` - fresh logs, JSON results, terminal window screenshots and emulator screenshots.

## Quick run

Start the emulator, Appium, Express backend and ML service first, then run:

```powershell
powershell -ExecutionPolicy Bypass -File Testing_QA\scripts\run_all.ps1 -CaptureTerminal
```

Rebuild the documents:

```powershell
python Testing_QA\scripts\build_report.py
```

The documents contain no em dash characters.
