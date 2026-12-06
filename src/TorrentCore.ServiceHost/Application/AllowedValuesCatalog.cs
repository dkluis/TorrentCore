#region

using TorrentCore.Contracts.History;
using TorrentCore.Contracts.Parameters;
using TorrentCore.Core.Diagnostics;
using TorrentCore.Service.Configuration;
using ContractTorrentState = TorrentCore.Contracts.Torrents.TorrentState;

#endregion

namespace TorrentCore.Service.Application;

/// <summary>
/// The allowed-value lists the Service offers to the operator UIs (UI-001 A-01). Values come from the Service's own
/// enums; the setting labels are the operator wording the UIs showed before (agreed 2026-12-06).
/// </summary>
internal static class AllowedValuesCatalog
{
    private static readonly IReadOnlyDictionary<SeedingStopMode, string> SeedingStopModeLabels =
        new Dictionary<SeedingStopMode, string>
        {
            [SeedingStopMode.Unlimited]            = "Unlimited",
            [SeedingStopMode.StopImmediately]      = "Stop immediately",
            [SeedingStopMode.StopAfterRatio]       = "Stop after ratio",
            [SeedingStopMode.StopAfterTime]        = "Stop after time",
            [SeedingStopMode.StopAfterRatioOrTime] = "Stop after ratio or time",
        };

    private static readonly IReadOnlyDictionary<CompletedTorrentCleanupMode, string> CleanupModeLabels =
        new Dictionary<CompletedTorrentCleanupMode, string>
        {
            [CompletedTorrentCleanupMode.Never]                 = "Never",
            [CompletedTorrentCleanupMode.AfterCompletedMinutes] = "After completion delay",
        };

    private static readonly IReadOnlyDictionary<TorrentEncryptionMode, string> EncryptionModeLabels =
        new Dictionary<TorrentEncryptionMode, string>
        {
            [TorrentEncryptionMode.PlainTextPreferred] = "Plain text preferred",
            [TorrentEncryptionMode.EncryptedPreferred] = "Encrypted preferred",
            [TorrentEncryptionMode.EncryptedRequired]  = "Encrypted required",
        };

    private static readonly IReadOnlyDictionary<ExpressVpnAutomaticRecoveryMode, string> VpnRecoveryModeLabels =
        new Dictionary<ExpressVpnAutomaticRecoveryMode, string>
        {
            [ExpressVpnAutomaticRecoveryMode.Disabled]             = "Disabled",
            [ExpressVpnAutomaticRecoveryMode.DirectIspOnly]        = "Direct ISP only",
            [ExpressVpnAutomaticRecoveryMode.AnyValidationFailure] = "Any validation failure",
        };

    public static AllowedValuesDto Create()
    {
        return new AllowedValuesDto
        {
            TorrentStates = Enum.GetNames<ContractTorrentState>(),
            LogLevels = Enum.GetValues<ActivityLogLevel>()
                            .Select(level => new AllowedLogLevelDto { Value = (int) level, Name = level.ToString() })
                            .ToArray(),
            HistoryOutcomes              = Enum.GetNames<TorrentHistoryOutcome>(),
            SeedingStopModes             = Choices(SeedingStopModeLabels),
            CompletedTorrentCleanupModes = Choices(CleanupModeLabels),
            EngineEncryptionModes        = Choices(EncryptionModeLabels),
            VpnRecoveryModes             = Choices(VpnRecoveryModeLabels),
        };
    }

    // Every enum value must have a label; a value added without one fails here (and in the tests) instead of
    // reaching the operator as a code.
    private static AllowedValueChoiceDto[] Choices<TEnum>(IReadOnlyDictionary<TEnum, string> labels)
        where TEnum : struct, Enum
    {
        return Enum.GetValues<TEnum>()
                   .Select(value => new AllowedValueChoiceDto
                       {
                           Value = value.ToString(),
                           Label = labels.TryGetValue(value, out var label)
                               ? label
                               : throw new InvalidOperationException(
                                   $"Allowed value '{typeof(TEnum).Name}.{value}' has no operator label."),
                       }
                   )
                   .ToArray();
    }
}
