namespace TorrentCore.Contracts.History;

public sealed class TorrentHistoryQueryRequest
{
    public bool IncludePayloadRejection { get; init; }
    public string? RejectionReason { get; init; }
    public Guid?                  TorrentId   { get; init; }
    public string?                TorrentName { get; init; }
    public string?                CategoryKey { get; init; }
    public string?                State       { get; init; }
    public TorrentHistoryOutcome? Outcome     { get; init; }
    public bool?                  Removed     { get; init; }
    public DateOnly?              FromDate    { get; init; }
    public DateOnly?              ToDate      { get; init; }
    /// <summary>Last update at or after this instant (UI-001 slice 6: Native filters History to the second).</summary>
    public DateTimeOffset?        FromUtc     { get; init; }
    /// <summary>Last update at or before this instant.</summary>
    public DateTimeOffset?        ToUtc       { get; init; }
    public int?                   Take        { get; init; }
}
