#!/usr/bin/env dotnet run

using System.Buffers.Binary;
using System.Runtime.CompilerServices;
using System.Text;
using System.Text.RegularExpressions;

static string ScriptDir([CallerFilePath] string path = "") => Path.GetDirectoryName(path)!;
var rootDir = Path.GetFullPath(Path.Combine(ScriptDir(), ".."));
var libDir = Path.Combine(rootDir, "build", "native", "lib");

if (!OperatingSystem.IsLinux())
{
    Console.Error.WriteLine("check_exports reads ELF libraries, which build/native holds on Linux only");
    return 2;
}

var manifest = File.ReadAllText(Path.Combine(rootDir, "build.zig.zon"));
var providers = Regex.Matches(File.ReadAllText(Path.Combine(rootDir, "build.zig")), @"ctx\.member\(\s*""(ke_\w+)""")
    .Select(m => m.Groups[1].Value).Distinct().Order().ToList();

var failures = 0;
foreach (var provider in providers)
{
    var path = Regex.Match(manifest, $$"""\.{{provider}} = \.\{ \.path = "([^"]+)" \}""");
    var library = Path.Combine(libDir, $"lib{provider}.so");
    if (!path.Success || !File.Exists(library))
    {
        Console.Error.WriteLine(path.Success
            ? $"{library} does not exist; run zig build --prefix build/native first"
            : $"build.zig.zon declares no path for {provider}");
        return 2;
    }
    var ownHeaders = Path.Combine(rootDir, path.Groups[1].Value, "include");
    var declared = Declared(Directory.Exists(ownHeaders) ? ownHeaders : Path.Combine(rootDir, "src/sdk/c"));
    var undeclared = Exported(library).Where(s => !declared.Contains(s)).Order().ToList();
    if (undeclared.Count == 0) continue;
    failures++;
    Console.WriteLine($"FAIL lib{provider}.so exports {undeclared.Count} symbols its headers do not declare: {string.Join(", ", undeclared.Take(5))}");
}

if (providers.Count == 0)
{
    Console.Error.WriteLine("build.zig declares no provider");
    return 2;
}
if (failures != 0) return 1;
Console.WriteLine($"ok   {providers.Count} provider libraries export only what their headers declare");
return 0;

static HashSet<string> Declared(string includeDir) => Directory.EnumerateFiles(includeDir, "*.h", SearchOption.AllDirectories)
    .Select(header => Regex.Replace(File.ReadAllText(header), @"/\*.*?\*/|//[^\n]*|^[ \t]*#(?:[^\n]*\\\n)*[^\n]*", "", RegexOptions.Singleline | RegexOptions.Multiline))
    .SelectMany(text => Regex.Matches(text, @"\b(ke_\w+)\s*\(").Select(m => m.Groups[1].Value))
    .ToHashSet();

static IEnumerable<string> Exported(string library)
{
    const uint DynamicSymbols = 11;
    const int SymbolSize = 24;
    var image = File.ReadAllBytes(library);
    ushort U16(long at) => BinaryPrimitives.ReadUInt16LittleEndian(image.AsSpan((int)at));
    uint U32(long at) => BinaryPrimitives.ReadUInt32LittleEndian(image.AsSpan((int)at));
    long U64(long at) => (long)BinaryPrimitives.ReadUInt64LittleEndian(image.AsSpan((int)at));

    var sections = U64(0x28);
    var sectionSize = U16(0x3A);
    var count = U16(0x3C);
    for (var i = 0; i < count; i++)
    {
        var section = sections + i * sectionSize;
        if (U32(section + 0x04) != DynamicSymbols) continue;
        var start = U64(section + 0x18);
        var end = start + U64(section + 0x20);
        var strings = U64(sections + U32(section + 0x28) * sectionSize + 0x18);
        for (var symbol = start + SymbolSize; symbol < end; symbol += SymbolSize)
        {
            var binding = image[symbol + 4] >> 4;
            var visibility = image[symbol + 5] & 3;
            if (U16(symbol + 6) == 0 || binding == 0 || visibility is 1 or 2) continue;
            var name = (int)(strings + U32(symbol));
            yield return Encoding.UTF8.GetString(image, name, Array.IndexOf(image, (byte)0, name) - name);
        }
    }
}
