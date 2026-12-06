using KernelEngine.Assembly.Templates;

using Microsoft.Extensions.DependencyInjection;

using Xunit;

namespace KernelEngine.Integration.Tests;

public class ComposingTheProjectFileLast
{
    const string Project = """
        [job2]
        worker_count = 1

        [composition.instance.job2]
        part = "job_system_enki"
        section = "job2"
        """;

    [Fact]
    public void AnInstanceOfTheProjectFileReplacesTheTemplatePieceItProvidesAsTheLastAdded()
    {
        var dir = Directory.CreateTempSubdirectory("ke_project_file").FullName;
        try
        {
            File.WriteAllText(Path.Combine(dir, "Project"), Project);
            using var services = new ServiceCollection().AddDefaultKernelEngine(dir, assembly =>
            {
                using var runtime = new TemplateRuntimeComposition();
                runtime.Compose(assembly);
                assembly.AddInstance("runner", "runner_headless", "runner");
            }).BuildServiceProvider();
            var host = services.GetRequiredService<KernelEngineHost>();
            host.Start();

            Assert.NotEqual(0, host.Instance("job2", "ke_job_system"));
            Assert.ThrowsAny<Exception>(() => host.Instance("job", "ke_job_system"));
        }
        finally
        {
            Directory.Delete(dir, true);
        }
    }
}
