namespace TorrentCore.Core.Diagnostics;

public sealed class ActivityLogQuery
{
    /// <summary>Most recent rows to return; 0 returns every matching row (UI-001 slice 6).</summary>
    public int               Take              { get; init; } = 100;
    public ActivityLogLevel? Level             { get; init; }
    public string?           Category          { get; init; }
    public string?           EventType         { get; init; }
    public Guid?             TorrentId         { get; init; }
    public Guid?             ServiceInstanceId { get; init; }
    public DateTimeOffset?   FromUtc           { get; init; }
    public DateTimeOffset?   ToUtc             { get; init; }
}
