// EuroEst.Migration — Phase 2 scaffolding.
//
// Real implementation lands in Phase 3:
//   - Read CSVs from --source (data-inbox/*.csv)
//   - Convert to schema in docs/SCHEMA.md
//   - Bulk-insert into --target SQL Server with IDENTITY_INSERT ON
//   - Walk file share, upload to --blob-container, populate EstPhotos.BlobPath
//   - Produce a validation report (row counts, orphan detection)
//
// Today the tool just prints its args so the project builds and runs.

using Microsoft.Extensions.Configuration;

var config = new ConfigurationBuilder()
    .AddCommandLine(args, new Dictionary<string, string>
    {
        ["--source"] = "Source",
        ["--target"] = "Target",
        ["--dry-run"] = "DryRun",
    })
    .Build();

var source = config["Source"] ?? "data-inbox";
var target = config["Target"] ?? "Server=(localdb)\\MSSQLLocalDB;Database=EuroEst;Trusted_Connection=True;TrustServerCertificate=True;";
var dryRun = !string.Equals(config["DryRun"], "false", StringComparison.OrdinalIgnoreCase);

Console.WriteLine("EuroEst.Migration — scaffolding");
Console.WriteLine($"  Source:  {Path.GetFullPath(source)}");
Console.WriteLine($"  Target:  {target}");
Console.WriteLine($"  DryRun:  {dryRun}");
Console.WriteLine();
Console.WriteLine("Real migration logic lands in Phase 3.");

return 0;
