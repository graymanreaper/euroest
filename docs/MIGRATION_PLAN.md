# EstimateDB → Azure Web App Migration Plan

Migration of Eurotainer's Access `EstimateDB2014` front-end + `EstimateDB_be2006` back-end to a modern Azure-hosted stack.

## Target stack (locked)

- **Backend**: ASP.NET Core 8 Web API, EF Core, Azure SQL Database
- **Frontend**: React 18 + TypeScript, Vite, Tailwind, shadcn/ui, TanStack Query, React Hook Form, MSAL.js
- **Files**: Azure Blob Storage (photos, PDFs, HTML exports)
- **Auth**: Microsoft Entra ID (Azure AD)
- **Hosting**: Azure App Service (Linux) — separate services for API and static SPA
- **Infra**: Bicep (IaC), GitHub Actions CI/CD
- **Observability**: Application Insights + Log Analytics
- **Depot input**: Excel import preserved

## Sizing assumptions

Workload: ~few thousand estimates, ~tens of thousands of `EstDetail` rows, 10 GB blob, 10–15 concurrent users. This is a genuinely small workload — sizes below are the low end.

| Resource | Size | Approx cost/mo |
|---|---|---|
| Azure SQL Basic (5 DTU) | 2 GB max — plenty | $5 |
| Blob Storage (10 GB hot LRS) | 10 GB | $2 |
| App Service B1 (API) | 1.75 GB RAM, 1 core | $13 |
| Azure Static Web Apps (SPA) | Free tier | $0 |
| App Insights + Log Analytics | Basic | $5 |
| Key Vault | Standard | $1 |
| **Total** | | **~$26/mo** |

(Single production environment. Dev environment adds ~$15/mo if kept always-on; can be $0 if we stop it between sessions.)

If DB grows past 2 GB (unlikely at this row count — but tariff-item history could push it), bump to Standard S0 (10 DTU, 250 GB) for +$10/mo. If concurrent users double, bump App Service to B2 or S1.

---

## Phase 0 — Prerequisites & data extraction (0.5 day, YOU)

Before I write code, you gather these. All artifacts live in `/data-inbox/` in the repo (I'll gitignore it).

- [ ] Export live back-end tables to CSV (one file per table: `Customers.csv`, `Estimates.csv`, etc.). External Data → Text File → Delimited, comma-quoted, UTF-8, include headers.
- [ ] Export full Database Documenter output for the **live** back-end (not the 2006 one).
- [ ] Zip the file share (photos + PDFs) or provide a tree listing + total size confirmed.
- [ ] Contents of the `Constants` table (`FileDirectory`, `MasterSpreadsheet`, `ImportDir`, `ArchiveImpDir`, `FileDeletedDir`, `UnclassifiedKey` — 5 rows).
- [ ] Confirm `TariffItems.PrivateTariffItem` field exists in the live back-end.
- [ ] The `EuroDepotEstimate__CBSLPAS_v4.xls` import template (already sent — I'll open it in Phase 3).
- [ ] Screenshots or PDF exports of a **locked estimate**'s three main reports (`Estimates_Rep_Customer`, `Estimates_Rep_Depot`, `EstimateComparison_Rep`) so I know the visual target.
- [ ] Confirm cutover choice: **all history** vs **last N years**.

**Done when**: I have everything above dropped into the repo (or shared with me) and can start writing the schema.

---

## Phase 1 — Azure setup & repo scaffolding (1 day, ME)

- [ ] Azure subscription: create resource group `rg-euroest-prod` and `rg-euroest-dev`.
- [ ] Entra ID: register two app registrations — `euroest-api` (exposes scope `access_as_user`) and `euroest-web` (SPA client, redirect URIs). Add app roles: `Admin`, `Estimator`, `Viewer`.
- [ ] GitHub repo: main branch protection, dev branch protection.
- [ ] Solution layout:
  ```
  /src
    /api          → EuroEst.Api          (ASP.NET Core 8)
    /domain       → EuroEst.Domain       (entities, business rules)
    /data         → EuroEst.Data         (EF Core, migrations)
    /migration    → EuroEst.Migration    (Access → Azure SQL tool)
    /web          → euroest-web          (React + Vite)
  /tests
    /api.tests
    /domain.tests
    /web.tests    → Vitest + Playwright
  /infra
    /bicep        → main.bicep, modules/*
  /docs
    MIGRATION_PLAN.md, SCHEMA.md, API.md, RUNBOOK.md
  /data-inbox     (gitignored) → CSV exports from Access
  .github/workflows
    ci-api.yml, ci-web.yml, deploy-dev.yml, deploy-prod.yml
  ```
- [ ] Global `.editorconfig`, `.gitignore`, `dependabot.yml`.

**Done when**: `dotnet build` and `pnpm build` both succeed on a fresh clone; empty CI runs green.

---

## Phase 2 — Target Azure SQL schema (1 day, ME)

- [ ] Write `docs/SCHEMA.md` with the target schema and an Access-to-SQL mapping table.
- [ ] Convert Access types → SQL Server types:
  - Long Integer → `INT`
  - Auto-increment → `IDENTITY(1,1)`
  - Currency → `MONEY` (or `DECIMAL(19,4)`)
  - Single → `REAL`
  - Double → `FLOAT`
  - Yes/No → `BIT`
  - Short Text(n) → `NVARCHAR(n)`
  - Long Text → `NVARCHAR(MAX)`
  - Date With Time → `DATETIME2(0)`
- [ ] Normalize / clean up decisions:
  - `Estimates.Type` is a free-text field — leave as-is or convert to lookup? (Recommend leave for now.)
  - `Estimates.Status` values are hardcoded `In-Service`/`Off-Hire`/`Repairs` — add CHECK constraint.
  - `EstDetail.EstDetailException` is `-1/0/1` — replace with named enum: `Cleared`, `NotCleared`, `None`.
  - `TariffSections` self-join — keep as adjacency list; queries via recursive CTE.
  - Drop `TariffItems.TempKey` (looks like migration artifact).
  - Drop `Temp_*` and `TableTemp` tables (transient work tables).
  - Consolidate the `ExportList`/`ExportSectionList` transient tables — these become in-memory computations, not persisted.
  - `Switchboard Items` — drop (Access-specific).
- [ ] Add missing indexes:
  - `Estimates(DateEst)` — search
  - `Estimates(ContainerIDStd)` — search
  - `Estimates(CustomerKey, DateEst)` — savings reports
  - `EstDetail(EstimateKey)` already there — keep
  - `TariffPrices(DepotLocationKey, TariffItemKey)` unique — keep
  - `EstPhotos(EstimateKey)` — attachments per estimate
- [ ] Add audit columns to every table: `CreatedAt DATETIME2`, `CreatedBy NVARCHAR(100)`, `ModifiedAt DATETIME2`, `ModifiedBy NVARCHAR(100)`.
- [ ] Add `RowVersion ROWVERSION` to `Estimates` and `EstDetail` for optimistic concurrency.
- [ ] Foreign key constraints (Access had them as "not enforced" — enforce all in SQL Server).
- [ ] Soft delete flag on user-visible entities? (Recommend just `Estimates.IsDeleted BIT` — keeps history.)
- [ ] EF Core `DbContext` + entity classes matching schema.
- [ ] Initial EF Core migration → generated DDL script committed.

**Done when**: `docs/SCHEMA.md` reviewed and approved, EF migration produces working schema in a dev SQL LocalDB.

---

## Phase 3 — Data migration tool (2 days, ME)

Standalone `EuroEst.Migration` console app that reads Access exports and writes to Azure SQL.

- [ ] Read strategy: parse the CSV exports (deterministic, replayable). Alternative: use `System.Data.Odbc` against the `.accdb` via the Access ODBC driver — but CSV is more portable.
- [ ] Migration order (respects FKs):
  1. `Constants`
  2. `Customers`
  3. `DepotCompanies`
  4. `DepotLocations`
  5. `TariffSections` (parents before children — topological sort)
  6. `TariffItems`
  7. `TariffPrices`
  8. `DepotCustomerPriceList`
  9. `CustomerPrices`
  10. `Estimates`
  11. `EstDetail`
  12. `EstPhotos`
- [ ] Preserve original keys (`IDENTITY_INSERT ON`) so all internal references and HTML exports still work.
- [ ] Data-cleaning transforms:
  - Re-run `StdContainerID` normalization on all `Estimates.ContainerID` → populate `ContainerIDStd`.
  - Map `EstDetailException` `-1/0/1/2/NULL` → enum values.
  - Normalize `Estimates.Status` case; trim whitespace.
  - Trim all text fields.
  - Reject/log any rows with FK violations for manual review.
- [ ] Blob upload:
  - Walk the file share tree.
  - For each `EstPhotos` row, upload the file to Blob at `photos/{ContainerIDPrefix}/{ContainerIDStd}/{YYYYMMDD}__{EstimateKey}/{PhotoFileName}`.
  - Update `EstPhotos.BlobUrl` (new column).
  - Compute SHA-256 for each file; store in new `EstPhotos.Sha256` column (dedup + integrity check).
- [ ] Validation report: post-migration row counts vs source, sample-row equality checks, orphan detection.
- [ ] Idempotent: safe to re-run against a wiped target.
- [ ] Dry-run mode (writes nothing, prints summary).

**Done when**: full migration against a dev DB completes; row counts match source; a handful of random estimates render identically to the current Access reports.

---

## Phase 4 — API foundation (1.5 days, ME)

- [ ] ASP.NET Core 8 minimal APIs, one endpoint file per aggregate.
- [ ] EF Core wired to Azure SQL with **managed identity** — no connection strings in code (except local dev via user-secrets).
- [ ] Entra ID JWT bearer auth via `Microsoft.Identity.Web`.
- [ ] Role-based authorization policies: `RequireAdmin`, `RequireEstimator`, `RequireViewer`.
- [ ] Global exception handler → `ProblemDetails` responses.
- [ ] Request logging middleware → App Insights.
- [ ] OpenAPI (Swashbuckle) with security scheme.
- [ ] Health check endpoint (`/healthz`) checking SQL + Blob.
- [ ] Rate limiting: 100 req/min per user on read endpoints, 20/min on writes.
- [ ] CORS: allow only the web SPA origin.
- [ ] API versioning header (`X-Api-Version: 1`).
- [ ] Response caching for reference-data endpoints (5 min).
- [ ] `docs/API.md` — generated OpenAPI committed.

**Done when**: `GET /healthz` returns 200 in dev; Swagger UI shows all foundational endpoints; auth flow works with a test Entra user.

---

## Phase 5 — Reference-data endpoints (2 days, ME)

CRUD + list/search for each aggregate. All support pagination, sort, filter.

- [ ] `GET/POST/PUT/DELETE /api/customers`
- [ ] `GET/POST/PUT/DELETE /api/depot-companies`
- [ ] `GET/POST/PUT/DELETE /api/depot-locations` (nested under company)
- [ ] `GET/POST/PUT/DELETE /api/tariff-sections` (tree endpoint returning full hierarchy)
- [ ] Reorder endpoints: `POST /api/tariff-sections/{id}/move-up`, `move-down`
- [ ] `GET/POST/PUT/DELETE /api/tariff-items` (filter by section)
- [ ] `GET/PUT /api/tariff-prices?depotLocationId=X` (bulk edit per depot)
- [ ] `POST /api/depot-locations/{id}/populate-tariffs` — creates missing TariffPrices for all non-private TariffItems (replaces `PopulateTariffItems_2`)
- [ ] `GET/PUT /api/customer-prices?customerId=X&depotLocationId=Y`
- [ ] `POST /api/customer-depot/{cid}/{did}/populate-prices` (replaces `PopulateCustPriceItems_2`)
- [ ] `GET/PUT /api/customer-depot-hourly-rate` (the `DepotCustomerPriceList` table)
- [ ] `GET/PUT /api/constants` (admin-only)
- [ ] Unit tests for each endpoint (happy path + validation errors).

**Done when**: all CRUD passes integration tests; Swagger fully populated; roles enforced.

---

## Phase 6 — Estimates domain (4 days, ME)

The heart of the app. This is where the VBA-buried business rules become explicit code.

### 6a. Estimate CRUD

- [ ] `GET /api/estimates?<filters>` — search endpoint with all the parameters from `SearchEstimates_Form`: tank ID, depot, customer, date range, cust-approved range, Adonix num, importer, tariff item, status.
- [ ] `GET /api/estimates/{id}` — full estimate with children (details, photos, exceptions).
- [ ] `POST /api/estimates` — create new (blank).
- [ ] `PUT /api/estimates/{id}` — update header (checks concurrency token).
- [ ] `DELETE /api/estimates/{id}` — soft delete.
- [ ] `GET /api/estimates/{id}/totals` — computed totals (Cust, Ins, Euro, Total).

### 6b. EstDetail (line items)

- [ ] `POST /api/estimates/{id}/details` — add line.
- [ ] `PUT /api/estimates/{id}/details/{detailId}` — edit.
- [ ] `DELETE /api/estimates/{id}/details/{detailId}` — delete.
- [ ] `POST /api/estimates/{id}/details/{detailId}/void` — void with strikethrough (zeros costs, flags void).
- [ ] `PUT /api/estimates/{id}/details/{detailId}/percentages` — set Euro/Ins/Cust split.
  - Validation: `EuroPerc + InsPerc + CustPerc = 1.0`
  - Preset actions: `100% Euro`, `100% Ins`, `100% Cust`, `50/50 Euro-Cust`.
- [ ] Auto-populate on code change: when `EstDetailCode` changes, look up `TariffPrice` for that depot+code, pull `LaborHours`/`MaterialAmt`/`FlatAmt`/description into the line (mirrors the AfterUpdate handler).

### 6c. Container ID normalization

- [ ] Port `StdContainerID` and `CheckStdContainerID` to a `ContainerId` value object in the domain.
- [ ] Unit tests: `"ABCD 123456"`, `"abcd123456"`, `"ABC 123"` (invalid), etc.
- [ ] Auto-normalize on `Estimates.ContainerID` set.

### 6d. Lock/unlock workflow

- [ ] `POST /api/estimates/{id}/lock` — validates:
  - Customer set ✓
  - Depot location set ✓
  - `DateEst` set ✓
  - `ContainerIDStd` valid ✓
  - No exceptions with `Status = NotCleared` ✓
  - If fails: returns 422 with which check failed.
  - On success: freezes edits (server-side check on all mutating endpoints), triggers HTML export → Blob.
- [ ] `POST /api/estimates/{id}/unlock` — role-gated (Admin only? confirm).

### 6e. Exception engine

Port `CreateExceptionList` and `Form_Open` logic from `Exceptions_SubForm`.

- [ ] `GET /api/estimates/{id}/exceptions` — computes on demand:
  1. Join EstDetail with TariffItems and TariffPrices (via ExceptionQuery1/2 logic).
  2. For each detail line, classify:
     - **CodeNotFound** — TariffItemCode is null
     - **DifferentDescription** — descriptions don't match
     - **NoTariffFound** — no `TariffPrice` row for this depot+item
     - **DifferentCosts** — hours/material/flat differ from tariff
     - **AutoFlag** — `TariffPrices.AutoFlag = true` (returns `FlagDescrip`)
  3. Return sorted list with current + suggested values.
- [ ] `POST /api/estimates/{id}/exceptions/{detailId}/clear` — accept changes, optionally update tariff (mirrors the "Update Tariff on Save" option).
- [ ] `POST /api/estimates/{id}/exceptions/{detailId}/allow` — one-time allow (`EstDetailException = Cleared` without changing detail values).

### 6f. Business calc engine (pure functions in Domain project)

- [ ] `LineTotal(qty, laborHrs, hourlyRate, materialAmt, flatAmt)` → decimal
- [ ] `EuroTotal(line, euroPerc)`, `InsTotal(line, insPerc)`, `CustTotal(line)`
- [ ] `EstimateSavings(estDetail, custPrice, depotHourlyRate, custHourlyRate, euroPerc, insPerc)` — the big `ComparativeEstDetail.Savings` IIf expression
- [ ] `SectionRollup(estimate, tariffSectionsTree)` — hierarchical section totals (replaces the 3-way UNION with a recursive CTE or in-memory rollup)
- [ ] Comprehensive unit tests with fixtures from the current DB.

**Done when**: I can round-trip an estimate through create → add lines → set percentages → get exceptions → clear exceptions → lock → verify totals match a known-good Access estimate.

---

## Phase 7 — Excel import (2 days, ME)

- [ ] `POST /api/import/excel` — multipart upload (.xls or .xlsx), returns imported EstimateKey.
- [ ] Parse via ClosedXML (xlsx) + NPOI (xls fallback for legacy files).
- [ ] Parser matches current `ImportEstimate` logic:
  - Read named range `ImportRange`.
  - Row starts with `zz<FieldName>` → `Estimates.<FieldName>` in column F3.
  - Row starts with `yy<LookupField>` → look up by name (DepotCompanyKey, DepotLocationKey).
  - Other rows with non-null F1 → `EstDetail` lines.
- [ ] Date handling: current app has heuristics for weirdly-formatted years — preserve those or improve.
- [ ] Container ID auto-normalization on import.
- [ ] Set `ImporterUsername` from Entra user's UPN.
- [ ] Archive imported file to Blob at `imports/{yyyy}/{mm}/{original-filename}_{timestamp}.xls`.
- [ ] `POST /api/import/excel/batch` — bulk import (walks a folder-like blob prefix).
- [ ] Detailed error report per row (which lines failed, why).

**Done when**: a real depot Excel file imports to the same result as the current Access `ImportAll` button.

---

## Phase 8 — Reports (3 days, ME)

Each report becomes a JSON-returning endpoint + a print-optimized React view.

- [ ] `GET /api/reports/customer-estimate?estimateId=X` — depot-hidden version.
- [ ] `GET /api/reports/depot-estimate?estimateId=X` — full version with depot pricing.
- [ ] `GET /api/reports/section-totals?estimateIds=X,Y,Z` — replaces `SectionTotalSummary_Rep`. Uses a **recursive CTE** to roll up hierarchical sections instead of the 3-level UNION pattern:
  ```sql
  WITH SectionTree AS (
    SELECT SectionKey, ParentSectionKey, SectionKey AS RootKey
    FROM TariffSections WHERE ParentSectionKey = 0
    UNION ALL
    SELECT s.SectionKey, s.ParentSectionKey, t.RootKey
    FROM TariffSections s JOIN SectionTree t ON s.ParentSectionKey = t.SectionKey
  )
  SELECT ... FROM EstDetail JOIN TariffItems JOIN SectionTree JOIN TariffSections ...
  ```
- [ ] `GET /api/reports/tariff-item-totals?estimateIds=X,Y,Z` — replaces `TariffItemTotalSummary`.
- [ ] `GET /api/reports/savings-comparison?estimateId=X` — replaces `EstimateComparison_Rep`. Uses the `ComparativeEstDetail` savings formula from the query.
- [ ] `GET /api/reports/aggregate-savings?estimateIds=X,Y,Z` — replaces `TotalSavings_Rep_10`.
- [ ] `GET /api/reports/search-summary` — replaces `SearchResult_Rep`.
- [ ] PDF generation: QuestPDF (MIT) — render server-side, return `application/pdf`.
- [ ] HTML generation: render Razor-lite templates for the locked-estimate export → Blob.

**Done when**: side-by-side comparison of an Access PDF report vs. the new PDF for the same estimate shows matching numbers to the cent.

---

## Phase 9 — File attachments (1 day, ME)

- [ ] `POST /api/estimates/{id}/photos` — multipart upload; server writes to Blob, records `EstPhotos` row.
- [ ] Blob path: `photos/{4-letter-prefix}/{ContainerIDStd}/{ContainerIDStd} {YYYYMMDD}__{EstKey}/{filename}` — preserves current convention so migrated HTML exports still resolve.
- [ ] Filename generation matches current pattern: `{EstKey}_{ContainerIDStd}_{yyyy-mm-dd}_{PhotoKey}.{ext}`.
- [ ] `GET /api/estimates/{id}/photos/{photoId}` — 302 redirect to a short-lived SAS URL.
- [ ] `DELETE /api/estimates/{id}/photos/{photoId}` — moves blob to `deleted/{yyyy-mm}/{original-blob-path}` (mirrors current `FileDeletedDir` behavior).
- [ ] MIME sniffing + extension whitelist (jpg/gif/bmp/tif/pdf/png).
- [ ] Max upload size 25 MB per file, 100 MB per request.
- [ ] Thumbnail generation on upload (ImageSharp) → separate blob for grid views.

**Done when**: upload → preview → download → delete cycle works; deleted files are recoverable from `deleted/` prefix.

---

## Phase 10 — Infrastructure as Code (2 days, ME)

- [ ] `main.bicep` composing modules:
  - `sql.bicep` — Azure SQL server + database + firewall rules + AAD admin
  - `storage.bicep` — Storage account + `photos`, `imports`, `deleted`, `exports` containers
  - `appservice.bicep` — App Service Plan + Web App (API) + Static Web App (SPA)
  - `keyvault.bicep` — Key Vault + access policies for App Service managed identity
  - `insights.bicep` — Log Analytics workspace + App Insights
- [ ] Managed identity: API's system-assigned identity gets:
  - `db_datareader`, `db_datawriter`, `db_ddladmin` on Azure SQL
  - `Storage Blob Data Contributor` on Storage
  - `Key Vault Secrets User` on Key Vault
- [ ] Private endpoints? (Overkill for this scale — skip unless required.)
- [ ] Backups: SQL PITR retention 7 days, LTR quarterly.
- [ ] Diagnostic settings: everything → Log Analytics.
- [ ] `deploy-dev.yml` and `deploy-prod.yml` GitHub Actions workflows using OIDC federated credentials (no service principal secrets).

**Done when**: `az deployment group create ...` produces both `-dev` and `-prod` resource groups from scratch.

---

## Phase 11 — Frontend scaffolding (1 day, ME)

- [ ] Vite + React 18 + TypeScript + Tailwind + shadcn/ui.
- [ ] Auth: MSAL React (`@azure/msal-react`), auto-refresh tokens, silent SSO.
- [ ] Router: React Router v6 with route guards by role.
- [ ] Data layer: TanStack Query + auto-generated typed API client from OpenAPI spec (`openapi-typescript-codegen`).
- [ ] Global layout: sidebar navigation (mirrors switchboard menu items), user avatar, sign-out.
- [ ] Toast notifications (Sonner).
- [ ] Loading skeletons + error boundaries.
- [ ] Dark mode toggle (nice-to-have).

**Done when**: sign in with Entra, see empty layout with nav, sign out.

---

## Phase 12 — Frontend screens (6 days, ME)

Ordered by dependency (leaves first):

- [ ] **Customers** — list + edit form.
- [ ] **Depot companies + locations** — master-detail. Location edit shows hourly rate + "Edit prices" button.
- [ ] **Tariff sections** — tree view with drag-reorder, "View tariff items" drill-in.
- [ ] **Tariff items** — grid, filter by section, reorder within section.
- [ ] **Tariff prices** — grid per depot; edit hours/material/flat/auto-flag/flag-descrip inline.
- [ ] **Customer prices** — grid per (customer, depot); customer hourly rate at top.
- [ ] **Estimate search** — filter form + result grid with multi-select for batch actions.
- [ ] **Estimate edit** — the big form:
  - Header: customer, depot, container ID (auto-normalized), dates, hourly rate, comments, status, Adonix, importer, lock/unlock button
  - Tabs:
    - **Details** — editable grid of `EstDetail` lines with per-line percent split modal, void toggle, change-flag highlight
    - **Photos** — thumbnail grid, add/remove/view
    - **Exceptions** — computed list with resolve/allow actions
  - Bottom bar: totals (Eurotainer / Insurance / Customer / Estimate)
- [ ] **Excel importer** — file drop, progress, error report, review-imported list.
- [ ] **Reports** — parameterized forms + inline preview + PDF download for each of the 7 report endpoints.
- [ ] **Admin: Constants** — key/value edit.
- [ ] **Admin: Users** — Entra group management link (we don't manage users, Entra does).

**Done when**: every flow described in the current Access VBA can be completed in the new UI.

---

## Phase 13 — Testing (2 days, ME)

- [ ] xUnit for `EuroEst.Domain` (calc engine, container ID, exception classification) — target 90%+ coverage.
- [ ] xUnit for `EuroEst.Api` with `WebApplicationFactory` — 60%+ coverage.
- [ ] Vitest for React components.
- [ ] Playwright E2E for critical paths:
  - Login → create estimate → add line → set percentages → lock → verify HTML export exists
  - Search → open → generate savings PDF
  - Import Excel → verify estimate appears with correct lines
- [ ] Load test: k6 script simulating 15 concurrent users for 10 minutes, verifies p95 < 500ms.
- [ ] Migration dry-run against a scrubbed copy of live data.

**Done when**: all suites green in CI; load test passes.

---

## Phase 14 — Cutover (1 day, JOINT)

- [ ] Freeze the current Access app: users read-only for 24 hours.
- [ ] Run final migration against production Azure SQL.
- [ ] Sync final blob uploads (delta only).
- [ ] Smoke test with a designated set of estimates (compare Access reports vs new PDFs).
- [ ] Announce go-live; keep the Access `.accdb` archived in Blob as `archives/estimate-db-frozen-{date}.accdb` for at least 1 year.
- [ ] Write a `docs/RUNBOOK.md`: how to add a user, how to restore from backup, how to check App Insights, common failure modes.
- [ ] Training session for the estimating team (1 hour + recorded walkthrough).

**Done when**: users are on the new app; no P1 issues in first 48 hours; Access is archived.

---

## Estimated timeline

| Phase | Effort | Owner |
|---|---|---|
| 0. Prereqs & extraction | 0.5 d | You |
| 1. Setup | 1 d | Me |
| 2. Schema | 1 d | Me |
| 3. Data migration tool | 2 d | Me |
| 4. API foundation | 1.5 d | Me |
| 5. Reference-data endpoints | 2 d | Me |
| 6. Estimates domain | 4 d | Me |
| 7. Excel import | 2 d | Me |
| 8. Reports | 3 d | Me |
| 9. Attachments | 1 d | Me |
| 10. Infra as code | 2 d | Me |
| 11. Frontend scaffolding | 1 d | Me |
| 12. Frontend screens | 6 d | Me |
| 13. Testing | 2 d | Me |
| 14. Cutover | 1 d | Joint |
| **Total** | **~30 working days** | |

Realistically, over calendar time and with review cycles, plan **6–8 weeks end-to-end**.

---

## Risks & mitigations

| Risk | Mitigation |
|---|---|
| Access data has decades of subtle quirks (dirty container IDs, deprecated codes) | Migration tool produces a validation report; dry-run first; keep frozen Access archive |
| Report numbers must match to the cent | Golden-value regression tests: pick 20 real estimates, snapshot their current Access-report totals, assert new API returns the same values |
| Entra ID tenant not set up | Confirm early in Phase 0 |
| File-share paths embedded in the HTML exports become dead links | Blob URLs use the same relative structure so archived HTML files continue to resolve when accessed through the new app |
| VBA exception logic has edge cases not covered by tests | Import several years of historical estimates and diff-check exception lists between Access and the new engine |
| Excel import format drift (depots submit inconsistent files) | Robust parser + per-row error report; UI shows what failed and lets you fix and re-import |
