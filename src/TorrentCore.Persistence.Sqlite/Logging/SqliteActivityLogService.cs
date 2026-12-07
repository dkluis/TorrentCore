#region

using System.Globalization;
using System.Text;
using Microsoft.Data.Sqlite;
using TorrentCore.Core.Diagnostics;

#endregion

namespace TorrentCore.Persistence.Sqlite.Logging;

public sealed class SqliteActivityLogService(string databaseFilePath, int maxEntryCount) : IActivityLogService
{
    private readonly SemaphoreSlim _initializationLock = new(1, 1);
    private volatile bool          _isInitialized;

    public async Task EnsureInitializedAsync(CancellationToken cancellationToken)
    {
        if (_isInitialized)
        {
            return;
        }

        await _initializationLock.WaitAsync(cancellationToken);

        try
        {
            if (_isInitialized)
            {
                return;
            }

            var directoryPath = Path.GetDirectoryName(databaseFilePath);
            if (!string.IsNullOrWhiteSpace(directoryPath))
            {
                Directory.CreateDirectory(directoryPath);
            }

            await using var connection = await SqliteConnectionFactory.OpenAsync(databaseFilePath, cancellationToken);
            await EnforceRetentionAsync(connection, cancellationToken);
            _isInitialized = true;
        }
        finally
        {
            _initializationLock.Release();
        }
    }

    public async Task WriteAsync(ActivityLogWriteRequest request, CancellationToken cancellationToken)
    {
        await EnsureInitializedAsync(cancellationToken);

        await using var connection = await SqliteConnectionFactory.OpenAsync(databaseFilePath, cancellationToken);

        var command = connection.CreateCommand();
        command.CommandText = """
                              INSERT INTO activity_logs (
                                  occurred_at_utc,
                                  level,
                                  category,
                                  event_type,
                                  message,
                                  torrent_id,
                                  service_instance_id,
                                  trace_id,
                                  details_json
                              )
                              VALUES (
                                  $occurred_at_utc,
                                  $level,
                                  $category,
                                  $event_type,
                                  $message,
                                  $torrent_id,
                                  $service_instance_id,
                                  $trace_id,
                                  $details_json
                              );
                              """;

        command.Parameters.AddWithValue(
            "$occurred_at_utc", DateTimeOffset.UtcNow.ToString("O", CultureInfo.InvariantCulture)
        );
        command.Parameters.AddWithValue("$level",      request.Level.ToString());
        command.Parameters.AddWithValue("$category",   request.Category);
        command.Parameters.AddWithValue("$event_type", request.EventType);
        command.Parameters.AddWithValue("$message",    request.Message);
        command.Parameters.AddWithValue("$torrent_id", request.TorrentId?.ToString() ?? (object) DBNull.Value);
        command.Parameters.AddWithValue(
            "$service_instance_id", request.ServiceInstanceId?.ToString() ?? (object) DBNull.Value
        );
        command.Parameters.AddWithValue("$trace_id",     request.TraceId     ?? (object) DBNull.Value);
        command.Parameters.AddWithValue("$details_json", request.DetailsJson ?? (object) DBNull.Value);

        await command.ExecuteNonQueryAsync(cancellationToken);
    }

    public async Task<IReadOnlyList<ActivityLogEntry>> GetRecentAsync(ActivityLogQuery query,
        CancellationToken                                                              cancellationToken)
    {
        await EnsureInitializedAsync(cancellationToken);

        // 0 asks for every matching row; any other value keeps the previous lower bound of one row.
        var returnsAllRows = query.Take == 0;
        var boundedTake = Math.Max(1, query.Take);

        await using var connection = await SqliteConnectionFactory.OpenAsync(databaseFilePath, cancellationToken);
        await EnforceRetentionAsync(connection, cancellationToken);

        var command = connection.CreateCommand();
        var sql = new StringBuilder(
            """
            SELECT
                log_entry_id,
                occurred_at_utc,
                level,
                category,
                event_type,
                message,
                torrent_id,
                service_instance_id,
                trace_id,
                details_json
            FROM activity_logs
            """
        );
        var filters = new List<string>();

        if (query.Level is not null)
        {
            filters.Add("level = $level");
            command.Parameters.AddWithValue("$level", query.Level.Value.ToString());
        }

        if (!string.IsNullOrWhiteSpace(query.Category))
        {
            filters.Add("category = $category");
            command.Parameters.AddWithValue("$category", query.Category);
        }

        if (!string.IsNullOrWhiteSpace(query.EventType))
        {
            filters.Add("event_type = $event_type");
            command.Parameters.AddWithValue("$event_type", query.EventType);
        }

        if (query.TorrentId is not null)
        {
            filters.Add("torrent_id = $torrent_id");
            command.Parameters.AddWithValue("$torrent_id", query.TorrentId.Value.ToString());
        }

        if (query.ServiceInstanceId is not null)
        {
            filters.Add("service_instance_id = $service_instance_id");
            command.Parameters.AddWithValue("$service_instance_id", query.ServiceInstanceId.Value.ToString());
        }

        if (query.FromUtc is not null)
        {
            filters.Add("occurred_at_utc >= $from_utc");
            command.Parameters.AddWithValue(
                "$from_utc", query.FromUtc.Value.ToString("O", CultureInfo.InvariantCulture)
            );
        }

        if (query.ToUtc is not null)
        {
            filters.Add("occurred_at_utc <= $to_utc");
            command.Parameters.AddWithValue("$to_utc", query.ToUtc.Value.ToString("O", CultureInfo.InvariantCulture));
        }

        if (filters.Count > 0)
        {
            sql.AppendLine();
            sql.Append("WHERE ");
            sql.Append(string.Join(" AND ", filters));
        }

        sql.AppendLine();
        sql.AppendLine("ORDER BY occurred_at_utc DESC, log_entry_id DESC");
        if (returnsAllRows)
        {
            sql.AppendLine(";");
        }
        else
        {
            sql.AppendLine("LIMIT $take;");
            command.Parameters.AddWithValue("$take", boundedTake);
        }

        command.CommandText = sql.ToString();

        var             results = new List<ActivityLogEntry>();
        await using var reader  = await command.ExecuteReaderAsync(cancellationToken);

        while (await reader.ReadAsync(cancellationToken))
        {
            results.Add(
                new ActivityLogEntry
                {
                    LogEntryId = reader.GetInt64(0),
                    OccurredAtUtc = DateTimeOffset.Parse(
                        reader.GetString(1), CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind
                    ),
                    Level             = Enum.Parse<ActivityLogLevel>(reader.GetString(2), true),
                    Category          = reader.GetString(3),
                    EventType         = reader.GetString(4),
                    Message           = reader.GetString(5),
                    TorrentId         = reader.IsDBNull(6) ? null : Guid.Parse(reader.GetString(6)),
                    ServiceInstanceId = reader.IsDBNull(7) ? null : Guid.Parse(reader.GetString(7)),
                    TraceId           = reader.IsDBNull(8) ? null : reader.GetString(8),
                    DetailsJson       = reader.IsDBNull(9) ? null : reader.GetString(9),
                }
            );
        }

        return results;
    }

    public async Task<int> CountAsync(CancellationToken cancellationToken)
    {
        await EnsureInitializedAsync(cancellationToken);

        await using var connection = await SqliteConnectionFactory.OpenAsync(databaseFilePath, cancellationToken);
        var command = connection.CreateCommand();
        command.CommandText = "SELECT COUNT(*) FROM activity_logs;";
        return Convert.ToInt32(await command.ExecuteScalarAsync(cancellationToken), CultureInfo.InvariantCulture);
    }

    public async Task<ActivityLogFilterOptions> GetFilterOptionsAsync(CancellationToken cancellationToken)
    {
        await EnsureInitializedAsync(cancellationToken);

        await using var connection = await SqliteConnectionFactory.OpenAsync(databaseFilePath, cancellationToken);
        await EnforceRetentionAsync(connection, cancellationToken);

        return new ActivityLogFilterOptions
        {
            Categories = await ReadDistinctTextValuesAsync(connection, "category", cancellationToken),
            EventTypes = await ReadDistinctTextValuesAsync(connection, "event_type", cancellationToken),
        };
    }

    public async Task<int> DeleteByTorrentIdAsync(Guid torrentId, CancellationToken cancellationToken)
    {
        await EnsureInitializedAsync(cancellationToken);

        await using var connection = await SqliteConnectionFactory.OpenAsync(databaseFilePath, cancellationToken);

        var command = connection.CreateCommand();
        command.CommandText = """
                              DELETE FROM activity_logs
                              WHERE torrent_id = $torrent_id;
                              """;
        command.Parameters.AddWithValue("$torrent_id", torrentId.ToString());

        return await command.ExecuteNonQueryAsync(cancellationToken);
    }

    public async Task<int> DeleteOrphanedTorrentLogsAsync(CancellationToken cancellationToken)
    {
        await EnsureInitializedAsync(cancellationToken);

        await using var connection = await SqliteConnectionFactory.OpenAsync(databaseFilePath, cancellationToken);

        var command = connection.CreateCommand();
        command.CommandText = """
                              DELETE FROM activity_logs
                              WHERE torrent_id IS NOT NULL
                                AND NOT EXISTS (
                                    SELECT 1
                                    FROM torrents
                                    WHERE torrents.torrent_id = activity_logs.torrent_id
                                );
                              """;

        return await command.ExecuteNonQueryAsync(cancellationToken);
    }

    public async Task<int> DeleteInactiveBeforeAsync(DateTimeOffset cutoffUtc,
        CancellationToken cancellationToken)
    {
        await EnsureInitializedAsync(cancellationToken);

        await using var connection = await SqliteConnectionFactory.OpenAsync(databaseFilePath, cancellationToken);

        var command = connection.CreateCommand();
        command.CommandText = """
                              DELETE FROM activity_logs
                              WHERE occurred_at_utc < $cutoff_utc
                                AND (
                                    torrent_id IS NULL
                                    OR NOT EXISTS (
                                        SELECT 1
                                        FROM torrents
                                        WHERE torrents.torrent_id = activity_logs.torrent_id
                                    )
                                );
                              """;
        command.Parameters.AddWithValue(
            "$cutoff_utc", cutoffUtc.ToUniversalTime().ToString("O", CultureInfo.InvariantCulture)
        );

        return await command.ExecuteNonQueryAsync(cancellationToken);
    }

    private async Task EnforceRetentionAsync(SqliteConnection connection, CancellationToken cancellationToken)
    {
        var boundedMaxEntryCount = Math.Max(100, maxEntryCount);
        var countCommand = connection.CreateCommand();
        countCommand.CommandText = "SELECT COUNT(*) FROM activity_logs;";
        var currentEntryCount = Convert.ToInt64(
            await countCommand.ExecuteScalarAsync(cancellationToken),
            CultureInfo.InvariantCulture
        );
        if (currentEntryCount <= boundedMaxEntryCount)
        {
            return;
        }

        var command = connection.CreateCommand();
        command.CommandText = """
                              DELETE FROM activity_logs
                              WHERE log_entry_id NOT IN (
                                  SELECT log_entry_id
                                  FROM activity_logs
                                  ORDER BY occurred_at_utc DESC, log_entry_id DESC
                                  LIMIT $retain_count
                              );
                              """;
        command.Parameters.AddWithValue("$retain_count", boundedMaxEntryCount);
        await command.ExecuteNonQueryAsync(cancellationToken);
    }

    private static async Task<IReadOnlyList<string>> ReadDistinctTextValuesAsync(SqliteConnection connection,
        string columnName, CancellationToken cancellationToken)
    {
        var command = connection.CreateCommand();
        command.CommandText =
                $"SELECT DISTINCT {columnName} FROM activity_logs " +
                $"WHERE {columnName} IS NOT NULL AND TRIM({columnName}) <> '' " +
                $"ORDER BY {columnName} COLLATE NOCASE;";

        var results = new List<string>();
        await using var reader = await command.ExecuteReaderAsync(cancellationToken);
        while (await reader.ReadAsync(cancellationToken))
        {
            results.Add(reader.GetString(0));
        }

        return results;
    }

}
