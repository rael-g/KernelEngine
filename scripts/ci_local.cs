#!/usr/bin/env dotnet run

using System.Diagnostics;
using System.Runtime.CompilerServices;

static string ScriptDir([CallerFilePath] string path = "") => Path.GetDirectoryName(path)!;
var rootDir = Path.GetFullPath(Path.Combine(ScriptDir(), ".."));

const string BaseImage = "ke-ci";
const string WineImage = "ke-ci-wine";
const string ToolsVolume = "ke-ci-tools";
const string PortsVolume = "ke-ci-vcpkg-installed";
const string WindowsPortsVolume = "ke-ci-vcpkg-installed-windows";
const string ArchivesVolume = "ke-ci-vcpkg-archives";

var useCache = args.Contains("--cache");
var keep = args.Contains("--keep");
var rebuildImage = args.Contains("--rebuild-image");
var workingTree = args.Contains("--working-tree");
var windows = args.Contains("--windows");
var updateGolden = args.Contains("--update-golden");
var stages = args.Where(a => !a.StartsWith("--")).ToList();
if (updateGolden && stages.Count == 0) stages = ["build", "visual"];
if (windows && stages.Count == 0) stages = ["cross-windows", "test-windows", "test-managed-windows"];
var Image = windows ? WineImage : BaseImage;

if (!workingTree && !SubmodulesAreOnTheirRemotes()) return 1;

if (rebuildImage || !Succeeds("docker", "image", "inspect", BaseImage))
{
    Console.WriteLine("--- building the CI image (Ubuntu 24.04, Zig, .NET, the windowing headers ci.yml installs)");
    if (Run("docker", "build", "--force-rm", "--network", "host", "-t", BaseImage, Path.Combine(rootDir, "scripts", "ci")) != 0) return 1;
}
if (windows && (rebuildImage || !Succeeds("docker", "image", "inspect", WineImage)))
{
    Console.WriteLine("--- building the Windows test image (the CI image plus Wine and the Windows .NET SDK)");
    if (Run("docker", "build", "--force-rm", "--network", "host", "-t", WineImage, "-f", Path.Combine(rootDir, "scripts", "ci", "Dockerfile.wine"), Path.Combine(rootDir, "scripts", "ci")) != 0) return 1;
}

const string CheckoutPrefix = "ke-ci-";
var checkoutRoot = Path.Combine(rootDir, "build", "ci");
Directory.CreateDirectory(checkoutRoot);
foreach (var orphan in Directory.EnumerateDirectories(checkoutRoot, CheckoutPrefix + "*"))
{
    var owner = Path.GetFileName(orphan)[CheckoutPrefix.Length..].Split('-')[0];
    if (int.TryParse(owner, out var pid) && IsRunning(pid)) continue;
    Console.WriteLine($"--- removing {orphan}, left behind by a run that did not finish");
    Remove(orphan);
}

var checkout = Path.Combine(checkoutRoot, $"{CheckoutPrefix}{Environment.ProcessId}-{Guid.NewGuid().ToString("N")[..8]}");
try
{
    Console.WriteLine($"--- fresh checkout of {(workingTree ? "the working tree" : "HEAD")} in {checkout}");
    if (workingTree)
    {
        if (Run("git", "-C", rootDir, "clone", "--no-hardlinks", "--quiet", rootDir, checkout) != 0) return 1;
        if (Run("git", "-C", rootDir, "diff", "--binary", "HEAD", "--output=" + Path.Combine(checkout, ".ke-ci.patch")) != 0) return 1;
        if (new FileInfo(Path.Combine(checkout, ".ke-ci.patch")).Length > 0
            && Run("git", "-C", checkout, "apply", ".ke-ci.patch") != 0) return 1;
        File.Delete(Path.Combine(checkout, ".ke-ci.patch"));
        foreach (var untracked in Output("git", "-C", rootDir, "ls-files", "--others", "--exclude-standard", "-z").Split('\0', StringSplitOptions.RemoveEmptyEntries))
        {
            var destination = Path.Combine(checkout, untracked);
            Directory.CreateDirectory(Path.GetDirectoryName(destination)!);
            File.Copy(Path.Combine(rootDir, untracked), destination, overwrite: true);
            if (!OperatingSystem.IsWindows()) File.SetUnixFileMode(destination, File.GetUnixFileMode(Path.Combine(rootDir, untracked)));
        }
    }
    else if (Run("git", "clone", "--no-hardlinks", "--quiet", rootDir, checkout) != 0) return 1;
    if (Run("git", "-C", checkout, "-c", "protocol.file.allow=always", "-c", $"submodule.external/kabic.url={Path.Combine(rootDir, "external", "kabic")}", "submodule", "update", "--init", "--quiet") != 0) return 1;

    var run = new List<string> { "run", "--rm", "--network", "host", "-v", $"{checkout}:/work", "-w", "/work", "-e", "GIT_CONFIG_COUNT=1", "-e", "GIT_CONFIG_KEY_0=safe.directory", "-e", "GIT_CONFIG_VALUE_0=/work", "-v", $"{ArchivesVolume}:/work/build/vcpkg-archives" };
    if (useCache)
    {
        run.AddRange(["-v", $"{ToolsVolume}:/work/build/tools", "-v", $"{PortsVolume}:/work/build/vcpkg-installed"]);
        if (windows) run.AddRange(["-v", $"{WindowsPortsVolume}:/work/build/vcpkg-installed-x64-windows-zig"]);
    }
    run.AddRange([Image, "dotnet", "run", "scripts/verify.cs", "--", .. stages, .. updateGolden ? ["--update"] : Array.Empty<string>()]);

    Console.WriteLine($"--- running scripts/verify.cs {string.Join(' ', stages)} the way ci.yml does, on Linux"
        + (useCache ? " (vcpkg caches kept between runs)" : " (cold, only the compiled vcpkg ports reused by their ABI hash)"));
    if (windows) Console.WriteLine("    Windows target cross-built on Linux; its tests run under Wine inside the container, never against the host's.");
    else Console.WriteLine("    The Windows leg of the matrix is not simulated here.");
    var exit = Run("docker", [.. run]);
    if (exit == 0 && updateGolden)
    {
        foreach (var file in Directory.EnumerateFiles(Path.Combine(checkout, "tests", "visual", "golden"), "*", SearchOption.AllDirectories))
        {
            var destination = Path.Combine(rootDir, Path.GetRelativePath(checkout, file));
            Directory.CreateDirectory(Path.GetDirectoryName(destination)!);
            File.Copy(file, destination, overwrite: true);
            Console.WriteLine($"--- {Path.GetRelativePath(rootDir, destination)} recorded");
        }
    }
    return exit;
}
finally
{
    if (keep) Console.WriteLine($"--- kept {checkout}");
    else if (Directory.Exists(checkout)) Remove(checkout);
}

bool SubmodulesAreOnTheirRemotes()
{
    var modules = Output("git", "-C", rootDir, "config", "--blob", "HEAD:.gitmodules", "--get-regexp", @"^submodule\..*\.path$");
    var probe = Path.Combine(rootDir, "build", "ci", $"{CheckoutPrefix}{Environment.ProcessId}-remotes");
    if (Run("git", "init", "--quiet", "--bare", probe) != 0) return false;
    try
    {
        var published = true;
        foreach (var line in modules.Split('\n', StringSplitOptions.RemoveEmptyEntries))
        {
            var key = line[..line.IndexOf(' ')];
            var path = line[(key.Length + 1)..];
            var url = Output("git", "-C", rootDir, "config", "--blob", "HEAD:.gitmodules", "--get", $"{key[..^".path".Length]}.url").Trim();
            var commit = Output("git", "-C", rootDir, "rev-parse", $"HEAD:{path}").Trim();
            if (Run("git", "-C", probe, "fetch", "--quiet", "--depth", "1", "--filter=tree:0", url, commit) == 0) continue;
            Console.Error.WriteLine($"FAIL {path} is pinned at {commit}, which {url} did not serve; push the submodule before the engine");
            published = false;
        }
        return published;
    }
    finally
    {
        Directory.Delete(probe, recursive: true);
    }
}

void Remove(string directory)
{
    Run("docker", "run", "--rm", "--network", "host", "-v", $"{directory}:/work", BaseImage, "sh", "-c", "rm -rf /work/* /work/.[!.]*");
    Directory.Delete(directory, recursive: true);
}

static bool IsRunning(int pid)
{
    try { using var process = Process.GetProcessById(pid); return !process.HasExited; }
    catch (ArgumentException) { return false; }
}

static int Run(string command, params string[] arguments)
{
    var info = new ProcessStartInfo(command);
    foreach (var a in arguments) info.ArgumentList.Add(a);
    using var process = Process.Start(info)!;
    process.WaitForExit();
    return process.ExitCode;
}

static string Output(string command, params string[] arguments)
{
    var info = new ProcessStartInfo(command) { RedirectStandardOutput = true };
    foreach (var a in arguments) info.ArgumentList.Add(a);
    using var process = Process.Start(info)!;
    var text = process.StandardOutput.ReadToEnd();
    process.WaitForExit();
    if (process.ExitCode != 0) throw new InvalidOperationException($"{command} {string.Join(' ', arguments)} exited with {process.ExitCode}");
    return text;
}

static bool Succeeds(string command, params string[] arguments)
{
    var info = new ProcessStartInfo(command) { RedirectStandardOutput = true, RedirectStandardError = true };
    foreach (var a in arguments) info.ArgumentList.Add(a);
    using var process = Process.Start(info)!;
    process.StandardOutput.ReadToEnd();
    process.StandardError.ReadToEnd();
    process.WaitForExit();
    return process.ExitCode == 0;
}
