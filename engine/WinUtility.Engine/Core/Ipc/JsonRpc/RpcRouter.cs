using System.Text.Json;

namespace WinUtility.Engine.Core.Ipc.JsonRpc;

public delegate ValueTask<JsonElement> RpcHandler(RpcRequestContext context, CancellationToken cancellationToken);

/// <summary>
/// One registered method: its name, its handshake requirement, and its handler.
/// </summary>
public sealed record RpcMethod(string Name, bool RequiresHandshake, RpcHandler Handler);

/// <summary>
/// Method registry. Modules register into it, which is what makes adding stage 3 to stage 7
/// operations a purely additive change to the contract and to this file's callers.
/// </summary>
public sealed class RpcRouter
{
    private readonly Dictionary<string, RpcMethod> _methods = new(StringComparer.Ordinal);

    public IReadOnlyCollection<string> MethodNames => _methods.Keys;

    public RpcRouter Register(string name, RpcHandler handler, bool requiresHandshake = true)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(name);
        ArgumentNullException.ThrowIfNull(handler);

        if (!_methods.TryAdd(name, new RpcMethod(name, requiresHandshake, handler)))
        {
            throw new InvalidOperationException($"Method '{name}' is already registered.");
        }

        return this;
    }

    public bool TryResolve(string method, out RpcMethod resolved) => _methods.TryGetValue(method, out resolved!);
}
