using WinUtility.Engine.Modules.Files;

namespace WinUtility.Tests;

public sealed class SecureDeleteTests
{
    [Fact]
    public async Task OverwritesAndDeletesAnAccessibleFile()
    {
        string path = Path.Combine(Path.GetTempPath(), "wu-del-" + Guid.NewGuid().ToString("N") + ".txt");
        await File.WriteAllTextAsync(path, new string('A', 8192));
        try
        {
            IReadOnlyList<PreparedFile> prepared = SecureDeleteService.Prepare([path]);
            Assert.Single(prepared);
            Assert.True(prepared[0].Accessible);

            IReadOnlyList<DeleteFileOutcome> outcomes = await SecureDeleteService.ExecuteAsync(
                [path],
                onProgress: (_, _, _) => { },
                CancellationToken.None);

            Assert.Single(outcomes);
            Assert.True(outcomes[0].Succeeded);
            Assert.False(File.Exists(path));
            Assert.True(outcomes[0].PassesCompleted >= 3);
        }
        finally
        {
            if (File.Exists(path))
            {
                File.Delete(path);
            }
        }
    }

    [Fact]
    public void PrepareReportsMissingFilesWithoutSilentSkip()
    {
        string missing = Path.Combine(Path.GetTempPath(), "wu-missing-" + Guid.NewGuid().ToString("N") + ".txt");
        IReadOnlyList<PreparedFile> prepared = SecureDeleteService.Prepare([missing]);
        Assert.Single(prepared);
        Assert.False(prepared[0].Accessible);
        Assert.NotNull(prepared[0].Error);
    }
}
