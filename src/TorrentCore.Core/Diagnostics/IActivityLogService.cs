namespace TorrentCore.Core.Diagnostics;

public interface IActivityLogService
{
    Task EnsureInitializedAsync(CancellationToken cancellationToken);
    Task WriteAsync(ActivityLogWriteRequest request, CancellationToken cancellationToken);
    Task<IReadOnlyList<ActivityLogEntry>> GetRecentAsync(ActivityLogQuery query, CancellationToken cancellationToken);
    Task<ActivityLogFilterOptions> GetFilterOptionsAsync(CancellationToken cancellationToken);
    /// <summary>The number of rows in the activity log, for the Dashboard (UI-001 slice 11).</summary>
    Task<int> CountAsync(CancellationToken cancellationToken);
    Task<int> DeleteByTorrentIdAsync(Guid torrentId, CancellationToken cancellationToken);
    Task<int> DeleteOrphanedTorrentLogsAsync(CancellationToken cancellationToken);
    Task<int> DeleteInactiveBeforeAsync(DateTimeOffset cutoffUtc, CancellationToken cancellationToken);
}
