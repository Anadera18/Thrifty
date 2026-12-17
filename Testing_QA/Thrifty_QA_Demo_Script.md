# Thrifty QA Presentation and Demo Script
Politeknik Negeri Malang  |  Project Based Learning  |  Prepared for the Thrifty QA demonstration
Date: 17 December 2026  |  Duration: about 10 to 12 minutes  |  Language: English

## 1. Demo Objective
Show that the current Thrifty build passed Appium UI automation, Flutter unit and widget tests, API contract tests, cross-service end-to-end journey tests and the manual black-box checklist. All numbers below come from the fresh 17 December 2026 run.

## 2. Result Snapshot to Mention
- Appium UI automation: 29 of 29 cases passed (100%).
- Flutter unit and widget tests: 51 of 51 tests passed (100%) across 7 test files.
- API contract tests: 29 of 29 cases passed (100%).
- End-to-end journey tests: 10 of 10 steps passed (100%).
- Black-box checklist: 24 of 24 items passed (100%).
- All checks combined: 143 of 143 passed.

## 3. Pre-Demo Checklist
- Android emulator Thrifty_API34 is running and visible.
- Appium server is running at http://127.0.0.1:4723.
- Express backend is running at http://127.0.0.1:5000 and ML service at http://127.0.0.1:8001.
- The debug APK is installed on the emulator and frontend/supabase.env.json contains the live Supabase configuration.
- Open Testing_QA/Thrifty_Appium_Test_Report.docx and Testing_QA/Thrifty_Blackbox_Test_Checklist.docx as fallback evidence.
- If network is unavailable, show the saved terminal and emulator screenshots in Testing_QA/evidence instead of running live.

## 4. Suggested Presentation Flow

### 0:00 to 1:00  Opening
Introduce Thrifty as a location based secondhand fashion marketplace with AI condition grading. State that the QA run covered five levels and all passed. Keep the opening short and point to the Executive Summary table in the report.

### 1:00 to 2:30  Flutter Test Demonstration
Show the terminal screenshot in section 8 of the report or run the command live:
```powershell
cd frontend
flutter test
```
Talking points: 51 tests across 7 files, including new chat rules and password recovery suites; tests run without a device; final line shows All tests passed!

### 2:30 to 4:30  API Test Demonstration
Run the API suite in a terminal:
```powershell
node Testing_QA/scripts/api/run_api_tests.js
```
Talking points: 29 cases across Backend, ML, Auth, REST, RLS, Storage, Chat and Orders. Show green PASS lines for health checks, AI grading, auth rejection, RLS protection, storage upload and cleanup. Mention the real terminal screenshot and JSON result in section 9.

### 4:30 to 6:30  End-to-End Journey Demonstration
Run the E2E suite in a terminal:
```powershell
node Testing_QA/scripts/e2e/run_e2e_tests.js
```
Talking points: one journey across services from seller photo upload and AI grading to listing publication, buyer chat, QRIS order, seller and buyer confirmation, sold state and cleanup. 10 steps passed in about 7 seconds.

### 6:30 to 9:30  Appium and Application Demonstration
Show the live emulator or the Appium terminal screenshot in section 7. To run live:
```powershell
node Testing_QA/scripts/appium/run_appium_tests.js
```
Highlight these moments in the emulator or screenshots:
- Welcome carousel and login validation messages.
- Buyer home feed, search, Filter & Refine and product detail with AI grade.
- Add to cart, QRIS demo payment sheet and Order Confirmed screen.
- Chat with seller, Saved items, Notifications, Profile, Settings toggle and Help center.
- Seller home, gallery photo, AI Condition Review, pickup map confirmation and published listing in My listings.
- Session persistence after force-stop and relaunch.
Talking points: 29 / 29 (100%) cases, 44 fresh emulator screenshots, dedicated QA accounts, and automatic cleanup of QA listings and photos.

### 9:30 to 10:30  Black-Box Checklist Demonstration
Show Testing_QA/Thrifty_Blackbox_Test_Checklist.docx and optionally verify its evidence with:
```powershell
node Testing_QA/scripts/blackbox/build_blackbox_checklist.js
```
Talking points: 24 manual user-perspective checks, each linked to a fresh emulator screenshot and marked PASS.

### 10:30 to 11:00  Closing and Q&A
Summarize: 119 automated checks passed and 24 black-box checklist items passed, with zero failures. Note limitations: live Supabase network dependency, emulator testing only, and QRIS payment simulated in this build. Open the floor for questions.

## 5. Quick Command Reference
```powershell
powershell -ExecutionPolicy Bypass -File Testing_QA\scripts\run_all.ps1 -CaptureTerminal
node Testing_QA/scripts/api/run_api_tests.js
node Testing_QA/scripts/e2e/run_e2e_tests.js
node Testing_QA/scripts/blackbox/build_blackbox_checklist.js
node Testing_QA/scripts/appium/run_appium_tests.js
cd frontend && flutter test
python Testing_QA\scripts\build_report.py
```

## 6. Evidence and Fallback Files
- Main report: Testing_QA/Thrifty_Appium_Test_Report.docx
- Black-box checklist: Testing_QA/Thrifty_Blackbox_Test_Checklist.docx
- Terminal screenshots: Testing_QA/evidence/terminal/
- Emulator screenshots: Testing_QA/evidence/screenshots/appium/ and blackbox/
- Logs and JSON results: Testing_QA/evidence/logs/ and results/
- Test scripts: Testing_QA/scripts/

## 7. Anticipated Questions

### Why is the report file still named Thrifty_Appium_Test_Report.docx?
That path is the requested deliverable name. The content now covers all QA levels, not only Appium.

### What changed from the earlier report?
The latest devel branch was pulled, the live Supabase project was reachable so no mock service was used, new Flutter tests were included, an E2E suite and a black-box checklist were added, the cover uses the Politeknik Negeri Malang logo, and all counts and screenshots are from this run.

### Did testing modify production data?
Only dedicated QA accounts were used. QA listings and uploaded photos were removed by cleanup. Test order and chat rows remain under the QA accounts where delete access is not granted.
