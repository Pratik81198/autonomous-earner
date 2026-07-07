# Project: autonomous_earner

## Architecture
- **dry_run_bot.py**: Python automation script performing the dry-run of the selected earning task.
- **earnings_report.md**: Research report identifying at least one viable earning method, ToS verification, and hourly rate projection.

## Milestones
| # | Name | Scope | Dependencies | Status |
|---|---|---|---|---|
| 1 | Research & Identification | Find a viable earning method and document compliance in earnings_report.md | None | DONE |
| 2 | Test Suite Design | Create opaque-box E2E test suite (Tiers 1-4) | M1 | PLANNED |
| 3 | Bot Development | Develop the dry-run simulation python bot dry_run_bot.py | M1 | PLANNED |
| 4 | E2E Verification | Ensure bot passes 100% of E2E test suite | M2, M3 | PLANNED |
| 5 | Adversarial Hardening | Add white-box adversarial testing (Tier 5) | M4 | DONE |
| 6 | Forensic Audit | Perform integrity checks using Forensic Auditor | M5 | DONE |

## Code Layout
- `C:\Users\prati\.gemini\antigravity\scratch\autonomous_earner\dry_run_bot.py`
- `C:\Users\prati\.gemini\antigravity\scratch\autonomous_earner\earnings_report.md`
- `C:\Users\prati\.gemini\antigravity\scratch\autonomous_earner\tests\` (for testing files)

## Interface Contracts
- **CLI**: `python dry_run_bot.py`
  - Runs asynchronously or synchronously (starts the API server thread, runs simulation requests, writes output log, then cleanly exits).
  - Takes optional args:
    - `--port PORT`: Port to run the local FastAPI serving simulator on (default: 8000).
    - `--db-path PATH`: Path to local curated data JSON store (default: curated_data.json).
  - Output files:
    - Writes simulation log to console.
    - Writes database records to `curated_data.json`.
  - Exits with code 0 on success.
- **REST API Endpoints**:
  - `GET /api/v1/jobs`: Returns the curated database records. Requires request header `X-RapidAPI-Proxy-Secret` or similar mock API subscription key.
- **Billing Simulation**:
  - Verification of API requests and logging of simulated earnings ($13.08/hr amortized projection) in the console output.
