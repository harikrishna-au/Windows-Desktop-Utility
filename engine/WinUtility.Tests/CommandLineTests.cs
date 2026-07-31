using WinUtility.Engine.Core;
using WinUtility.Engine.Core.Ipc.Transport;
using WinUtility.Engine.Core.Logging;

namespace WinUtility.Tests;

public class CommandLineTests
{
    [Fact]
    public void DefaultsToAPipeWithAGeneratedName()
    {
        Assert.True(CommandLineOptions.TryParse([], out CommandLineOptions? options, out string? error));
        Assert.Null(error);
        Assert.Equal(TransportKind.Pipe, options.Transport);
        Assert.NotEmpty(options.PipeName);
        Assert.Equal(CommandLineOptions.DefaultIdleTimeoutMs, options.IdleTimeoutMs);
        Assert.Equal(LogLevel.Information, options.LogLevel);
    }

    [Fact]
    public void GeneratedPipeNamesAreUnguessableAndUnique()
    {
        var names = new HashSet<string>(StringComparer.Ordinal);
        for (int i = 0; i < 200; i++)
        {
            string name = NamedPipeTransport.CreateRandomPipeName();
            Assert.True(names.Add(name));
            // 16 random bytes, hex encoded.
            Assert.Equal(32, name.Length - (OperatingSystem.IsWindows()
                ? NamedPipeTransport.NamePrefix.Length
                : NamedPipeTransport.UnixNamePrefix.Length));
        }
    }

    [Fact]
    public void ParsesEveryOption()
    {
        Assert.True(
            CommandLineOptions.TryParse(
                [
                    "--transport", "stdio",
                    "--log-level", "debug",
                    "--log-file", "/tmp/engine.log",
                    "--ready-file", "/tmp/ready.json",
                    "--idle-timeout-ms", "1234",
                ],
                out CommandLineOptions? options,
                out string? error));

        Assert.Null(error);
        Assert.Equal(TransportKind.Stdio, options.Transport);
        Assert.Equal(LogLevel.Debug, options.LogLevel);
        Assert.Equal("/tmp/engine.log", options.LogFilePath);
        Assert.Equal("/tmp/ready.json", options.ReadyFilePath);
        Assert.Equal(1234, options.IdleTimeoutMs);
    }

    [Theory]
    [InlineData("--transport")]
    [InlineData("--pipe-name")]
    [InlineData("--idle-timeout-ms")]
    public void RejectsAFlagWithoutItsValue(string flag)
    {
        Assert.False(CommandLineOptions.TryParse([flag], out _, out string? error));
        Assert.Contains("requires a value", error, StringComparison.Ordinal);
    }

    [Fact]
    public void RejectsAnUnknownTransport()
    {
        Assert.False(CommandLineOptions.TryParse(["--transport", "http"], out _, out string? error));
        Assert.Contains("Unknown transport", error, StringComparison.Ordinal);
    }

    [Fact]
    public void RejectsAnUnknownArgument()
    {
        Assert.False(CommandLineOptions.TryParse(["--elevate-everything"], out _, out string? error));
        Assert.Contains("--elevate-everything", error, StringComparison.Ordinal);
    }

    [Fact]
    public void RejectsANonNumericIdleTimeout()
    {
        Assert.False(CommandLineOptions.TryParse(["--idle-timeout-ms", "soon"], out _, out string? error));
        Assert.Contains("non-negative integer", error, StringComparison.Ordinal);
    }

    [Theory]
    [InlineData(@"..\..\evil")]
    [InlineData("/etc/passwd")]
    [InlineData("has:colon")]
    public void RejectsAPipeNameThatIsNotABareName(string pipeName)
    {
        Assert.False(CommandLineOptions.TryParse(["--pipe-name", pipeName], out _, out string? error));
        Assert.Contains("bare pipe name", error, StringComparison.Ordinal);
    }

    [Fact]
    public void HelpAndVersionSkipPipeCreation()
    {
        Assert.True(CommandLineOptions.TryParse(["--help"], out CommandLineOptions? help, out _));
        Assert.True(help.ShowHelp);
        Assert.Empty(help.PipeName);

        Assert.True(CommandLineOptions.TryParse(["--version"], out CommandLineOptions? version, out _));
        Assert.True(version.ShowVersion);
    }

    [Fact]
    public void HelpTextDocumentsEveryExitCode()
    {
        string help = CommandLineOptions.HelpText;

        foreach (string fragment in new[] { "0 ", "2 ", "3 ", "4 ", "5 " })
        {
            Assert.Contains(fragment, help, StringComparison.Ordinal);
        }

        Assert.Contains("--transport", help, StringComparison.Ordinal);
        Assert.Contains("stderr", help, StringComparison.Ordinal);
    }

    [Theory]
    [InlineData("trace", LogLevel.Trace)]
    [InlineData("DEBUG", LogLevel.Debug)]
    [InlineData("warn", LogLevel.Warning)]
    [InlineData("error", LogLevel.Error)]
    [InlineData("none", LogLevel.None)]
    [InlineData("nonsense", LogLevel.Information)]
    public void ParsesLogLevelsForgivingly(string input, LogLevel expected)
        => Assert.Equal(expected, EngineLogger.ParseLevel(input));
}
