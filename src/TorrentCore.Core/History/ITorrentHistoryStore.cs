namespace TorrentCore.Core.History;

public interface ITorrentHistoryStore
{
    Task                  EnsureInitializedAsync(CancellationToken cancellationToken);
    Task<TorrentHistoryRecord?> GetAsync(Guid torrentId, CancellationToken cancellationToken);
    Task<IReadOnlyList<TorrentHistoryRecord>> ListAsync(CancellationToken cancellationToken);
    Task<TorrentHistoryFilterOptions> GetFilterOptionsAsync(CancellationToken cancellationToken);
    /// <summary>The number of History records, for the Dashboard (UI-001 slice 11).</summary>
    Task<int>             CountAsync(CancellationToken cancellationToken);
    Task<bool>            TryInsertAsync(TorrentHistoryRecord record, CancellationToken cancellationToken);
    Task                  InsertAsync(TorrentHistoryRecord record, CancellationToken cancellationToken);
    Task                  UpdateAsync(TorrentHistoryRecord record, CancellationToken cancellationToken);
    Task<int>             DeleteInactiveBeforeAsync(DateTimeOffset cutoffUtc, CancellationToken cancellationToken);
}
