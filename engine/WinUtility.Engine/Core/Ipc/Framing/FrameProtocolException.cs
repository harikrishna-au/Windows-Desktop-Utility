namespace WinUtility.Engine.Core.Ipc.Framing;

/// <summary>
/// Thrown when the peer sends bytes that cannot be interpreted as a v1.0 frame.
/// A framing violation is unrecoverable: the byte stream position is no longer trusted,
/// so the transport is closed rather than resynchronised.
/// </summary>
public sealed class FrameProtocolException : IOException
{
    public FrameProtocolException(string message)
        : base(message)
    {
    }

    public FrameProtocolException(string message, Exception innerException)
        : base(message, innerException)
    {
    }
}
