# data-inbox

Landing folder for Access exports and the file-share dump. **Contents are gitignored** — drop files here freely, only this README and `.gitignore` are tracked.

## What to put here (Phase 0 of MIGRATION_PLAN.md)

Expected layout once you've dropped everything in:

```
data-inbox/
├── README.md                          (this file — tracked)
├── .gitignore                         (tracked)
├── csv/                               ← CSV exports from the live back-end
│   ├── Constants.csv
│   ├── Customers.csv
│   ├── CustomerPrices.csv
│   ├── DepotCompanies.csv
│   ├── DepotCustomerPriceList.csv
│   ├── DepotLocations.csv
│   ├── Estimates.csv
│   ├── EstDetail.csv
│   ├── EstPhotos.csv
│   ├── TariffItems.csv
│   ├── TariffPrices.csv
│   └── TariffSections.csv
├── docs/
│   ├── database-documenter-live.pdf   ← full schema doc from live back-end
│   └── locked-estimate-reports/       ← one PDF per report for one locked estimate
│       ├── Estimates_Rep_Customer.pdf
│       ├── Estimates_Rep_Depot.pdf
│       └── EstimateComparison_Rep.pdf
├── files/                             ← the photo/PDF file share (10 GB)
│   └── ... (mirrors the current \\FileDirectory\ structure)
└── excel-template/
    └── EuroDepotEstimate__CBSLPAS_v4.xls   (the import template — already sent, drop it here again)
```

## How to produce the CSVs

In Access, for each table:

1. Open the back-end database.
2. Right-click the table → **Export → Text File**.
3. Filename: `data-inbox/csv/<TableName>.csv`.
4. Delimited, comma-separated, quote text fields, UTF-8 encoding, **include field names on first row**.
5. Save.

Alternative (bulk): open the Immediate window (Ctrl+G) in the VBA editor and run:

```vba
Dim t As TableDef, exportDir As String
exportDir = "C:\path\to\euroest\data-inbox\csv\"   ' <- adjust
For Each t In CurrentDb.TableDefs
    If Left(t.Name, 4) <> "MSys" Then
        DoCmd.TransferText acExportDelim, , t.Name, exportDir & t.Name & ".csv", True
    End If
Next
MsgBox "Done. Exports written to " & exportDir
```

## Remaining Phase 0 items

- [ ] Confirm the `TariffItems.PrivateTariffItem` field exists in the live back-end (open the table in Design view and check).
- [ ] Cutover scope decision: **all history** (all estimates ever) vs **last N years** — tell me which.
