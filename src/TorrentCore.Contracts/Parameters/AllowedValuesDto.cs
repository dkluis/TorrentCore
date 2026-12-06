namespace TorrentCore.Contracts.Parameters;

/// <summary>
/// The lists of allowed values the operator UIs offer, so they keep no copies of their own (UI-001 A-01).
/// </summary>
public sealed class AllowedValuesDto
{
    public required IReadOnlyList<string>               TorrentStates                { get; init; }
    public required IReadOnlyList<AllowedLogLevelDto>    LogLevels                    { get; init; }
    public required IReadOnlyList<string>               HistoryOutcomes              { get; init; }
    public required IReadOnlyList<AllowedValueChoiceDto> SeedingStopModes             { get; init; }
    public required IReadOnlyList<AllowedValueChoiceDto> CompletedTorrentCleanupModes { get; init; }
    public required IReadOnlyList<AllowedValueChoiceDto> EngineEncryptionModes        { get; init; }
    public required IReadOnlyList<AllowedValueChoiceDto> VpnRecoveryModes             { get; init; }
}

/// <summary>A setting value as the Service stores it, with the label shown to the operator.</summary>
public sealed class AllowedValueChoiceDto
{
    public required string Value { get; init; }
    public required string Label { get; init; }
}

/// <summary>An activity log level: the number the Logs query takes and the name shown to the operator.</summary>
public sealed class AllowedLogLevelDto
{
    public required int    Value { get; init; }
    public required string Name  { get; init; }
}
