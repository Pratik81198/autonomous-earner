# End-to-End Test Suite Specification & Infrastructure Design

This document details the comprehensive End-to-End (E2E) test suite design for the `autonomous_earner` project. It is compiled from the test suite specifications designed by Explorer 1, Explorer 2, and Explorer 3. 

The test suite covers the five core features of the dry-run automation bot across a 4-tier testing hierarchy, totaling **77 distinct test cases**. It also details the Mock/Stub Environment setup required for executing these tests offline, ensuring compliance with the project's network and budget restrictions.

---

## 1. Core Features & System Architecture

The dry-run automation bot (`dry_run_bot.py`) simulates a complete data curation, publication, and monetization cycle. It is structured into five distinct simulated subsystems:

1.  **F1: Ingestion & Robots.txt Compliance**: Crawls public RSS/HTML feeds, programmatically checks and obeys `/robots.txt` directives via Python's `urllib.robotparser`, honors `Disallow` rules, and respects `Crawl-delay` wait times.
2.  **F2: Parsing & Data Curation**: Cleans raw HTML/XML feeds, strips active script and style tags, normalizes timestamps into ISO-8601 UTC format, filters out duplicate records, and structures records into the output schema.
3.  **F3: Local DB Storage**: Persists curated records into a local JSON store (path customizable via `--db-path`, default: `curated_data.json`), ensuring file lock safety and schema validation.
4.  **F4: FastAPI Serving**: Hosts a local REST API server (port customizable via `--port`, default: `8000`) that exposes `GET /api/v1/jobs` to serve curated database records to authenticated clients, releasing sockets cleanly on shutdown.
5.  **F5: RapidAPI Billing & Earnings Simulation**: Simulates the gateway proxy layer. Enforces header authentication (`X-RapidAPI-Proxy-Secret`), tracks client request quotas across billing tiers (Basic: 100 req/mo, Pro: 5,000 req/mo, Ultra: 50,000 req/mo), blocks over-quota clients (429 Too Many Requests), and logs simulated earnings metrics based on the $13.08/hour amortized projection.

---

## 2. Mock/Stub Environment Setup

To execute the test suite in a sealed, offline, and zero-budget environment, the testing framework (built using `pytest`) must provision the following stubs and mocks:

### A. Scraper Target Stub (Local HTTP Server)
To mock scraping targets without external network requests:
*   **Implementation**: A background `http.server.HTTPServer` thread (or a library like `respx` / `responses` patching `httpx`/`requests` calls) that returns predefined XML/HTML feeds and a dynamic `/robots.txt` file based on test parameters.
*   **Example conftest.py Fixture**:
    ```python
    import pytest
    import http.server
    import threading

    class MockTargetHandler(http.server.BaseHTTPRequestHandler):
        def log_message(self, format, *args):
            pass  # Suppress console log spam
        def do_GET(self):
            if self.path == "/robots.txt":
                self.send_response(200)
                self.send_header("Content-Type", "text/plain")
                self.end_headers()
                # Dynamically serve rules based on query parameters or global state
                self.wfile.write(b"User-agent: *\nDisallow: /private\nCrawl-delay: 2")
            elif self.path == "/feed.xml":
                self.send_response(200)
                self.send_header("Content-Type", "application/xml")
                self.end_headers()
                self.wfile.write(b"<rss><channel><item><title>Mock Job</title><link>http://mock.com/1</link><pubDate>Sun, 05 Jul 2026 12:00:00 GMT</pubDate></item></channel></rss>")
            else:
                self.send_response(404)
                self.end_headers()

    @pytest.fixture(scope="session")
    def mock_target_server():
        server = http.server.HTTPServer(("127.0.0.1", 0), MockTargetHandler)
        port = server.server_port
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        yield f"http://127.0.0.1:{port}"
        server.shutdown()
    ```

### B. Isolated JSON Storage (Temp Database)
To prevent tests from mutating production or default database files:
*   **Implementation**: Utilize `pytest`'s built-in `tmp_path` fixture to dynamically create a temporary directory and database path for each test case.
*   **Example conftest.py Fixture**:
    ```python
    @pytest.fixture
    def temp_db(tmp_path):
        db_file = tmp_path / "test_curated_data.json"
        db_file.write_text("[]", encoding="utf-8")
        return str(db_file)
    ```

### C. API Serving TestClient
To call the FastAPI endpoints without binding real TCP sockets on every test case:
*   **Implementation**: Use `fastapi.testclient.TestClient` which leverages Starlette to run requests in-process.
*   **Example conftest.py Fixture**:
    ```python
    from fastapi.testclient import TestClient
    from dry_run_bot import app  # Assuming app is the FastAPI instance

    @pytest.fixture
    def api_client():
        return TestClient(app)
    ```

### D. Time & Clock Mocking Utility
To test rate-limiting resets, monthly billing cycles, and crawl delays without real-time waiting:
*   **Implementation**: Use `unittest.mock.patch` to patch `time.time` and `time.sleep` or use the `freezegun` library to freeze/advance time.
*   **Example conftest.py Fixture**:
    ```python
    from unittest.mock import patch

    @pytest.fixture
    def fast_clock():
        with patch("time.sleep") as mock_sleep, patch("time.time") as mock_time:
            mock_time.return_value = 1783252800.0  # Safe epoch timestamp (July 2026)
            yield {"sleep": mock_sleep, "time": mock_time}
    ```

---

## 3. The 4-Tier Test Case Design

### Tier 1: Feature Coverage (26 Cases)
This tier covers nominal pathways and core logic for each of the five identified features, ensuring that normal operations perform successfully.

| Test ID | Core Feature | Test Name | Input / Trigger | Expected Outcome | Verification Method (Mock/Stub) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **T1-ING-01** | Ingestion & Robots | Fetch Valid RSS | Request to mock RSS feed. | Scraper fetches feed, returns HTTP 200, and parses elements. | Stub `/feed.xml` to return valid XML; assert scraper parses 5 jobs. |
| **T1-ING-02** | Ingestion & Robots | Robots.txt Allow All | Path checking on `/jobs` with permissive robots.txt. | Scraper allows request, scrapes target page. | Mock `/robots.txt` with `Allow: /`; verify scraper executes GET to target. |
| **T1-ING-03** | Ingestion & Robots | Robots.txt Disallow Path| Path checking on `/private` with restrictive robots.txt. | Scraper blocks request, logs warning, skips ingestion. | Mock `/robots.txt` with `Disallow: /private`; verify target GET is skipped. |
| **T1-ING-04** | Ingestion & Robots | Respect Crawl-delay | Scraper initiates 2 consecutive requests. | Scraper waits at least `Crawl-delay` seconds between requests. | Mock `/robots.txt` with `Crawl-delay: 2`; assert time delta between GETs >= 2s. |
| **T1-ING-05** | Ingestion & Robots | Missing Robots.txt (404)| Path checking when robots.txt is missing. | Bot treats all paths as crawlable, proceeds with ingestion. | Mock server returns HTTP 404 for `/robots.txt`; verify scraper fetches feed. |
| **T1-ING-06** | Ingestion & Robots | User-Agent Matching | Scraper sends request with custom UA. | Robots.txt applies rules specific to `AutonomousEarnerBot`. | Mock `/robots.txt` with UA specific disallow; check incoming request headers. |
| **T1-PAR-01** | Parsing & Curation | Field Extraction Schema | Raw XML/HTML job feed is processed. | Output records contain: `id`, `title`, `source`, `timestamp`, `data_payload`. | Verify keys `id`, `title`, `source`, `timestamp`, `data_payload` exist in DB dict. |
| **T1-PAR-02** | Parsing & Curation | Date Normalization | Dates in formats: "Sun, 05 Jul 2026", "2026/07/05". | Dates normalized to ISO-8601 UTC string (`YYYY-MM-DDTHH:MM:SSZ`). | Parse variable dates; assert output matches ISO-8601 UTC regex. |
| **T1-PAR-03** | Parsing & Curation | Record Deduplication | Feed contains 2 items with identical IDs. | Duplicate item is discarded; database gets 1 unique record. | Feed parser input has duplicate IDs; assert output list length is 1. |
| **T1-PAR-04** | Parsing & Curation | HTML Tag Stripping | Input text contains HTML markup. | Unsafe/active HTML tags are stripped from description. | Input: `<div><b>Python Dev</b></div>`; assert output is `"Python Dev"`. |
| **T1-PAR-05** | Parsing & Curation | Missing Optional Fields | Ingest record lacking optional description field. | Parser inserts default fallback value (e.g. `""`). | Parse item with missing fields; assert field in output is empty string. |
| **T1-DB-01** | Local DB Storage | Database File Creation | Start bot; `curated_data.json` is missing. | Database file is created containing empty JSON list `[]`. | Run bot with missing database file; assert `os.path.exists` is true. |
| **T1-DB-02** | Local DB Storage | Data Append Persistence | Database has 2 jobs; scraper curates 1 new. | Database file contains exactly 3 jobs (appended). | Seed DB with 2 records; run write; parse output JSON; verify size is 3. |
| **T1-DB-03** | Local DB Storage | Upsert Logic | Write record with existing ID but newer details. | Record is updated on disk instead of creating a duplicate. | Write record ID=1; write updated ID=1; check DB length is 1, fields updated. |
| **T1-DB-04** | Local DB Storage | Custom CLI DB Path | Launch bot with `--db-path custom.json`. | Records written to custom file; default file is untouched. | Run CLI with `--db-path`; verify file creation at custom path. |
| **T1-DB-05** | Local DB Storage | Storage Load on Startup | Pre-seed DB with 3 records; start bot. | Bot loads the 3 records successfully into active cache. | Verify bot cache or DB reader loads exactly the pre-seeded records. |
| **T1-SRV-01** | FastAPI Serving | Local Server Startup | Start bot with default port. | HTTP GET to `http://localhost:8000/` returns status 200. | Client sends request to port 8000; receives successful response. |
| **T1-SRV-02** | FastAPI Serving | GET /api/v1/jobs Serving | DB has 3 jobs; valid GET request sent. | Returns HTTP 200 and a JSON list matching the 3 database records. | Query endpoint with proxy secret; verify list matches database file. |
| **T1-SRV-03** | FastAPI Serving | Custom CLI Port | Start bot with `--port 9000`. | FastAPI server listens on port 9000; port 8000 is free. | Query port 9000 (200 OK); query port 8000 (ConnectionRefused). |
| **T1-SRV-04** | FastAPI Serving | Clean Server Shutdown | Send SIGINT to active server process. | Server thread stops and releases socket immediately. | Send interrupt signal; verify TCP port is free for immediate re-binding. |
| **T1-SRV-05** | FastAPI Serving | CORS Headers Verification| Send OPTIONS request to `/api/v1/jobs`. | Response contains `Access-Control-Allow-Origin: *`. | Inspect headers of OPTIONS response; assert CORS headers are present. |
| **T1-BIL-01** | Billing & Simulation | Proxy Header Validation | GET `/api/v1/jobs` with valid key. | Endpoint validates header, returns 200 OK. | Request contains `X-RapidAPI-Proxy-Secret: valid_secret`; assert status 200. |
| **T1-BIL-02** | Billing & Simulation | Unauthorized Rejection | GET `/api/v1/jobs` with no/bad key. | Returns HTTP 401 Unauthorized or 403 Forbidden. | Send request without key header; assert response status is 401/403. |
| **T1-BIL-03** | Billing & Simulation | Subscriber Plan ID | Request made with headers for "Pro" plan. | Request identified in logs as Pro tier subscription. | Verify console logs contain "Pro Tier subscription identified". |
| **T1-BIL-04** | Billing & Simulation | Earnings Log Output | Bot runs simulation requests. | Console logs print: `[Simulated Earnings] Projected Rate: $13.08/hr`. | Capture console stdout; assert it matches exact projection log regex. |
| **T1-BIL-05** | Billing & Simulation | Commission Deduction | Bot processes billing simulation statistics. | Logs show 20% RapidAPI commission deduction from gross. | Verify logs show gross revenue $79.00/mo and net revenue $63.20/mo. |

---

### Tier 2: Boundary & Corner Cases (30 Cases)
This tier tests limits, input validation, corruption recovery, and error pathways to ensure the bot behaves predictably under stress or unexpected conditions.

| Test ID | Core Feature | Test Name | Input / Trigger | Expected Outcome | Verification Method (Mock/Stub) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **T2-ING-01** | Ingestion & Robots | Contradictory Robots.txt | Specific allow overrides general disallow. | Bot accesses the allowed path for its specific agent. | Mock robots.txt with wildcard disallow and specific agent allow; verify fetch. |
| **T2-ING-02** | Ingestion & Robots | Extreme Crawl-Delay | Robots.txt defines `Crawl-delay: 60`. | Bot caps delay at 5s or logs warning and defers host. | Set large crawl-delay; verify execution does not hang; check log warnings. |
| **T2-ING-03** | Ingestion & Robots | Malformed Robots.txt | Target server serves broken syntax text. | Parser handles syntax safely, falls back to permissive. | Mock robots.txt with garbage binary; assert scraper proceeds. |
| **T2-ING-04** | Ingestion & Robots | Scrape Request Timeout | Target site does not respond for 10s. | Connection times out at 5s limit, logs error, continues. | Delay server response; verify scraper fails at timeout threshold. |
| **T2-ING-05** | Ingestion & Robots | Robots.txt HTTP 500 | Target `/robots.txt` returns HTTP 500. | Bot applies conservative default rules (allow or disallow).| Mock 500 for robots.txt; verify bot logs fallback action and continues. |
| **T2-ING-06** | Ingestion & Robots | Target HTTP 503 Retries | Target returns 503 temporary error. | Bot retries and performs backoff before skipping feed. | Mock 503 twice, then 200; verify bot fetches feed on third try. |
| **T2-ING-07** | Ingestion & Robots | Robots.txt Redirect Loop | Robots.txt redirect loop: 301 -> 301 -> 301. | Bot halts request after 3 hops, defaults to safe disallow.| Mock circular redirect; verify scraper stops requesting robots.txt. |
| **T2-PAR-01** | Parsing & Curation | Unicode & Emojis | Feed contains: `🚀 Python Developer “Remote”`.| Unicode and emojis are preserved in DB as valid UTF-8. | Pass emoji strings; write to DB; read back; assert characters match exactly. |
| **T2-PAR-02** | Parsing & Curation | Duplicate ID Upsert | Ingest record with existing ID but newer date. | Record is updated on disk reflecting newer details. | Seed DB; scrape duplicate ID with newer timestamp; check DB values. |
| **T2-PAR-03** | Parsing & Curation | Out-of-Bounds Dates | Date is "yesterday", "unknown", or year 2090. | Normalizer falls back to current UTC system time. | Feed pubDate is malformed; verify DB timestamp matches current day. |
| **T2-PAR-04** | Parsing & Curation | Payload Length Overflow | Job description contains 10MB of text. | Description truncated to safe limit (50KB) or skipped safely. | Pass massive description; assert database record does not cause OOM. |
| **T2-PAR-05** | Parsing & Curation | Script & CSS Injection | Description has `<script>alert(1)</script>`. | Active script and style tags are stripped from output. | Pass HTML script and style tags; verify output text contains no `<script>`. |
| **T2-PAR-06** | Parsing & Curation | Zero Valid Items Ingested | Feed page is blank or has 0 items. | Parser returns empty list; database is not modified. | Scrape empty page; verify parser logs warning and database is unaffected. |
| **T2-DB-01** | Local DB Storage | Write Permission Denied | DB directory permissions are read-only. | Bot logs error, runs in-memory or exits gracefully (code 1).| Mock `open` to raise PermissionError; verify console output and exit code. |
| **T2-DB-02** | Local DB Storage | Disk Space Exhaustion | Mock disk-full OSError during write. | Write aborted, original database file remains uncorrupted. | Mock `write` to raise OSError(28); verify existing DB is unchanged. |
| **T2-DB-03** | Local DB Storage | Empty/Zero-byte DB file | Database file exists but contains 0 bytes. | Bot parses file as empty list `[]` instead of crashing. | Truncate database file to 0 bytes; start bot; verify API returns 200. |
| **T2-DB-04** | Local DB Storage | Corrupt JSON Recovery | Database file contains malformed/junk text. | Bot backs up bad file to `.bak` and initializes clean DB. | Write garbage to DB file; start bot; verify `.bak` file and clean DB. |
| **T2-DB-05** | Local DB Storage | High-Volume Serialization | Write 10,000 job records to DB at once. | DB serializes successfully, memory usage remains stable. | Execute high-volume write; verify file parses successfully with `json.loads`. |
| **T2-SRV-01** | FastAPI Serving | Port Already Bound | Port 8000 is occupied by another service. | Bot logs bind failure and exits gracefully code 1. | Bind port 8000 first; start bot; check console for port error, exit code 1. |
| **T2-SRV-02** | FastAPI Serving | SQL Injection Mock | Query: `?limit=5;DROP+TABLE` or `' OR 1=1`. | Server validates or sanitizes parameter, returns 422/200. | Query endpoint with sql injection parameters; verify safety. |
| **T2-SRV-03** | FastAPI Serving | Client Aborted Connection| Client socket closes mid-payload transfer. | Server releases resources cleanly without thread hang/crash. | Terminate connection early during large response; check log stability. |
| **T2-SRV-04** | FastAPI Serving | Large Request Headers | Request headers exceed 8KB (or 64KB). | Server rejects with 431 Request Header Fields Too Large. | Send request with massive headers; verify HTTP 431 response. |
| **T2-SRV-05** | FastAPI Serving | Invalid HTTP Method | Client sends POST/PUT/DELETE request. | Returns HTTP 405 Method Not Allowed. | Send POST request to `/api/v1/jobs`; assert response is 405. |
| **T2-SRV-06** | FastAPI Serving | High Concurrency Load | Send 50 concurrent requests. | All requests resolved successfully without dropping connections.| Run parallel client requests; assert all return 200 OK. |
| **T2-BIL-01** | Billing & Simulation | Exact Rate Limit Boundary | Basic user makes 100th and 101st request. | 100th returns HTTP 200; 101st returns HTTP 429. | Mock request count = 99; send 2 requests; assert 200 then 429. |
| **T2-BIL-02** | Billing & Simulation | Case-Insensitive Headers | Key passed as `x-rapidapi-proxy-secret`. | Request succeeds; headers are validated case-insensitively. | Send request with lowercase header key; assert status 200. |
| **T2-BIL-03** | Billing & Simulation | Multi-User Segregation | User A (Basic) hits 429; User B (Pro) starts. | User A blocked (429); User B succeeds (200 OK). | Verify User B request succeeds while User A is rate-limited. |
| **T2-BIL-04** | Billing & Simulation | Negative/Malformed Metrics| Input negative subscription counts to bot config. | Input rejected, falls back to standard simulation config. | Pass negative configs; verify bot defaults to standard pricing model. |
| **T2-BIL-05** | Billing & Simulation | Quota Monthly Reset | User hits 429; mock time advanced 31 days. | Quota resets; subsequent requests return 200 OK. | Mock time advanced 31 days; assert rate-limited user request succeeds. |
| **T2-BIL-06** | Billing & Simulation | Microsecond Runtime Math | Execution time elapsed is 1 microsecond. | Amortized calculations handle near-zero time without crash. | Trigger billing calculations with delta 0.000001; verify no crash. |

---

### Tier 3: Cross-Feature Combinations (12 Cases)
This tier evaluates the interaction between subsystems, verifying that data structures, locking mechanisms, and error states propagate correctly without blocking other modules.

| Test ID | Interaction | Scenario / Trigger | Expected Outcome | Verification Method (Mock/Stub) |
| :--- | :--- | :--- | :--- | :--- |
| **T3-01** | F1/F3 + F4 | Ingestion DB write occurs during active FastAPI read. | Write lock prevents partial read; FastAPI client gets valid JSON safely. | Simulate write delay; verify concurrent read completes with valid JSON. |
| **T3-02** | F1 + F4 | Large robots.txt crawl delay blocks scraper. | FastAPI serves previously cached jobs; logs crawl latency. | Set crawl delay to 5s; verify API returns cached data immediately. |
| **T3-03** | F4 + F5 + F3 | Client sends request with invalid billing proxy header. | Server rejects early (401) without reading DB from disk. | Mock DB path to invalid path; send bad request; verify it returns 401. |
| **T3-04** | F1 + F3 + F4 | CLI args `--port 9000 --db-path custom.json` passed. | Scraper writes to `custom.json`, server serves on 9000 using `custom.json`. | Check custom file is written; query port 9000; check returned records. |
| **T3-05** | F2 + F3 + F5 | Duplicate records parsed; count is reduced. | Unique records stored; billing logs reflect true curated count. | Verify DB record count matches count logged in billing console. |
| **T3-06** | F4 + F5 | Multi-client flood with bad headers. | Requests rejected early; subscriber quotas are unaffected. | Flood bad requests; verify authenticated subscriber quotas are unchanged. |
| **T3-07** | F1 + F4 | Ingestion target hangs during startup phase. | Ingestion times out quickly, allowing FastAPI server to start. | Block scraper connection; verify FastAPI server is listening on port. |
| **T3-08** | F3 + F5 | Database is empty. Billing simulator executes. | Billing logs report active simulation but notes zero bytes/records. | Clear database; run bot; check console output contains zero-state logs. |
| **T3-09** | F1 + F3 | Robots.txt changes to Disallow mid-run. | Scraping halts immediately; existing DB is left intact. | Update robots.txt to Disallow; verify DB file size is unchanged. |
| **T3-10** | F3 + F4 | Database file is corrupted at runtime. | API serving returns 500 or fallback mock data; logs emergency. | Corrupt JSON file; hit endpoint; verify response behavior is handled. |
| **T3-11** | F2 + F3 + F4 | Ingestion curation adds new schema field. | Database is updated; API immediately serves new schema. | Run curation adding field `salary`; query API; verify field returned. |
| **T3-12** | F5 + F4 | Quota limit exceeded for a specific subscriber. | FastAPI endpoint immediately rejects subscriber, allows others. | Mark Subscriber A quota exceeded; query A & B; verify A gets 429, B gets 200. |

---

### Tier 4: Real-world Application Scenarios (8 Scenarios)
This tier walks through complete operational scenarios, simulating long-term execution, degraded networks, and system self-healing.

#### T4-01: Cold Start to E2E Happy Path Cycle
*   **Scenario**: The bot starts with no existing database file (`curated_data.json` is missing).
*   **Execution Flow**:
    1.  Bot parses CLI arguments (using default port 8000 and db-path `curated_data.json`).
    2.  Ingestion checks mock robots.txt, parses allow rules, and scrapes 5 jobs.
    3.  Curation parser cleans and normalizes records, initializing the local JSON DB file with a 5-item array.
    4.  FastAPI server starts in a background thread.
    5.  A test client sends 10 authenticated requests to `GET /api/v1/jobs` using a Pro subscription key.
    6.  Console logs print billing calculations, requests served, and projected earnings.
    7.  Bot receives shutdown command, stops server, releases socket, and terminates.
*   **Verification**: Ensure `curated_data.json` exists with 5 valid records, the console output prints a $13.08/hr amortized projection log, and the bot exits with code 0.

#### T4-02: Target Website Failure & Graceful Degradation
*   **Scenario**: Simulates scraper target site downtime in a production environment.
*   **Execution Flow**:
    1.  Day 1: Target site is online. Bot scrapes 10 records, stores them, and serves them.
    2.  Day 2: Target site goes offline (returns HTTP 503). Scraper thread catches exception, logs warning, and retries. FastAPI server continues serving the 10 historical records from database to authenticated subscribers.
    3.  Day 3: Target site is restored and returns 5 new records. Scraper executes, curates them, and appends them to database. FastAPI immediately begins serving all 15 records.
*   **Verification**: Database stays populated, API remains available during target downtime, new records append cleanly on recovery, and no unhandled crashes occur.

#### T4-03: Multi-Subscriber Quota Tracking & Overuse
*   **Scenario**: Simulates realistic client workload and monetization tracking.
*   **Execution Flow**:
    1.  Start FastAPI server.
    2.  Client A (Basic Plan) sends 105 requests.
    3.  Client B (Pro Plan) sends 150 requests.
    4.  Client C (Ultra Plan) sends 1000 requests.
    5.  Client D (No Key/Bad Key) sends 5 requests.
*   **Verification**:
    *   Client A: First 100 requests return HTTP 200; next 5 return HTTP 429.
    *   Client B & C: All requests return HTTP 200.
    *   Client D: All requests return HTTP 401.
    *   Console logs display cumulative billing simulation based on:
        *   2 Pro subscriptions active ($30/mo) + 1 Ultra active ($49/mo) = $79/mo gross revenue.
        *   Net revenue of $63.20/mo.
        *   Calculated amortized hourly rate logged as $13.08/hr.

#### T4-04: Database Corruption & Self-Healing
*   **Scenario**: Simulates startup resilience when the local database file has been corrupted by manual editing or disk failure.
*   **Execution Flow**:
    1.  Write raw garbage text (non-JSON syntax) to `curated_data.json`.
    2.  Launch the bot process.
    3.  Bot reads the database file, catches `JSONDecodeError`, copies the corrupt file to `curated_data.json.bak`, and initializes a clean database list `[]`.
    4.  Bot runs ingestion to scrape fresh data, writes to the new file, and boots FastAPI.
*   **Verification**: Verify `curated_data.json.bak` exists, `curated_data.json` is a valid JSON array containing the fresh records, and the API serves them successfully.

#### T4-05: Dynamic Robots.txt Ban Enforcement
*   **Scenario**: Target site administrator restricts crawling mid-operation.
*   **Execution Flow**:
    1.  Initial run: Robots.txt allows scraping. Bot fetches and curates 5 jobs.
    2.  Target administrator updates robots.txt to `Disallow: /jobs` to block crawlers.
    3.  Next scheduled cycle: Bot checks robots.txt first, parses the new disallow rule, halts ingestion, and logs the change.
    4.  FastAPI server continues serving the cached 5 jobs from local DB.
*   **Verification**: No additional scraper calls are made, console logs `Robots exclusion: path /jobs is now disallowed`, and API endpoint continues serving historical records successfully.

#### T4-06: Memory Stress and Leak Prevention
*   **Scenario**: Testing memory footprint limits on free hosting tiers (Render 512MB RAM constraint).
*   **Execution Flow**:
    1.  Populate the JSON database with 50,000 mock job records (simulating long-term curation history).
    2.  Trigger the API server.
    3.  Subject the endpoint `GET /api/v1/jobs` to continuous GET requests.
*   **Verification**: Ensure that the FastAPI server does not exceed the 512MB RAM limit, does not leak memory over successive requests, and serves the JSON payload successfully.

#### T4-07: Port Collision & Fallback/Exit
*   **Scenario**: Simulates port binding collision during local deployment.
*   **Execution Flow**:
    1.  Bind port 8000 using a dummy socket listener.
    2.  Start the dry-run bot with default settings (`--port 8000`).
    3.  Bot catches `OSError` (Address already in use).
*   **Verification**: Verify that the bot logs a clear port conflict warning, attempts a fallback port (e.g. 8001) or exits gracefully with exit code 1 instead of crashing with a raw traceback.

#### T4-08: Niche Schema Switch
*   **Scenario**: Configuration is updated to switch from job feeds to real estate price trends.
*   **Execution Flow**:
    1.  Start bot configured for job crawling. Verify jobs DB schema.
    2.  Modify config (or environment variable/cli argument) to scrape a real estate feed.
    3.  Scraper curates new real estate properties (`price`, `location`, `sqft` in `data_payload`).
    4.  DB schema handles the new structure; writes it to the local store.
    5.  FastAPI endpoint is queried.
*   **Verification**: API serves the new schema details, no type exceptions are raised, and the old job data is archived or safely separated.
