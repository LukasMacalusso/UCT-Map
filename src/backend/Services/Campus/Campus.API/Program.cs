using System;
using System.Collections.Generic;
using System.Text;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Builder;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.IdentityModel.Tokens;
using Campus.Infrastructure.Persistence;
using Campus.Infrastructure.Persistence.Repositories;
using Campus.Domain.Interfaces;
using Campus.Application.Handlers;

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
    var migrationConnectionString = builder.Configuration.GetConnectionString("CampusDbMigrations");
    if (!string.IsNullOrWhiteSpace(migrationConnectionString))
    {
        builder.Configuration["ConnectionStrings:CampusDb"] = migrationConnectionString;
    }
}

builder.Services.AddDbContext<CampusDbContext>(options =>
    options.UseNpgsql(builder.Configuration.GetConnectionString("CampusDb")));
builder.Services.AddScoped<CampusDatabaseInitializer>();

if (migrateOnly)
{
    await using var migrationHost = builder.Build();
    return await InitializeDatabaseAsync(migrationHost.Services, migrationHost.Configuration, migrationHost.Logger) ? 0 : 1;
}

builder.Services.AddControllers();
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

var jwtKey = builder.Configuration["JwtConfig:Key"]
    ?? throw new InvalidOperationException("JWT setting 'JwtConfig:Key' was not found.");
var jwtIssuer = builder.Configuration["JwtConfig:Issuer"] ?? "https://identity-api";
var jwtAudience = builder.Configuration["JwtConfig:Audience"] ?? "api-gateway";

builder.Services.AddAuthentication(options =>
    {
        options.DefaultAuthenticateScheme = JwtBearerDefaults.AuthenticationScheme;
        options.DefaultChallengeScheme = JwtBearerDefaults.AuthenticationScheme;
        options.DefaultScheme = JwtBearerDefaults.AuthenticationScheme;
    })
    .AddJwtBearer(options =>
    {
        options.RequireHttpsMetadata = false;
        options.SaveToken = true;
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidIssuer = jwtIssuer,
            ValidAudience = jwtAudience,
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey)),
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            RoleClaimType = System.Security.Claims.ClaimTypes.Role
        };
    });

builder.Services.AddAuthorization();

// DI Registrations
builder.Services.AddScoped(typeof(IGenericRepository<>), typeof(GenericRepository<>));
builder.Services.AddScoped<ICampusRepository, CampusRepository>();
builder.Services.AddScoped<CampusHandler>();
builder.Services.AddScoped<BuildingHandler>();
builder.Services.AddScoped<CategoryHandler>();
builder.Services.AddScoped<RoomHandler>();
builder.Services.AddScoped<StructureHandler>();

var app = builder.Build();

if (app.Configuration.GetValue("Database:ApplyMigrationsOnStartup", true))
{
    if (!await InitializeDatabaseAsync(app.Services, app.Configuration, app.Logger))
    {
        throw new InvalidOperationException("Campus database initialization failed. See the previous log entries.");
    }
}
else
{
    app.Logger.LogInformation(
        "Database:ApplyMigrationsOnStartup is disabled. Run `dotnet Campus.API.dll {Argument}` as a release step.",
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
        await scope.ServiceProvider.GetRequiredService<CampusDatabaseInitializer>().InitializeAsync(lockTimeout);
        return true;
    }
    catch (Exception exception)
    {
        logger.LogCritical(exception, "Campus database initialization failed.");
        return false;
    }
}

public partial class Program { }
