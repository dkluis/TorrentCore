namespace TorrentCore.Contracts.Torrents;

public sealed class TorrentDetailDto
{
    public required Guid               TorrentId                          { get; init; }
    public required string             Name                               { get; init; }
    public          string?            CategoryKey                        { get; init; }
    public required TorrentState       State                              { get; init; }
    public required string             MagnetUri                          { get; init; }
    public          string?            InfoHash                           { get; init; }
    public required string             SavePath                           { get; init; }
    public required double             ProgressPercent                    { get; init; }
    public required long               DownloadedBytes                    { get; init; }
    public          long?              TotalBytes                         { get; init; }
    public required long               DownloadRateBytesPerSecond         { get; init; }
    public required long               UploadRateBytesPerSecond           { get; init; }
    public required int                TrackerCount                       { get; init; }
    public required int                ConnectedPeerCount                 { get; init; }
    public          TorrentWaitReason? WaitReason                         { get; init; }
    public          int?               QueuePosition                      { get; init; }
    public          int?               PriorityQueuePosition              { get; init; }
    public          int?               HeldQueuePosition                  { get; init; }
    public required bool               IsQueueHeld                        { get; init; }
    public          DateTimeOffset?    DownloadNoProgressStartedAtUtc     { get; init; }
    public          DateTimeOffset?    DownloadLastYieldedAtUtc           { get; init; }
    public required bool               IsDownloadYielded                  { get; init; }
    public required DateTimeOffset     AddedAtUtc                         { get; init; }
    public          DateTimeOffset?    CompletedAtUtc                     { get; init; }
    public          DateTimeOffset?    LastActivityAtUtc                  { get; init; }
    public          string?            CompletionCallbackState            { get; init; }
    public          string?            CompletionCallbackStateLabel      { get; init; }
    public          DateTimeOffset?    CompletionCallbackPendingSinceUtc  { get; init; }
    public          DateTimeOffset?    CompletionCallbackInvokedAtUtc     { get; init; }
    public          string?            CompletionCallbackFinalPayloadPath { get; init; }
    public          string?            CompletionCallbackPendingReason    { get; init; }
    public          string?            CompletionCallbackLastError        { get; init; }
    public          CompletionCallbackFeedbackDto? CompletionCallbackFeedback { get; init; }
    public          string?            ErrorMessage                       { get; init; }
    public required bool               CanRefreshMetadata                 { get; init; }
    public required bool               CanRetryCompletionCallback         { get; init; }
    public required bool               CanPause                           { get; init; }
    public required bool               CanResume                          { get; init; }
    public required bool               CanMakeNext                        { get; init; }
    public required bool               CanHold                            { get; init; }
    public required bool               CanReleaseHold                     { get; init; }
    public required bool               CanResumeNext                      { get; init; }
    public required bool               CanResumeOnHold                    { get; init; }
    public required bool               CanRemove                          { get; init; }
    public required bool               CanResetMetadataSession           { get; init; }
    public          string?            PauseUnavailableReason            { get; init; }
    public          string?            ResumeUnavailableReason           { get; init; }
    public          string?            MakeNextUnavailableReason         { get; init; }
    public          string?            HoldUnavailableReason             { get; init; }
    public          string?            ReleaseHoldUnavailableReason      { get; init; }
    public          string?            ResumeNextUnavailableReason       { get; init; }
    public          string?            ResumeOnHoldUnavailableReason     { get; init; }
    public          string?            RefreshMetadataUnavailableReason  { get; init; }
    public          string?            ResetMetadataSessionUnavailableReason { get; init; }
    public          string?            RetryCompletionCallbackUnavailableReason { get; init; }
    public          string?            RemoveUnavailableReason           { get; init; }
}
