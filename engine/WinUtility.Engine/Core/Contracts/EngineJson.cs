using System.Text.Encodings.Web;
using System.Text.Json;

namespace WinUtility.Engine.Core.Contracts;

/// <summary>
/// The single serialiser configuration used for everything on the wire.
/// </summary>
/// <remarks>
/// <para>
/// It wraps the source-generated <see cref="EngineJsonContext"/> — so the engine stays free of
/// reflection and NativeAOT-safe — and overrides only the text encoder.
/// </para>
/// <para>
/// The default encoder escapes every non-ASCII character to <c>\uXXXX</c>. That is correct but
/// expensive here: this product streams file system paths, and a path with CJK or emoji segments
/// would triple in size on the wire, for millions of paths during a scan.
/// <see cref="JavaScriptEncoder.UnsafeRelaxedJsonEscaping"/> emits those characters as UTF-8.
/// Its "unsafe" name refers to HTML contexts, where unescaped <c>&lt;</c>, <c>&gt;</c> and
/// <c>&amp;</c> could break out of a script block. This payload is never embedded in HTML; it
/// travels over a private pipe into a JSON parser. Quotes, backslashes and control characters
/// are still escaped, so the output remains valid JSON.
/// </para>
/// </remarks>
public static class EngineJson
{
    private static readonly JsonSerializerOptions Options = new(EngineJsonContext.Default.Options)
    {
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
    };

    /// <summary>Type metadata for every payload that crosses the IPC boundary.</summary>
    public static readonly EngineJsonContext Context = new(Options);
}
