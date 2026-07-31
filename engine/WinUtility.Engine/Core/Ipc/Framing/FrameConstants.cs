namespace WinUtility.Engine.Core.Ipc.Framing;

/// <summary>
/// Wire constants for the framing layer defined in docs/IPC_CONTRACT.md §2.2.
/// </summary>
public static class FrameConstants
{
    public const string ContentLengthHeader = "Content-Length";

    public const string ContentTypeHeader = "Content-Type";

    public const string ContentTypeValue = "application/vnd.winutility.jsonrpc+json; charset=utf-8";

    /// <summary>
    /// Hard ceiling on a single payload. Chosen well above any legitimate v1.0 message so
    /// that a corrupt length is rejected immediately instead of allocating gigabytes.
    /// </summary>
    public const int MaxPayloadBytes = 32 * 1024 * 1024;

    /// <summary>Ceiling on the header block, guarding against a peer that never sends the terminator.</summary>
    public const int MaxHeaderBytes = 8 * 1024;
}
