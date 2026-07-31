using System.Text.RegularExpressions;
using WinUtility.Engine.Core;
using WinUtility.Engine.Core.Contracts;
using WinUtility.Engine.Core.Ipc.JsonRpc;

namespace WinUtility.Tests;

/// <summary>
/// Guards the promises the contract makes about versioning and about the surface it advertises.
/// </summary>
public class ContractTests
{
    [Theory]
    [InlineData("1.0", "1.0")]
    [InlineData(" 1.0 ", "1.0")]
    public void NegotiatesAMatchingVersion(string requested, string expected)
    {
        Assert.True(ContractVersion.TryNegotiate(requested, out string? negotiated, out string? reason));
        Assert.Equal(expected, negotiated);
        Assert.Null(reason);
    }

    [Fact]
    public void ServesAnOlderMinorAtItsOwnVersion()
    {
        // A v1.0 engine talking to a hypothetical v1.0 client is the only case today, but the rule
        // being tested is that the engine never answers above the client's minor, which is what
        // makes MINOR additions safe.
        Assert.True(ContractVersion.TryNegotiate("1.0", out string? negotiated, out _));
        Assert.Equal("1.0", negotiated);
    }

    [Fact]
    public void DowngradesANewerMinorToWhatTheEngineImplements()
    {
        Assert.True(ContractVersion.TryNegotiate("1.7", out string? negotiated, out _));
        Assert.Equal("1.0", negotiated);
    }

    [Theory]
    [InlineData("2.0")]
    [InlineData("0.9")]
    public void RejectsAnIncompatibleMajor(string requested)
    {
        Assert.False(ContractVersion.TryNegotiate(requested, out string? negotiated, out string? reason));
        Assert.Null(negotiated);
        Assert.Contains("not supported", reason, StringComparison.Ordinal);
        Assert.Contains("1.0", reason, StringComparison.Ordinal);
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("   ")]
    [InlineData("one.zero")]
    [InlineData("1")]
    [InlineData("1.")]
    [InlineData("-1.0")]
    public void RejectsAMalformedVersion(string? requested)
    {
        Assert.False(ContractVersion.TryNegotiate(requested, out _, out string? reason));
        Assert.NotNull(reason);
    }

    [Fact]
    public void ErrorCodesAreUniqueAndNamed()
    {
        Assert.Equal(ContractSurface.ErrorCodes.Count, ContractSurface.ErrorCodes.Distinct().Count());

        foreach (int code in ContractSurface.ErrorCodes)
        {
            Assert.NotEqual("Unknown", JsonRpcErrorCodes.NameOf(code));
        }
    }

    [Fact]
    public void ApplicationErrorCodesStayInsideTheJsonRpcReservedRange()
    {
        int[] applicationCodes =
        [
            JsonRpcErrorCodes.EngineNotReady,
            JsonRpcErrorCodes.UnsupportedContractVersion,
            JsonRpcErrorCodes.OperationCancelled,
            JsonRpcErrorCodes.ElevationRequired,
            JsonRpcErrorCodes.AccessDenied,
            JsonRpcErrorCodes.PathNotFound,
            JsonRpcErrorCodes.OperationInProgress,
            JsonRpcErrorCodes.Timeout,
            JsonRpcErrorCodes.ShuttingDown,
            JsonRpcErrorCodes.InvalidState,
        ];

        Assert.All(applicationCodes, code => Assert.InRange(code, -32099, -32000));
    }

    [Fact]
    public void EveryAdvertisedMethodIsActuallyRegistered()
    {
        var session = EngineSessionFactory.Create();
        var router = new RpcRouter();
        new WinUtility.Engine.Modules.Diagnostics.EngineModule(session, EngineBuildInfo.EngineVersion)
            .RegisterInto(router);
        new WinUtility.Engine.Modules.Disk.DiskModule().RegisterInto(router);
        new WinUtility.Engine.Modules.Files.FilesModule().RegisterInto(router);
        new WinUtility.Engine.Modules.Packages.PackagesModule().RegisterInto(router);
        new WinUtility.Engine.Modules.SystemOps.SystemModule().RegisterInto(router);

        Assert.Equal(
            ContractSurface.Methods.OrderBy(m => m, StringComparer.Ordinal),
            router.MethodNames.OrderBy(m => m, StringComparer.Ordinal));
    }

    [Fact]
    public void ContractSurfaceMatchesTheDocumentedVersion()
    {
        ContractSurfaceDocument surface = ContractSurface.Create();

        Assert.Equal("1.0", surface.ContractVersion);
        Assert.Contains(surface.ContractVersion, surface.SupportedContractVersions);
        Assert.Equal(EngineMethods.Event, surface.NotificationMethod);
        Assert.Equal(["pipe", "stdio"], surface.Transports);
        Assert.Equal(32 * 1024 * 1024, surface.MaxPayloadBytes);
    }

    [Fact]
    public void BuildPropertiesMatchCompiledConstants()
    {
        // EngineBuildInfo holds plain constants so NativeAOT never depends on runtime metadata.
        // This test is the guardrail that keeps those constants equal to the MSBuild properties.
        string propsPath = FindRepositoryFile(Path.Combine("engine", "Directory.Build.props"));
        string props = File.ReadAllText(propsPath);

        string engineVersion = Match(props, "<EngineVersion>(.*?)</EngineVersion>");
        string contractVersion = Match(props, "<IpcContractVersion>(.*?)</IpcContractVersion>");

        Assert.Equal(EngineBuildInfo.EngineVersion, engineVersion);
        Assert.Equal(ContractVersion.Current, contractVersion);
    }

    [Fact]
    public void TheContractDocumentAgreesWithTheImplementedSurface()
    {
        // Documentation drift is the most common way a contract stops being trustworthy, so the
        // document itself is asserted against the code.
        string document = File.ReadAllText(FindRepositoryFile(Path.Combine("docs", "IPC_CONTRACT.md")));

        foreach (string method in ContractSurface.Methods)
        {
            Assert.Contains(method, document, StringComparison.Ordinal);
        }

        foreach (string eventType in ContractSurface.EventTypes)
        {
            Assert.Contains(eventType, document, StringComparison.Ordinal);
        }

        foreach (int code in ContractSurface.ErrorCodes)
        {
            Assert.Contains(code.ToString(System.Globalization.CultureInfo.InvariantCulture), document, StringComparison.Ordinal);
        }

        Assert.Contains($"**Contract version:** `{ContractVersion.Current}`", document, StringComparison.Ordinal);
    }

    private static string Match(string content, string pattern)
    {
        Match match = Regex.Match(content, pattern, RegexOptions.None, TimeSpan.FromSeconds(2));
        Assert.True(match.Success, $"Pattern '{pattern}' was not found.");
        return match.Groups[1].Value.Trim();
    }

    private static string FindRepositoryFile(string relativePath)
    {
        var directory = new DirectoryInfo(AppContext.BaseDirectory);

        while (directory is not null)
        {
            string candidate = Path.Combine(directory.FullName, relativePath);
            if (File.Exists(candidate))
            {
                return candidate;
            }

            directory = directory.Parent;
        }

        throw new FileNotFoundException($"Could not locate '{relativePath}' above {AppContext.BaseDirectory}.");
    }
}

internal static class EngineSessionFactory
{
    public static WinUtility.Engine.Core.Lifecycle.EngineSession Create() => new(
        "pipe",
        "in-memory",
        DateTimeOffset.UtcNow,
        System.Diagnostics.Stopwatch.StartNew());
}
