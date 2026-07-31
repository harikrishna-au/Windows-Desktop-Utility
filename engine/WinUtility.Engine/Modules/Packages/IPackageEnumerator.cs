namespace WinUtility.Engine.Modules.Packages;

public interface IPackageEnumerator
{
    Task<IReadOnlyList<PackageRecord>> EnumerateAsync(CancellationToken cancellationToken);
}
