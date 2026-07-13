// EuroEst SPA — Phase 2 scaffolding.
// Real screens (login, dashboard, estimates, tariff, imports, reports) land in Phase 12.

export function App() {
  return (
    <main className="min-h-screen bg-slate-50 text-slate-900 p-8">
      <div className="max-w-2xl mx-auto">
        <h1 className="text-2xl font-semibold mb-2">EuroEst</h1>
        <p className="text-slate-600 mb-6">
          Eurotainer estimating app — scaffolding is up. Real UI lands in Phase 12
          of <code>docs/MIGRATION_PLAN.md</code>.
        </p>
        <div className="rounded border border-slate-200 bg-white p-4">
          <p className="text-sm text-slate-500">Status</p>
          <p className="font-mono text-sm">
            phase: scaffolding · api: <code>/api/healthz</code> · db: not connected
          </p>
        </div>
      </div>
    </main>
  );
}
