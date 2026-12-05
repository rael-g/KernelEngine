#!/usr/bin/env dotnet run

using System.Globalization;
using System.Runtime.CompilerServices;

static string ScriptDir([CallerFilePath] string path = "") => Path.GetDirectoryName(path)!;
var cacheDir = Path.GetFullPath(Path.Combine(ScriptDir(), "..", "build", "zig-cache"));

var ceilingGiB = 6.0;
if (args.Length != 0)
{
    if (args is not ["--ceiling-gib", var given]
        || !double.TryParse(given, NumberStyles.Float, CultureInfo.InvariantCulture, out ceilingGiB)
        || !double.IsFinite(ceilingGiB) || ceilingGiB < 0)
    {
        Console.Error.WriteLine("usage: dotnet run scripts/trim_zig_cache.cs [-- --ceiling-gib <size, zero or more>]");
        return 2;
    }
}

if (!Directory.Exists(cacheDir))
{
    Console.WriteLine("ok   build/zig-cache does not exist");
    return 0;
}

try
{
    var walk = new EnumerationOptions { RecurseSubdirectories = true, AttributesToSkip = FileAttributes.ReparsePoint, IgnoreInaccessible = false };
    var sizeGiB = new DirectoryInfo(cacheDir).EnumerateFiles("*", walk).Sum(f => f.Length) / (double)(1L << 30);
    var measured = string.Create(CultureInfo.InvariantCulture, $"build/zig-cache holds {sizeGiB:F1} GiB, the ceiling is {ceilingGiB:F1} GiB");
    if (sizeGiB <= ceilingGiB)
    {
        Console.WriteLine($"ok   {measured}");
        return 0;
    }
    Directory.Delete(cacheDir, recursive: true);
    Console.WriteLine($"ok   {measured}: deleted");
    return 0;
}
catch (Exception e) when (e is IOException or UnauthorizedAccessException)
{
    Console.Error.WriteLine($"FAIL trimming build/zig-cache: {e.Message}");
    return 1;
}
