#region

using System.Text.Json;
using TorrentCore.Core.Diagnostics;
using TorrentCore.Core.Torrents;
using TorrentCore.Persistence.Sqlite.Configuration;
using TorrentCore.Persistence.Sqlite.Schema;

#endregion

namespace TorrentCore.Service.Configuration;

public sealed class SqlitePersistenceInitializer(ResolvedTorrentCoreServicePaths servicePaths,
    SqliteSchemaMigrator sqliteSchemaMigrator, SqliteRuntimeSettingsStore runtimeSettingsStore,
    IActivityLogService activityLogService, ITorrentStateStore torrentStateStore) : IHostedService
{
    public async Task StartAsync(CancellationToken cancellationToken)
    {
        await sqliteSchemaMigrator.ApplyMigrationsAsync(cancellationToken);
        await activityLogService.EnsureInitializedAsync(cancellationToken);
        await runtimeSettingsStore.EnsureInitializedAsync(cancellationToken);
        await torrentStateStore.EnsureInitializedAsync(cancellationToken);

        await activityLogService.WriteAsync(
            new ActivityLogWriteRequest
            {
                Level     = ActivityLogLevel.Information,
                Category  = "startup",
                EventType = "service.persistence.ready",
                Message   = "SQLite persistence is initialized.",
                DetailsJson = JsonSerializer.Serialize(new { servicePaths.DatabaseFilePath }),
            }, cancellationToken
        );
    }

    public Task StopAsync(CancellationToken cancellationToken) { return Task.CompletedTask; }
}
