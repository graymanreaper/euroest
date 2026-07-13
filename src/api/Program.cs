// EuroEst.Api — Phase 2 scaffolding.
// A real implementation lands in Phase 4 (auth, EF Core wiring, endpoints).
// For now this is a minimal ASP.NET Core host with a health check so `dotnet run` works.

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

var app = builder.Build();

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.MapGet("/healthz", () => Results.Ok(new { status = "ok", phase = "scaffolding" }))
   .WithName("HealthCheck")
   .WithOpenApi();

app.Run();
