using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.IdentityModel.Tokens;
using Schedule.Infrastructure.Persistence;
using Schedule.Infrastructure;

const string MigrateArgument = "--migrate";

var migrateOnly = false;
var hostArguments = new List<string>();
foreach (var argument in args)
{
    if (string.Equals(argument, MigrateArgument, StringComparison.OrdinalIgnoreCase))
    {
        migrateOnly = true;
        continue;
    }

    hostArguments.Add(argument);
}

var builder = WebApplication.CreateBuilder(hostArguments.ToArray());

if (migrateOnly)
{
    var migrationConnectionString = builder.Configuration.GetConnectionString("ScheduleDbMigrations");
    if (!string.IsNullOrWhiteSpace(migrationConnectionString))
    {
        builder.Configuration["ConnectionStrings:ScheduleDb"] = migrationConnectionString;
    }
}

builder.Services.AddInfrastructure(builder.Configuration);

if (migrateOnly)
{
    await using var migrationHost = builder.Build();
    return await InitializeDatabaseAsync(migrationHost.Services, migrationHost.Configuration, migrationHost.Logger) ? 0 : 1;
}

string GetJwtSetting(string name) => builder.Configuration[$"JwtConfig:{name}"]
    ?? throw new InvalidOperationException($"JWT setting 'JwtConfig:{name}' was not found.");

builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.MapInboundClaims = false;
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            ValidIssuer = GetJwtSetting("Issuer"),
            ValidAudience = GetJwtSetting("Audience"),
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(GetJwtSetting("Key"))),
            RoleClaimType = "role"
        };
    });
builder.Services.AddAuthorization();
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();
builder.Services.AddControllers();

var app = builder.Build();

if (app.Configuration.GetValue("Database:ApplyMigrationsOnStartup", true))
{
    if (!await InitializeDatabaseAsync(app.Services, app.Configuration, app.Logger))
    {
        throw new InvalidOperationException("Schedule database initialization failed. See the previous log entries.");
    }
}
else
{
    app.Logger.LogInformation(
        "Database:ApplyMigrationsOnStartup is disabled. Run `dotnet Schedule.API.dll {Argument}` as a release step.",
        MigrateArgument);
}

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.UseAuthentication();
app.UseAuthorization();
app.MapControllers();

app.Run();
return 0;

static async Task<bool> InitializeDatabaseAsync(IServiceProvider services, IConfiguration configuration, ILogger logger)
{
    try
    {
        var lockTimeout = configuration.GetValue("Database:MigrationLockTimeoutSeconds", 120);
        await using var scope = services.CreateAsyncScope();
        await scope.ServiceProvider.GetRequiredService<ScheduleDatabaseInitializer>().InitializeAsync(lockTimeout);
        return true;
    }
    catch (Exception exception)
    {
        logger.LogCritical(exception, "Schedule database initialization failed.");
        return false;
    }
}

public partial class Program
{
}
