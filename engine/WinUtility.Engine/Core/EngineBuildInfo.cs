namespace WinUtility.Engine.Core;

/// <summary>
/// Build identity of the engine.
/// </summary>
/// <remarks>
/// Plain constants rather than reflection over assembly attributes: the NativeAOT build must not
/// depend on runtime metadata that trimming is free to remove. The values are mirrored in
/// engine/Directory.Build.props for the produced assembly version, and
/// <c>ContractSurfaceTests.BuildPropertiesMatchCompiledConstants</c> fails the test run if the two
/// ever drift apart.
/// </remarks>
public static class EngineBuildInfo
{
    public const string EngineVersion = "1.0.0";

    public const string EngineName = "WinUtility.Engine";
}
