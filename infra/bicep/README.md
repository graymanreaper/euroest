# infra/bicep

Azure infrastructure as code. **Not deployable yet** — this is a Phase 2 placeholder. Real resources (App Service, SQL, Storage, Key Vault, App Insights) land in Phase 10.

## Planned modules

- `main.bicep` — root composition
- `sql.bicep` — Azure SQL Server + database + firewall
- `storage.bicep` — Storage account + blob containers (`photos`, `imports`, `exports`, `deleted`)
- `appservice.bicep` — App Service Plan + Web App (API) + Static Web App (SPA)
- `keyvault.bicep` — Key Vault + access policies
- `insights.bicep` — Log Analytics workspace + App Insights
