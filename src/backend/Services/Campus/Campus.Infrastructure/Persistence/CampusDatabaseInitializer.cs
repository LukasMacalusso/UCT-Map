using System;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Storage;
using Microsoft.Extensions.Logging;
using Npgsql;

namespace Campus.Infrastructure.Persistence;

public sealed class CampusDatabaseInitializer(
    CampusDbContext context,
    ILogger<CampusDatabaseInitializer> logger)
{
    private const long InitializationLockKey = 7_139_002;
    private static readonly TimeSpan LockRetryDelay = TimeSpan.FromSeconds(2);

    public async Task InitializeAsync(int lockTimeoutSeconds = 120, CancellationToken cancellationToken = default)
    {
        if (!context.Database.IsRelational())
        {
            await CampusDbContextSeed.SeedAsync(context);
            return;
        }

        var databaseCreator = context.GetService<IRelationalDatabaseCreator>();
        if (!await databaseCreator.ExistsAsync(cancellationToken))
        {
            try
            {
                await databaseCreator.CreateAsync(cancellationToken);
            }
            catch (PostgresException ex) when (ex.SqlState == PostgresErrorCodes.DuplicateDatabase)
            {
                logger.LogInformation("Campus database was already created by another instance.");
            }
        }

        var lockAcquired = false;
        await context.Database.OpenConnectionAsync(cancellationToken);
        try
        {
            if (context.Database.IsNpgsql())
            {
                await AcquireLockAsync(lockTimeoutSeconds, cancellationToken);
                lockAcquired = true;
            }

            var pending = (await context.Database.GetPendingMigrationsAsync(cancellationToken)).ToArray();
            if (pending.Length > 0)
            {
                logger.LogInformation("Applying {Count} Campus migration(s): {Migrations}", pending.Length, string.Join(", ", pending));
                await context.Database.MigrateAsync(cancellationToken);
            }

            await CampusDbContextSeed.SeedAsync(context);
        }
        finally
        {
            if (lockAcquired)
            {
                await context.Database
                    .SqlQuery<bool>($"SELECT pg_advisory_unlock({InitializationLockKey}) AS \"Value\"")
                    .SingleAsync(CancellationToken.None);
            }

            await context.Database.CloseConnectionAsync();
        }
    }

    private async Task AcquireLockAsync(int lockTimeoutSeconds, CancellationToken cancellationToken)
    {
        var deadline = DateTime.UtcNow.AddSeconds(Math.Max(1, lockTimeoutSeconds));
        while (true)
        {
            var acquired = await context.Database
                .SqlQuery<bool>($"SELECT pg_try_advisory_lock({InitializationLockKey}) AS \"Value\"")
                .SingleAsync(cancellationToken);
            if (acquired) return;
            if (DateTime.UtcNow >= deadline) throw new TimeoutException("Timed out waiting for the Campus migration lock.");
            await Task.Delay(LockRetryDelay, cancellationToken);
        }
    }
}
