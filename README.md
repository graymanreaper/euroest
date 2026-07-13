# EuroEst

Web replacement for the Eurotainer Access-based tank container estimating app. React + ASP.NET Core + Azure SQL + Azure Blob, deployed to Azure App Service.

## Status

**Proof of concept in flight.** See [`docs/MIGRATION_PLAN.md`](docs/MIGRATION_PLAN.md) for the phased plan and [`docs/SCHEMA.md`](docs/SCHEMA.md) for the target database schema.

## Repo layout

```
euroest/
├── .github/workflows/       CI/CD pipelines
├── data-inbox/              Access CSV exports (gitignored contents; local-only)
├── docs/
│   ├── MIGRATION_PLAN.md    14-phase migration plan
│   └── SCHEMA.md            Target Azure SQL schema
├── infra/
│   ├── bicep/               Azure infrastructure as code
│   └── sql/                 Schema DDL (001_initial_schema.sql, ...)
├── src/
│   ├── api/                 EuroEst.Api             (ASP.NET Core 8 Web API)
│   ├── domain/              EuroEst.Domain          (entities, business rules)
│   ├── data/                EuroEst.Data            (EF Core, migrations)
│   ├── migration/           EuroEst.Migration       (Access CSV → Azure SQL tool)
│   └── web/                 React + Vite SPA
└── tests/                   xUnit + Vitest + Playwright
```

## Stack

- **Backend**: ASP.NET Core 8 Web API, EF Core 8, Azure SQL Database
- **Frontend**: React 18 + TypeScript + Vite + Tailwind + shadcn/ui + TanStack Query + MSAL.js
- **Auth**: Microsoft Entra ID (Azure AD)
- **Files**: Azure Blob Storage
- **Hosting**: Azure App Service (Linux) + Azure Static Web Apps
- **Infra**: Bicep
- **CI/CD**: GitHub Actions

## Local development

**Prerequisites**: .NET 8 SDK, Node 20+, pnpm 9+, SQL Server LocalDB (or any SQL Server 2019+ / Azure SQL).

### Bootstrap a local database

```bash
# Requires sqlcmd on PATH
sqlcmd -S "(localdb)\MSSQLLocalDB" -d master -Q "IF DB_ID('EuroEst') IS NULL CREATE DATABASE EuroEst;"
sqlcmd -S "(localdb)\MSSQLLocalDB" -d EuroEst -i infra/sql/001_initial_schema.sql
```

### Run the API

```bash
cd src/api
dotnet run
# → https://localhost:5001
```

### Run the web

```bash
cd src/web
pnpm install
pnpm dev
# → http://localhost:5173
```

### Run the migration tool (loads data-inbox/*.csv into the local DB)

```bash
cd src/migration
dotnet run -- --source ../../data-inbox --target "Server=(localdb)\MSSQLLocalDB;Database=EuroEst;Trusted_Connection=True;"
```

## Contributing

Development happens on feature branches, PRs into `main`. See `docs/MIGRATION_PLAN.md` for the current phase and open work.
