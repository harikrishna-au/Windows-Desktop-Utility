using System.Diagnostics.CodeAnalysis;
using System.Globalization;

namespace WinUtility.Engine.Core.Contracts;

/// <summary>
/// Version negotiation for the IPC contract (docs/IPC_CONTRACT.md §4).
/// MINOR revisions are additive and backwards compatible; MAJOR revisions are breaking.
/// </summary>
public static class ContractVersion
{
    public const string Current = "1.0";

    /// <summary>Every version this engine will accept from a client, newest first.</summary>
    public static readonly IReadOnlyList<string> Supported = ["1.0"];

    /// <summary>
    /// Decides whether a client-requested version can be served, and with which version.
    /// A client on the same major but a lower minor is served at its own version so it never
    /// receives fields it cannot parse; a client on a higher minor of a supported major is
    /// downgraded to <see cref="Current"/>.
    /// </summary>
    public static bool TryNegotiate(
        string? requested,
        [NotNullWhen(true)] out string? negotiated,
        [NotNullWhen(false)] out string? failureReason)
    {
        negotiated = null;
        failureReason = null;

        if (string.IsNullOrWhiteSpace(requested))
        {
            failureReason = "The 'contractVersion' parameter is required.";
            return false;
        }

        if (!TryParse(requested, out int requestedMajor, out int requestedMinor))
        {
            failureReason = $"Contract version '{requested}' is not in MAJOR.MINOR form.";
            return false;
        }

        foreach (string candidate in Supported)
        {
            if (!TryParse(candidate, out int major, out int minor) || major != requestedMajor)
            {
                continue;
            }

            negotiated = requestedMinor <= minor ? Normalise(requestedMajor, requestedMinor) : candidate;
            return true;
        }

        failureReason =
            $"Contract version '{requested}' is not supported by this engine. Supported: {string.Join(", ", Supported)}.";
        return false;
    }

    public static bool TryParse(string? value, out int major, out int minor)
    {
        major = 0;
        minor = 0;

        if (string.IsNullOrWhiteSpace(value))
        {
            return false;
        }

        ReadOnlySpan<char> span = value.AsSpan().Trim();
        int separator = span.IndexOf('.');
        if (separator <= 0 || separator == span.Length - 1)
        {
            return false;
        }

        return int.TryParse(span[..separator], NumberStyles.None, CultureInfo.InvariantCulture, out major)
            && int.TryParse(span[(separator + 1)..], NumberStyles.None, CultureInfo.InvariantCulture, out minor);
    }

    private static string Normalise(int major, int minor)
        => string.Create(CultureInfo.InvariantCulture, $"{major}.{minor}");
}
