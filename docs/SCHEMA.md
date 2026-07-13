# EuroEst — Target Azure SQL Schema

Target schema for the migrated Eurotainer estimating app. This is the source-of-truth translation of the Access back-end (`EstimateDB_be2006.mdb`) into Azure SQL Database.

## Conventions

- **Server**: Azure SQL Database, `COLLATE SQL_Latin1_General_CP1_CI_AS` (default; case-insensitive text comparisons).
- **Naming**: table names stay in PascalCase and mostly plural (`Customers`, `Estimates`, `EstDetails`) to keep a mental 1:1 with the Access source. Two renames: `DepotCustomerPriceList` → `CustomerDepotRates` (name reflects what it actually stores), `Constants` → `Settings`.
- **Primary keys**: `INT IDENTITY(1,1)` on every table, column named `<Table>Key` to match Access (e.g. `CustomerKey`), so the migration tool can `SET IDENTITY_INSERT ON` and preserve every original key. New code will access these as `Id` via EF Core annotations.
- **Foreign keys**: all enforced (Access had them as `Not Enforced`).
- **Audit columns**: every real (non-lookup) table gets `CreatedAt DATETIME2(0)`, `CreatedBy NVARCHAR(100)`, `ModifiedAt DATETIME2(0)`, `ModifiedBy NVARCHAR(100)`.
- **Concurrency**: `Estimates` and `EstDetails` get a `ROWVERSION` column so the API can do optimistic concurrency on edits.
- **Soft delete**: `Estimates.IsDeleted BIT NOT NULL DEFAULT 0` — everything else is hard-deleted (reference data changes are rare and traceable via audit).
- **Money**: `MONEY` where the Access field was `Currency`. `DECIMAL(19,4)` would be more portable but Access's `Currency` type is literally `MONEY`, so we match exactly to avoid rounding drift.
- **Enums**: stored as `TINYINT` on the row, exposed as C# enums in the API. Reference table listed here for humans.

## Access → SQL Server type mapping

| Access type | Access size | SQL Server type | Notes |
|---|---|---|---|
| Long Integer (auto-increment) | 4 | `INT IDENTITY(1,1)` | PK |
| Long Integer | 4 | `INT` | FK or ordinary int |
| Integer | 2 | `SMALLINT` | Only used for `EstDetail.EstDetailException`; becomes an enum column, migrated to `TINYINT` |
| Single | 4 | `REAL` | Used for `LaborHours`, `EstDetailEuroPerc`, etc. |
| Double | 8 | `FLOAT` | Only in temp tables — not migrated |
| Currency | 8 | `MONEY` | Fixed 4 decimal places, identical semantics |
| Yes/No | 1 | `BIT` | |
| Short Text (n) | n | `NVARCHAR(n)` | Unicode |
| Long Text | — | `NVARCHAR(MAX)` | `Estimates.Comments` |
| Date With Time | 8 | `DATETIME2(0)` | Second precision matches Access |

## Tables being dropped

These are Access work tables — none migrate:

| Access table | Reason |
|---|---|
| `Switchboard Items` | Access UI navigation. New UI is React. |
| `TableTemp` | Ad-hoc scratch table. |
| `TempImport` | Excel import staging — becomes an in-memory data structure in the API. |
| `TempImport_CBSL` | Import staging. |
| `Temp_NewSections`, `Temp_RevisedClean`, `Temp_RevisedTariff_Imp` | One-time data-cleanup tables from a past import. |
| `TempDataRows` | Report scratch table for the savings report. Becomes an in-memory query result. |
| `ExportList`, `ExportSectionList` | Excel export staging — becomes streaming query results in the export endpoint. |

`TariffItems.TempKey` column is also dropped (migration artifact from an old import).

## Enums

Stored as `TINYINT` columns in SQL. C# side uses named enums.

### `EstimateExceptionStatus` (used by `EstDetails.ExceptionStatus`)

| Value | Name | Meaning |
|---|---|---|
| 0 | `None` | No exception detected for this line (was `-1` in Access; renumbered for clarity) |
| 1 | `Cleared` | Reviewer resolved / accepted (was `0`) |
| 2 | `NotCleared` | Detected but not yet resolved (was `1`) |
| 3 | `PendingDetection` | Not yet run through the exception checker (was `2`; may not be needed post-migration since the engine is deterministic) |

The migration tool remaps the Access values to the new numbering.

### `EstimateStatus` (used by `Estimates.Status`)

Access stored a free-text string with three canonical values. New schema keeps the string but adds a `CHECK` constraint.

| Value |
|---|
| `In-Service` |
| `Off-Hire` |
| `Repairs` |

Also nullable for legacy rows.

---

## Tables

Notation: `PK` = primary key, `FK` = foreign key, `IX` = index, `U` = unique. `+` after a column name = new in this schema (not in Access).

### `Settings` (was `Constants`)

Key-value config. Renamed because "Constants" is misleading — these are runtime-editable operational settings (file share paths, unclassified-section key).

| Column | Type | Null | Note |
|---|---|---|---|
| `SettingKey` | `INT IDENTITY(1,1)` | | PK |
| `Name` | `NVARCHAR(50)` | | U — `FileDirectory`, `UnclassifiedKey`, `FileDeletedDir`, `ImportDir`, `ArchiveImpDir` |
| `Value` | `NVARCHAR(250)` | ✓ | |
| `CreatedAt`, `CreatedBy`, `ModifiedAt`, `ModifiedBy` | audit | | |

**Note**: post-migration, `FileDirectory`, `FileDeletedDir`, `ImportDir`, `ArchiveImpDir` become blob container prefixes rather than SMB paths. `UnclassifiedKey` stays as-is (a foreign-key value pointing to the "Unclassified" tariff section).

### `Customers`

| Column | Type | Null | Note |
|---|---|---|---|
| `CustomerKey` | `INT IDENTITY(1,1)` | | PK |
| `CustomerName` | `NVARCHAR(100)` | | IX |
| `CustomerAddress1` | `NVARCHAR(100)` | ✓ | |
| `CustomerAddress2` | `NVARCHAR(100)` | ✓ | |
| `CustomerAddress3` | `NVARCHAR(100)` | ✓ | |
| `CustomerEmail` | `NVARCHAR(100)` | ✓ | |
| audit cols | | | |

### `DepotCompanies`

| Column | Type | Null | Note |
|---|---|---|---|
| `DepotCompanyKey` | `INT IDENTITY(1,1)` | | PK |
| `DepotCompanyName` | `NVARCHAR(50)` | | IX |
| audit cols | | | |

### `DepotLocations`

| Column | Type | Null | Note |
|---|---|---|---|
| `DepotLocationKey` | `INT IDENTITY(1,1)` | | PK |
| `DepotLocationCode` | `NVARCHAR(10)` | ✓ | IX |
| `DepotLocationName` | `NVARCHAR(50)` | | |
| `DepotCompanyKey` | `INT` | | FK → `DepotCompanies` |
| `DepotAddress1..4` | `NVARCHAR(50)` | ✓ | |
| `DepotTel` | `NVARCHAR(50)` | ✓ | |
| `DepotFax` | `NVARCHAR(50)` | ✓ | |
| `DepotCell` | `NVARCHAR(50)` | ✓ | |
| `DepotEmail` | `NVARCHAR(50)` | ✓ | |
| `DepotWebSite` | `NVARCHAR(50)` | ✓ | |
| `HourlyRate` | `MONEY` | | `NOT NULL DEFAULT 0` |
| `TariffsPopulated` | `BIT` | | `NOT NULL DEFAULT 0` |
| audit cols | | | |

### `TariffSections`

Hierarchical. Access used an adjacency-list self-join. We keep that pattern; queries use recursive CTEs.

| Column | Type | Null | Note |
|---|---|---|---|
| `SectionKey` | `INT IDENTITY(1,1)` | | PK |
| `SectionName` | `NVARCHAR(255)` | | |
| `ParentSectionKey` | `INT` | | `0` = top level (matches Access convention) — kept as `0`-or-value rather than nullable to minimize migration surprises. Application layer treats `0` as null. |
| `SectionOrder` | `REAL` | | `NOT NULL DEFAULT 0` — display order within parent |
| audit cols | | | |

**IX**: `(ParentSectionKey, SectionOrder)` for tree traversal.

### `TariffItems`

| Column | Type | Null | Note |
|---|---|---|---|
| `TariffItemKey` | `INT IDENTITY(1,1)` | | PK |
| `TariffItemCode` | `NVARCHAR(10)` | | **U** — the code (`STRUC0043`, `INS0002`, etc.) is unique across the whole catalog. Enforce it. |
| `TariffItemDescrip` | `NVARCHAR(250)` | | |
| `SectionKey` | `INT` | | FK → `TariffSections` |
| `TariffOrder` | `INT` | | `NOT NULL DEFAULT 0` — display order within section |
| `DefaultEuroPerc` | `REAL` | | `NOT NULL DEFAULT 0` — default Eurotainer % for lines using this code |
| `PrivateTariffItem` + | `BIT` | | `NOT NULL DEFAULT 0`. VBA references this in `PopulateTariffItems_2` and `TariffItemTotal1`; wasn't in the 2006 CSV. Added defensively — if the live DB has it, migration picks it up; if not, default `false` matches current behavior. |
| audit cols | | | |

### `TariffPrices`

Per-depot pricing for each tariff item.

| Column | Type | Null | Note |
|---|---|---|---|
| `TariffPriceKey` | `INT IDENTITY(1,1)` | | PK |
| `DepotLocationKey` | `INT` | | FK → `DepotLocations` |
| `TariffItemKey` | `INT` | | FK → `TariffItems` |
| `LaborHours` | `REAL` | | `NOT NULL DEFAULT 0` |
| `LaborAmt` | `MONEY` | | `NOT NULL DEFAULT 0` — Access carried this alongside `LaborHours × HourlyRate`. Kept for backward compat, but the API should compute it on read where possible. |
| `MaterialAmt` | `MONEY` | | `NOT NULL DEFAULT 0` |
| `FlatAmt` | `MONEY` | | `NOT NULL DEFAULT 0` |
| `AutoFlag` | `BIT` | | `NOT NULL DEFAULT 0` — always flag this code for review at this depot |
| `FlagDescrip` | `NVARCHAR(50)` | ✓ | Reason for the auto-flag |
| audit cols | | | |

**U index**: `(DepotLocationKey, TariffItemKey)` — one price per depot-item pair.

### `CustomerPrices`

Customer-specific override pricing per (customer, depot, tariff item).

| Column | Type | Null | Note |
|---|---|---|---|
| `CustomerPriceKey` | `INT IDENTITY(1,1)` | | PK |
| `CustomerKey` | `INT` | | FK → `Customers` |
| `CustDepotLocationKey` | `INT` | | FK → `DepotLocations` |
| `CustTariffItemKey` | `INT` | | FK → `TariffItems` |
| `CustLaborHours` | `REAL` | | `NOT NULL DEFAULT 0` |
| `CustMaterialAmt` | `MONEY` | | `NOT NULL DEFAULT 0` |
| `CustFlatAmt` | `MONEY` | | `NOT NULL DEFAULT 0` |
| audit cols | | | |

**U index**: `(CustomerKey, CustDepotLocationKey, CustTariffItemKey)`.

### `CustomerDepotRates` (was `DepotCustomerPriceList`)

Customer's negotiated hourly rate at a specific depot.

| Column | Type | Null | Note |
|---|---|---|---|
| `CustomerDepotRateKey` | `INT IDENTITY(1,1)` | | PK |
| `CustomerKey` | `INT` | | FK → `Customers` |
| `DepotLocationKey` | `INT` | | FK → `DepotLocations` |
| `CustomerHourlyRate` | `MONEY` | | `NOT NULL DEFAULT 0` |
| audit cols | | | |

**U index**: `(CustomerKey, DepotLocationKey)`.

### `Estimates`

The big one.

| Column | Type | Null | Note |
|---|---|---|---|
| `EstimateKey` | `INT IDENTITY(1,1)` | | PK |
| `CustomerKey` | `INT` | ✓ | FK → `Customers` — nullable until locked |
| `DepotCompanyKey` | `INT` | ✓ | FK → `DepotCompanies` |
| `DepotLocationKey` | `INT` | ✓ | FK → `DepotLocations` |
| `ContainerID` | `NVARCHAR(20)` | ✓ | Raw as entered |
| `ContainerIDStd` | `NVARCHAR(11)` | ✓ | Normalized `AAAA ######`. IX. |
| `AdonixEstNum` | `NVARCHAR(50)` | ✓ | ERP cross-reference |
| `InterchangeNum` | `NVARCHAR(10)` | ✓ | |
| `Type` | `NVARCHAR(50)` | ✓ | Container type (free text) |
| `DateIn` | `DATETIME2(0)` | ✓ | |
| `DateEst` | `DATETIME2(0)` | ✓ | IX — search |
| `ReferIn` | `NVARCHAR(50)` | ✓ | |
| `LastProduct` | `NVARCHAR(100)` | ✓ | Last chemical hauled |
| `DateMfr` | `DATETIME2(0)` | ✓ | |
| `DateLastTest` | `DATETIME2(0)` | ✓ | |
| `DateLast25Test` | `DATETIME2(0)` | ✓ | 2.5-year test date |
| `DateLast5Test` | `DATETIME2(0)` | ✓ | 5-year test date |
| `DateCSC` | `DATETIME2(0)` | ✓ | CSC plate expiry |
| `DateClean` | `DATETIME2(0)` | ✓ | |
| `DateEstApproved` | `DATETIME2(0)` | ✓ | Depot approval date |
| `DateCustApproved` | `DATETIME2(0)` | ✓ | Customer approval date |
| `EstHourlyRate` | `MONEY` | | `NOT NULL DEFAULT 0` — rate used for this estimate; snapshot of depot rate at time of creation |
| `Locked` | `BIT` | | `NOT NULL DEFAULT 0` |
| `LockedAt` + | `DATETIME2(0)` | ✓ | Server-set when `Locked` flips to true |
| `LockedBy` + | `NVARCHAR(100)` | ✓ | |
| `Comments` | `NVARCHAR(MAX)` | ✓ | |
| `Status` | `NVARCHAR(50)` | ✓ | `CHECK (Status IS NULL OR Status IN ('In-Service','Off-Hire','Repairs'))` |
| `ImporterUsername` | `NVARCHAR(255)` | ✓ | Who imported this estimate |
| `IsDeleted` + | `BIT` | | `NOT NULL DEFAULT 0` — soft delete |
| `RowVersion` + | `ROWVERSION` | | Optimistic concurrency |
| audit cols | | | |

**Indexes**:

- `IX_Estimates_DateEst` on `(DateEst)`
- `IX_Estimates_ContainerIDStd` on `(ContainerIDStd)`
- `IX_Estimates_CustomerKey_DateEst` on `(CustomerKey, DateEst)` — for savings reports
- `IX_Estimates_DepotLocationKey_DateEst` on `(DepotLocationKey, DateEst)`
- Filtered index on `(EstimateKey) WHERE IsDeleted = 0` — every read goes through this

### `EstDetails` (was `EstDetail`)

Estimate line items.

| Column | Type | Null | Note |
|---|---|---|---|
| `EstimateDetailKey` | `INT IDENTITY(1,1)` | | PK |
| `EstimateKey` | `INT` | | FK → `Estimates` (cascade delete) |
| `EstDetailCode` | `NVARCHAR(10)` | ✓ | Tariff item code (denormalized — no FK, because the tariff item may have been renamed/deleted). |
| `EstDetailDescrip` | `NVARCHAR(200)` | ✓ | |
| `EstDetailQty` | `REAL` | | `NOT NULL DEFAULT 1` |
| `EstDetailLaborHours` | `REAL` | | `NOT NULL DEFAULT 0` |
| `EstDetailLaborAmt` | `MONEY` | | `NOT NULL DEFAULT 0` — snapshot at edit time |
| `EstDetailMaterialAmt` | `MONEY` | | `NOT NULL DEFAULT 0` |
| `EstDetailFlatAmt` | `MONEY` | | `NOT NULL DEFAULT 0` |
| `EstDetailEuroPerc` | `REAL` | | `NOT NULL DEFAULT 0` |
| `EstDetailInsPerc` | `REAL` | | `NOT NULL DEFAULT 0` |
| (CustPerc computed) | | | `1 - EuroPerc - InsPerc`; not stored |
| `EstDetailReason` | `NVARCHAR(100)` | ✓ | |
| `EstDetailLocation` | `NVARCHAR(100)` | ✓ | |
| `ExceptionStatus` | `TINYINT` | | See enum table above. `NOT NULL DEFAULT 0` |
| `EstDetailChangeFlag` | `BIT` | | `NOT NULL DEFAULT 0` — line was manually edited vs auto-populated |
| `EstDetailVoid` | `BIT` | | `NOT NULL DEFAULT 0` — soft-void with strikethrough |
| `CustomerEstOnly` | `BIT` | | `NOT NULL DEFAULT 0` — hide from depot-facing report |
| `RowVersion` + | `ROWVERSION` | | |
| audit cols | | | |

**Indexes**:

- `IX_EstDetails_EstimateKey` on `(EstimateKey)`
- `IX_EstDetails_EstDetailCode` on `(EstDetailCode)`
- `IX_EstDetails_EstDetailException` on `(ExceptionStatus) WHERE ExceptionStatus = 2` — fast lock-time exception check

### `EstPhotos`

File attachments (photos + PDFs).

| Column | Type | Null | Note |
|---|---|---|---|
| `EstPhotoKey` | `INT IDENTITY(1,1)` | | PK |
| `EstimateKey` | `INT` | | FK → `Estimates` (cascade delete) |
| `PhotoLocation` | `NVARCHAR(250)` | ✓ | Legacy SMB path (kept for archived HTML export compatibility) |
| `PhotoFileName` | `NVARCHAR(50)` | ✓ | Filename within the folder |
| `PhotoName` | `NVARCHAR(100)` | ✓ | Human-readable label |
| `PhotoDate` | `DATETIME2(0)` | ✓ | |
| `BlobContainer` + | `NVARCHAR(63)` | | Azure Blob container (`photos`) |
| `BlobPath` + | `NVARCHAR(500)` | | Blob path — same shape as legacy: `{4-letter-prefix}/{ContainerIDStd}/{ContainerIDStd} {yyyymmdd}__{EstKey}/{filename}` |
| `Sha256` + | `CHAR(64)` | ✓ | Content hash for dedup + integrity |
| `SizeBytes` + | `BIGINT` | ✓ | |
| `ContentType` + | `NVARCHAR(100)` | ✓ | MIME |
| audit cols | | | |

**Index**: `IX_EstPhotos_EstimateKey` on `(EstimateKey)`.

---

## Foreign key summary

```
DepotLocations.DepotCompanyKey        → DepotCompanies.DepotCompanyKey
TariffSections.ParentSectionKey       → TariffSections.SectionKey  (self, ParentSectionKey=0 means root)
TariffItems.SectionKey                → TariffSections.SectionKey
TariffPrices.DepotLocationKey         → DepotLocations.DepotLocationKey
TariffPrices.TariffItemKey            → TariffItems.TariffItemKey
CustomerPrices.CustomerKey            → Customers.CustomerKey
CustomerPrices.CustDepotLocationKey   → DepotLocations.DepotLocationKey
CustomerPrices.CustTariffItemKey      → TariffItems.TariffItemKey
CustomerDepotRates.CustomerKey        → Customers.CustomerKey
CustomerDepotRates.DepotLocationKey   → DepotLocations.DepotLocationKey
Estimates.CustomerKey                 → Customers.CustomerKey        (nullable)
Estimates.DepotCompanyKey             → DepotCompanies.DepotCompanyKey (nullable)
Estimates.DepotLocationKey            → DepotLocations.DepotLocationKey (nullable)
EstDetails.EstimateKey                → Estimates.EstimateKey        (cascade delete)
EstPhotos.EstimateKey                 → Estimates.EstimateKey        (cascade delete)
```

`EstDetails.EstDetailCode` intentionally has no FK — a tariff code that was renamed or deleted must still resolve for historical estimates. The exception engine surfaces "CodeNotFound" for these.

## Views

### `vw_TariffSectionTree`

Recursive CTE materialized as a view — replaces the 3-way UNION of `SectionTotal1/2/3`.

```sql
CREATE OR ALTER VIEW vw_TariffSectionTree AS
WITH Tree AS (
    SELECT SectionKey, ParentSectionKey, SectionKey AS RootKey, 0 AS Depth
    FROM TariffSections
    WHERE ParentSectionKey = 0
    UNION ALL
    SELECT s.SectionKey, s.ParentSectionKey, t.RootKey, t.Depth + 1
    FROM TariffSections s
    INNER JOIN Tree t ON s.ParentSectionKey = t.SectionKey
)
SELECT SectionKey, ParentSectionKey, RootKey, Depth FROM Tree;
```

The section-totals report joins `EstDetails → TariffItems → vw_TariffSectionTree` on `SectionKey`, then groups by `RootKey` (top-level section) — one query replaces three unioned queries.

## Migration mapping table (Access → SQL)

| Access column | SQL column | Transform |
|---|---|---|
| `EstDetail.EstDetailException` (`-1/0/1/2/NULL`) | `EstDetails.ExceptionStatus` (`0..3`) | `NULL → 0`, `-1 → 0`, `0 → 1`, `1 → 2`, `2 → 3` |
| `Estimates.ContainerID` | `Estimates.ContainerID` + `ContainerIDStd` | re-run `StdContainerID` normalization |
| `Estimates.Status` | `Estimates.Status` | trim + case-normalize to canonical values |
| `Constants.ConstantName/Value` | `Settings.Name/Value` | 1:1 |
| `DepotCustomerPriceList.*` | `CustomerDepotRates.*` | rename only |
| `TariffItems.TempKey` | (dropped) | |
| `EstPhotos.PhotoLocation`/`PhotoFileName` | + `BlobContainer`/`BlobPath` | during migration, upload each file to `photos/{prefix}/{ContainerIDStd}/{folder}/{filename}` and populate the new columns |

## What's next

- **Phase 2 close-out**: turn this doc into `infra/sql/001_initial_schema.sql` (raw DDL) and EF Core entities.
- **Phase 3**: build the migration tool that reads `data-inbox/*.csv` and writes to a fresh SQL Server DB following this schema.
