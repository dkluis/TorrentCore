namespace TorrentCore.Contracts;

public sealed class ServiceProblemDetailsDto
{
    public string? Type     { get; init; }
    public string? Title    { get; init; }
    public int?    Status   { get; init; }
    public string? Detail   { get; init; }
    public string? Instance { get; init; }
    public string? Code     { get; init; }
    public string? Target   { get; init; }
    public string? TraceId  { get; init; }
    public IReadOnlyDictionary<string, string[]>? Errors { get; init; }

    /// <summary>For <c>duplicate_magnet</c>: the torrent already on this host with the same info hash.</summary>
    public Guid? ExistingTorrentId { get; init; }

    /// <summary>For <c>duplicate_magnet</c>: that torrent's state, when it could still be read.</summary>
    public Torrents.TorrentState? ExistingTorrentState { get; init; }
}
