namespace WinUtility.Engine.Core.Ipc.JsonRpc;

/// <summary>
/// Error codes defined in docs/IPC_CONTRACT.md §9. Codes are permanent: a code is never
/// reused for a different meaning, because clients branch their recovery UI on them.
/// </summary>
public static class JsonRpcErrorCodes
{
    // JSON-RPC 2.0 reserved range.
    public const int ParseError = -32700;
    public const int InvalidRequest = -32600;
    public const int MethodNotFound = -32601;
    public const int InvalidParams = -32602;
    public const int InternalError = -32603;

    // Application range, -32000 to -32099.
    public const int EngineNotReady = -32000;
    public const int UnsupportedContractVersion = -32001;
    public const int OperationCancelled = -32002;
    public const int ElevationRequired = -32003;
    public const int AccessDenied = -32004;
    public const int PathNotFound = -32005;
    public const int OperationInProgress = -32006;
    public const int Timeout = -32007;
    public const int ShuttingDown = -32008;
    public const int InvalidState = -32009;

    public static string NameOf(int code) => code switch
    {
        ParseError => nameof(ParseError),
        InvalidRequest => nameof(InvalidRequest),
        MethodNotFound => nameof(MethodNotFound),
        InvalidParams => nameof(InvalidParams),
        InternalError => nameof(InternalError),
        EngineNotReady => nameof(EngineNotReady),
        UnsupportedContractVersion => nameof(UnsupportedContractVersion),
        OperationCancelled => nameof(OperationCancelled),
        ElevationRequired => nameof(ElevationRequired),
        AccessDenied => nameof(AccessDenied),
        PathNotFound => nameof(PathNotFound),
        OperationInProgress => nameof(OperationInProgress),
        Timeout => nameof(Timeout),
        ShuttingDown => nameof(ShuttingDown),
        InvalidState => nameof(InvalidState),
        _ => "Unknown",
    };
}
