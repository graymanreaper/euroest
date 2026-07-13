# infra/sql

Raw SQL Server DDL scripts. These are the ground truth — EF Core migrations, when added in Phase 4, will be generated *from* these scripts (not the other way around) to keep the DDL reviewable in isolation.

## Files

- `001_initial_schema.sql` — Creates all tables, indexes, foreign keys, check constraints, the `vw_TariffSectionTree` view, and seeds the `Settings` table. Idempotent-ish (drops prior objects on rerun during dev). Matches `docs/SCHEMA.md`.

## Applying against a local database

Requires `sqlcmd` on PATH. Windows LocalDB example:

```powershell
sqlcmd -S "(localdb)\MSSQLLocalDB" -d master -Q "IF DB_ID('EuroEst') IS NULL CREATE DATABASE EuroEst;"
sqlcmd -S "(localdb)\MSSQLLocalDB" -d EuroEst -i 001_initial_schema.sql
```

Docker SQL Server example:

```bash
docker run -e ACCEPT_EULA=Y -e MSSQL_SA_PASSWORD='<StrongPassword!>' \
  -p 1433:1433 -d --name euroest-sql mcr.microsoft.com/mssql/server:2022-latest

sqlcmd -S localhost -U sa -P '<StrongPassword!>' -Q "IF DB_ID('EuroEst') IS NULL CREATE DATABASE EuroEst;"
sqlcmd -S localhost -U sa -P '<StrongPassword!>' -d EuroEst -i 001_initial_schema.sql
```
