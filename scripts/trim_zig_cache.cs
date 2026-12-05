#!/usr/bin/env dotnet run

using System.Globalization;
using System.Runtime.CompilerServices;

static string ScriptDir([CallerFilePath] string path = "") => Path.GetDirectoryName(path)!;
var rootDir = Path.GetFullPath(Path.Combine(ScriptDir(), ".."));
var cacheDir = Path.Combine(rootDir, "build", "zig-cache");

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

try
{
    var anyDepth = new EnumerationOptions { RecurseSubdirectories = true, AttributesToSkip = FileAttributes.ReparsePoint, IgnoreInaccessible = false };
    var nested = Directory.EnumerateDirectories(Path.Combine(rootDir, "src"), ".zig-cache", anyDepth).ToList();
    foreach (var directory in nested.Where(Directory.Exists)) Directory.Delete(directory, recursive: true);
    Console.WriteLine($"ok   {nested.Count} .zig-cache under src/ deleted");

    if (!Directory.Exists(cacheDir))
    {
        Console.WriteLine("ok   build/zig-cache does not exist");
        return 0;
    }
    var sizeGiB = new DirectoryInfo(cacheDir).EnumerateFiles("*", anyDepth).Sum(f => f.Length) / (double)(1L << 30);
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
    Console.Error.WriteLine($"FAIL trimming the Zig caches: {e.Message}");
    return 1;
}
