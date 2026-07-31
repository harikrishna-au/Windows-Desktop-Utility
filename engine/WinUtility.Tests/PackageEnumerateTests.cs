using WinUtility.Engine.Modules.Packages;

namespace WinUtility.Tests;

public sealed class PackageEnumerateTests
{
    [Fact]
    public async Task FixtureEnumeratorReturnsRecognisableDisplayNamesAndScopes()
    {
        var enumerator = new FixturePackageEnumerator();
        IReadOnlyList<PackageRecord> packages = await enumerator.EnumerateAsync(CancellationToken.None);

        Assert.True(packages.Count >= 8);
        Assert.Contains(packages, p => p.DisplayName == "Solitaire");
        Assert.Contains(packages, p => p.InstallScope == InstallScope.Both);
        Assert.Contains(packages, p => p.InstallScope == InstallScope.Provisioned);
        Assert.Contains(packages, p => p.InstallScope == InstallScope.PerUser);
        Assert.All(packages, p => Assert.False(string.IsNullOrWhiteSpace(p.PackageId)));
        Assert.DoesNotContain(packages, p => p.DisplayName.StartsWith("Microsoft.", StringComparison.Ordinal));
    }
}
