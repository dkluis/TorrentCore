using System.Text.Json;
using TorrentCore.Service.Infrastructure;

namespace TorrentCore.Service.Tests;

public sealed class ProductionLoggingConfigurationTests
{
    [Fact]
    public void ProductionHost_UsesWarningConsoleBaselineWithUtcTimestamps()
    {
        using var document =
                JsonDocument.Parse(File.ReadAllText(GetRepositoryPath("src/TorrentCore.ServiceHost/appsettings.json")));
        var logging = document.RootElement.GetProperty("Logging");

        Assert.Equal("Warning", logging.GetProperty("LogLevel").GetProperty("Default").GetString());

        var console = logging.GetProperty("Console");
        Assert.Equal("simple", console.GetProperty("FormatterName").GetString());

        var formatterOptions = console.GetProperty("FormatterOptions");
        Assert.False(formatterOptions.GetProperty("SingleLine").GetBoolean());
        Assert.Equal("yyyy-MM-ddTHH:mm:ss.fffK ", formatterOptions.GetProperty("TimestampFormat").GetString());
        Assert.True(formatterOptions.GetProperty("UseUtcTimestamp").GetBoolean());
    }

    [Fact]
    public void DevelopmentHost_RetainsInformationConsoleBaseline()
    {
        using var document = JsonDocument.Parse(
            File.ReadAllText(GetRepositoryPath("src/TorrentCore.ServiceHost/appsettings.Development.json"))
        );

        Assert.Equal(
            "Information",
            document.RootElement
                    .GetProperty("Logging")
                    .GetProperty("LogLevel")
                    .GetProperty("Default")
                    .GetString()
        );
    }

    [Fact]
    public void FatalProcessMarker_IncludesUtcTimestampAndExceptionContext()
    {
        var writer = new StringWriter();
        var occurredAtUtc = new DateTimeOffset(2026, 7, 27, 8, 30, 57, TimeSpan.Zero);

        ProcessFatalExceptionDiagnostics.WriteMarker(
            writer,
            occurredAtUtc,
            1234,
            isTerminating: true,
            new InvalidOperationException("peer exchange failed")
        );

        var marker = writer.ToString();
        Assert.Contains("[2026-07-27T08:30:57.0000000+00:00]", marker, StringComparison.Ordinal);
        Assert.Contains("ProcessId=1234", marker, StringComparison.Ordinal);
        Assert.Contains("IsTerminating=True", marker, StringComparison.Ordinal);
        Assert.Contains("ExceptionType=System.InvalidOperationException", marker, StringComparison.Ordinal);
        Assert.Contains("Message=peer exchange failed", marker, StringComparison.Ordinal);
    }

    [Fact]
    public void ApplicationSource_DoesNotUseILogger()
    {
        // Operator-visible logging goes through IActivityLogService. ILogger output never reaches the Logs view.
        var sourceRoot = GetRepositoryPath("src");
        var offenders = Directory.EnumerateFiles(sourceRoot, "*.*", SearchOption.AllDirectories)
                                 .Where(path => path.EndsWith(".cs", StringComparison.Ordinal) ||
                                                path.EndsWith(".razor", StringComparison.Ordinal))
                                 .Where(path => !path.Contains($"{Path.DirectorySeparatorChar}bin{Path.DirectorySeparatorChar}") &&
                                                !path.Contains($"{Path.DirectorySeparatorChar}obj{Path.DirectorySeparatorChar}"))
                                 .Where(path => File.ReadAllText(path).Contains("ILogger", StringComparison.Ordinal))
                                 .Select(path => Path.GetRelativePath(sourceRoot, path))
                                 .ToArray();

        Assert.Empty(offenders);
    }

    private static string GetRepositoryPath(string relativePath)
    {
        var directory = new DirectoryInfo(AppContext.BaseDirectory);
        while (directory is not null && !File.Exists(Path.Combine(directory.FullName, "TorrentCore.sln")))
        {
            directory = directory.Parent;
        }

        Assert.NotNull(directory);
        return Path.Combine(directory.FullName, relativePath);
    }
}
