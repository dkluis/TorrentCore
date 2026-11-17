#region

using TorrentCore.Contracts.Torrents;

#endregion

namespace TorrentCore.Core.Torrents;

public sealed class TorrentSnapshot
{
    public required Guid                            TorrentId                         { get; init; }
    public required string                          Name                              { get; set; }
    public          string?                         CategoryKey                       { get; set; }
    public          string?                         CompletionCallbackLabel           { get; set; }
    public          bool                            InvokeCompletionCallback          { get; set; }
    public          TorrentCompletionCallbackState? CompletionCallbackState           { get; set; }
    public          DateTimeOffset?                 CompletionCallbackPendingSinceUtc { get; set; }
    public          DateTimeOffset?                 CompletionCallbackInvokedAtUtc    { get; set; }
    public          string?                         CompletionCallbackLastError       { get; set; }
    public          DateTimeOffset?                 CompletionCallbackFeedbackReceivedAtUtc { get; set; }
    public          string?                         CompletionCallbackFeedbackJson    { get; set; }
    public required TorrentState                    State                             { get; set; }
    public required TorrentDesiredState             DesiredState                      { get; set; }
    public required string                          MagnetUri                         { get; init; }
    public          string?                         InfoHash                          { get; init; }
    public          string?                         DownloadRootPath                  { get; set; }
    public required string                          SavePath                          { get; set; }
    public required double                          ProgressPercent                   { get; set; }
    public required long                            DownloadedBytes                   { get; set; }
    public required long                            UploadedBytes                     { get; set; }
    public          long?                           TotalBytes                        { get; set; }
    public required long                            DownloadRateBytesPerSecond        { get; set; }
    public required long                            UploadRateBytesPerSecond          { get; set; }
    public required int                             TrackerCount                      { get; set; }
    public required int                             ConnectedPeerCount                { get; set; }
    public required DateTimeOffset                  AddedAtUtc                        { get; init; }
    public          long?                           OrdinaryQueueOrder                { get; set; }
    public          long?                           PriorityQueueOrder                { get; set; }
    public          int?                            PriorityMetadataAttemptsRemaining { get; set; }
    public          bool                            IsQueueHeld                       { get; set; }
    public          DateTimeOffset?                 CompletedAtUtc                    { get; set; }
    public          DateTimeOffset?                 SeedingStartedAtUtc               { get; set; }
    public          DateTimeOffset?                 SeedingPolicyAppliedAtUtc         { get; set; }
    public          DateTimeOffset?                 DownloadColdSinceUtc              { get; set; }
    public          DateTimeOffset?                 DownloadNoProgressStartedAtUtc    { get; set; }
    public          DateTimeOffset?                 DownloadLastYieldedAtUtc           { get; set; }
    public          bool                            IsDownloadYielded                  { get; set; }
    public          DateTimeOffset?                 MetadataResolutionAttemptStartedAtUtc { get; set; }
    public          DateTimeOffset?                 MetadataResolutionLastYieldedAtUtc { get; set; }
    public          DateTimeOffset?                 LastActivityAtUtc                 { get; set; }
    public          string?                         ErrorMessage                      { get; set; }

    /// <summary>Returns a shallow copy; every member is a value or an immutable string.</summary>
    public TorrentSnapshot Clone() => (TorrentSnapshot) MemberwiseClone();
}
