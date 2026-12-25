#!/usr/bin/env dotnet run

using System.Runtime.CompilerServices;
using System.Text.RegularExpressions;

static string ScriptDir([CallerFilePath] string path = "") => Path.GetDirectoryName(path)!;
var rootDir = Path.GetFullPath(Path.Combine(ScriptDir(), ".."));

var tracked = Tracked(rootDir)
    .Where(p => !Segments(p).Any(s => s is "third_party" or "Generated" or "generated"))
    .Where(p => !p.EndsWith(".g.cs", StringComparison.Ordinal))
    .OrderBy(p => p, StringComparer.Ordinal)
    .ToList();

if (tracked.Count == 0)
{
    Console.Error.WriteLine("no source file was found; no rule can be checked");
    return 1;
}

var sources = tracked.ToDictionary(p => p, p => File.ReadAllLines(Path.Combine(rootDir, p)));

var abort = new Regex(@"@panic\(|process\.abort|std\.debug\.panic|\babort\(");
var crashOnFailure = new Regex(@"\b(catch|orelse) unreachable\b");
var threading = new Regex(@"std\.Thread\.(Mutex|Condition|RwLock|Semaphore|ResetEvent)|pthread_");
var threadStart = new Regex(@"std\.Thread\.spawn|Io\.Threaded\.init");
var unboundedPool = new Regex(@"\.unlimited\b");
string[] threadOwners = ["src/zig/tasks/job_", "src/zig/tasks/async_", "src/zig/io/"];
var exportMacro = new Regex(@"\bKE_[A-Z_]*API\b");
var errorLane = new Regex(@"\bke_error\s*\*\s*\*");
var plainFunction = new Regex(@"^(?!typedef)[A-Za-z_][A-Za-z0-9_ \*]*\bke_[a-z0-9_]+\s*\(.*\)\s*;");
var implName = new Regex(@"(?<![A-Za-z0-9])impl_[a-z]|[a-z0-9]Impl\b|[a-z0-9]_impl\b");
var slashComment = new Regex(@"^\s*//(?![/!])");
var hashComment = new Regex(@"^\s*#(?!!)");
var shaderBindingNumber = new Regex(@"vk::binding\s*\(|:\s*register\s*\(");
var bindingNumber = new Regex(@"\.binding\s*=\s*[0-9]");
var blockComment = new Regex(@"/\*(?![*!])");
var exportFn = new Regex(@"^\s*(?:pub )?export fn (\w+)");
var zeroDefault = new Regex(@"\b0 (takes|selects) the default|zero field takes its default|\b0 selects\b");
var defaultsConstant = new Regex(@"\bstatic const \w+ \w+_defaults\s*=");
var declared = new Regex(@"^\s*KE_\w*API\s[^;{#]*?\b(\w+)\s*\(", RegexOptions.Multiline);

var providers = sources.Where(s => s.Key.StartsWith("src/zig/", StringComparison.Ordinal)).ToList();
var zig = providers.Where(s => s.Key.EndsWith(".zig", StringComparison.Ordinal) && !IsBuildFile(s.Key)).ToList();
var contracts = sources.Where(s => s.Key.StartsWith("src/c/", StringComparison.Ordinal)).ToList();
var headers = sources.Where(s => s.Key.StartsWith("src/", StringComparison.Ordinal) && s.Key.EndsWith(".h", StringComparison.Ordinal)).ToList();
var native = sources.Where(s => s.Key.StartsWith("src/", StringComparison.Ordinal)
    && (s.Key.EndsWith(".h", StringComparison.Ordinal) || s.Key.EndsWith(".c", StringComparison.Ordinal))).ToList();
var managed = sources.Where(s => s.Key.EndsWith(".cs", StringComparison.Ordinal) || s.Key.EndsWith(".csz", StringComparison.Ordinal)).ToList();
Dictionary<string, List<string>> Declarations(IEnumerable<KeyValuePair<string, string[]>> files) => files
    .ToDictionary(s => s.Key, s => declared.Matches(Regex.Replace(string.Join('\n', s.Value), @"/\*.*?\*/", "", RegexOptions.Singleline))
        .Select(m => m.Groups[1].Value).ToList());
var factoryHeaders = Declarations(providers
    .Where(s => s.Key.EndsWith(".h", StringComparison.Ordinal) && s.Key.Contains("/include/", StringComparison.Ordinal))
    .Where(s => !s.Key.StartsWith("src/zig/common/", StringComparison.Ordinal)));
var sdkHeaders = Declarations(headers.Where(s => s.Key.StartsWith("src/sdk/", StringComparison.Ordinal)));
var declaredNames = factoryHeaders.Values.Concat(sdkHeaders.Values).SelectMany(v => v).ToHashSet(StringComparer.Ordinal);
var prototype = new Regex(@"KE_\w*API\s+ke_result\s+(\w+_create)\s*\(([^)]*)\)", RegexOptions.Singleline);
var assemblyMadeOf = new HashSet<string>(StringComparer.Ordinal) { "ke_assembly_handle", "ke_configuration_handle", "ke_configuration_source_handle", "ke_composition_source_handle", "ke_composition_handle" };
var hiddenHeap = new Regex(@"\bnew (CAllocator|PageAllocator|GeneralAllocator)\(|\bHeap\.(C|General)\(");
var include = new Regex(@"^\s*#\s*include\s*<(karnix/[^>]+)>");
var rootOf = contracts.Where(s => Regex.IsMatch(s.Key, "^src/c/(data|api|spi)/"))
    .ToDictionary(s => s.Key[s.Key.IndexOf("karnix/", StringComparison.Ordinal)..], s => s.Key.Split('/')[2], StringComparer.Ordinal);
IEnumerable<string> Reaching(IEnumerable<KeyValuePair<string, string[]>> files, Func<string, string[]> allowed) => files
    .SelectMany(s => s.Value.Select((l, i) => (s.Key, Line: i + 1, Match: include.Match(l))))
    .Where(x => x.Match.Success && rootOf.TryGetValue(x.Match.Groups[1].Value, out var root) && !allowed(x.Key).Contains(root))
    .Select(x => $"{x.Key}:{x.Line}: {x.Match.Groups[1].Value} is in {rootOf[x.Match.Groups[1].Value]}/");
var partShaped = providers
    .Where(s => s.Key.EndsWith(".h", StringComparison.Ordinal) && s.Key.Contains("/include/", StringComparison.Ordinal))
    .SelectMany(s => prototype.Matches(Regex.Replace(string.Join('\n', s.Value), @"/\*.*?\*/", "", RegexOptions.Singleline))
        .Select(m => (Provider: s.Key[..s.Key.IndexOf("/include/", StringComparison.Ordinal)], Factory: m.Groups[1].Value,
            Parameters: m.Groups[2].Value.Split(',').Select(p => Regex.Replace(p.Trim(), @"\s+", " ")).ToList())))
    .Where(f => f.Parameters.Count > 0
        && !assemblyMadeOf.Contains(f.Parameters[^1].Split(' ')[0])
        && f.Parameters.SkipLast(1).All(p => Regex.IsMatch(p, @"^(const )?ke_\w+ ?\*") || p.StartsWith("ke_schedule_set_id ", StringComparison.Ordinal)))
    .ToList();

var interfaceAndData = new Regex(@"(?:typedef\s+)?struct\s+(\w+)?\s*\{([^{}]*)\}\s*(\w*)\s*;");
var dataMember = new Regex(@"(\w+)\s*(\[[^\]]*\])?\s*$");
var mixedStructs = contracts
    .Where(s => s.Key.EndsWith(".h", StringComparison.Ordinal))
    .SelectMany(s =>
    {
        var text = Regex.Replace(Regex.Replace(string.Join('\n', s.Value), @"/\*.*?\*/", "", RegexOptions.Singleline), @"//[^\n]*", "");
        return interfaceAndData.Matches(text).Select(m => (File: s.Key, Name: m.Groups[1].Success ? m.Groups[1].Value : m.Groups[3].Value, Body: m.Groups[2].Value));
    })
    .Where(x => x.Name.Length > 0)
    .Select(x =>
    {
        var members = x.Body.Split(';').Select(m => m.Trim()).Where(m => m.Length > 0).ToList();
        var slots = members.Where(m => m.Contains("(*", StringComparison.Ordinal)
            && Regex.IsMatch(m[(m.IndexOf(")", m.IndexOf("(*", StringComparison.Ordinal), StringComparison.Ordinal) + 1)..], @"\(\s*(const\s+)?(struct\s+)?" + Regex.Escape(x.Name) + @"\s*\*")).ToList();
        var data = members.Where(m => !m.Contains("(*", StringComparison.Ordinal))
            .Select(m => dataMember.Match(m)).Where(m => m.Success && m.Groups[1].Value != "handle").Select(m => m.Groups[1].Value).ToList();
        return (x.File, x.Name, Slots: slots.Count, Data: data);
    })
    .Where(x => x.Slots > 0 && x.Data.Count > 0)
    .Select(x => $"{x.File}: {x.Name} has slots and the data {string.Join(", ", x.Data)}")
    .ToList();

var rules = new List<Rule>
{
    new("a contract struct is an interface (slots and handle) or data, never both", 0, mixedStructs),
    new("a contract directory holds headers and nothing else", 0,
        contracts.Where(s => !s.Key.EndsWith(".h", StringComparison.Ordinal)).Select(s => s.Key)),
    new("no InternalsVisibleTo", 0,
        Lines(sources.Where(s => Regex.IsMatch(s.Key, @"\.(cs|csproj|props|targets)$") && !s.Key.StartsWith("scripts/", StringComparison.Ordinal)),
            l => l.Contains("InternalsVisibleTo", StringComparison.Ordinal))),
    new("no abort or panic in engine code; a caller's failure is a ke_result", 0,
        Lines(zig, l => abort.IsMatch(l), outsideTests: true).Concat(Lines(native, l => abort.IsMatch(l)))),
    new("no failure turned into a crash with `catch unreachable` or `orelse unreachable`", 4,
        Lines(zig, l => crashOnFailure.IsMatch(l), outsideTests: true)),
    new("no mutex or condition variable in a provider; the job and async systems synchronise", 0,
        Lines(zig, l => threading.IsMatch(l), outsideTests: true)),
    new("only the job system, the async system and an I/O implementation start threads", 0,
        Lines(zig.Where(f => !threadOwners.Any(o => f.Key.StartsWith(o, StringComparison.Ordinal))), l => threadStart.IsMatch(l), outsideTests: true)),
    new("a thread owner starts its threads from a ceiling, never an unlimited pool", 0,
        Lines(zig.Where(f => threadOwners.Any(o => f.Key.StartsWith(o, StringComparison.Ordinal))), l => unboundedPool.IsMatch(l), outsideTests: true)),
    new("a provider's root file turns off the per-thread signal stack with std_options", 0,
        tracked.Where(p => p.StartsWith("src/zig/", StringComparison.Ordinal) && IsBuildFile(p)
                && !p.StartsWith("src/zig/result/", StringComparison.Ordinal))
            .Where(p => sources[p].Any(l => l.Contains(".linkage = .dynamic", StringComparison.Ordinal)))
            .Select(p => (Build: p, Root: LibraryRoot(p, sources[p])))
            .Where(x => x.Root is not null && !(sources.TryGetValue(x.Root, out var root) && root.Any(l => l.Contains("signal_stack_size = null", StringComparison.Ordinal))))
            .Select(x => $"{x.Root}: no std_options with signal_stack_size = null")),
    new("a provider's root routes std.log to its library's log callback, declared in one <library>_log.h", 0,
        tracked.Where(p => p.StartsWith("src/zig/", StringComparison.Ordinal) && IsBuildFile(p)
                && !p.StartsWith("src/zig/common/", StringComparison.Ordinal))
            .Where(p => sources[p].Any(l => l.Contains(".linkage = .dynamic", StringComparison.Ordinal)))
            .Select(p => (Build: p, Root: LibraryRoot(p, sources[p]), Library: LibraryName(sources[p])))
            .Where(x => x.Root is not null && x.Library is not null)
            .SelectMany(x =>
            {
                var problems = new List<string>();
                if (!(sources.TryGetValue(x.Root!, out var root)
                    && root.Any(l => l.Contains($".logFn = @import(\"log\").Destination(\"{x.Library}\").logFn", StringComparison.Ordinal))))
                    problems.Add($"{x.Root}: std_options does not route std.log through @import(\"log\").Destination(\"{x.Library}\")");
                var dir = Path.GetDirectoryName(x.Build)!.Replace('\\', '/') + "/include/";
                var logHeaders = tracked.Where(h => h.StartsWith(dir, StringComparison.Ordinal) && h.EndsWith("_log.h", StringComparison.Ordinal)).ToList();
                var expected = x.Library![3..] + "_log.h";
                if (logHeaders.Count != 1 || !logHeaders[0].EndsWith("/" + expected, StringComparison.Ordinal))
                    problems.Add($"{x.Build}: expected exactly one {expected} under include/, found {logHeaders.Count}");
                return problems;
            })),
    new("a call that can fail returns ke_result and takes no ke_error lane", 0,
        Lines(headers.Where(s => !s.Key.StartsWith("src/zig/common/", StringComparison.Ordinal)),
            l => errorLane.IsMatch(l))),
    new("a header has an #ifndef guard, never #pragma once", 0,
        Lines(headers, l => l.TrimStart().StartsWith("#pragma once", StringComparison.Ordinal))),
    new("a contract is in data, api or spi", 0,
        contracts.Where(s => s.Key.EndsWith(".h", StringComparison.Ordinal) && !Regex.IsMatch(s.Key, "^src/c/(data|api|spi)/")).Select(s => s.Key)),
    new("data includes only data; api and spi never include each other", 0,
        Reaching(contracts.Where(s => Regex.IsMatch(s.Key, "^src/c/(data|api|spi)/")), key => ["data", key.Split('/')[2]])),
    new("a library's parts and log headers include only data", 0,
        Reaching(providers.Where(s => Regex.IsMatch(s.Key, @"/include/.*_(parts|log)\.h$")), _ => ["data"])),
    new("the SDK and the games include no spi", 0,
        Reaching(sources.Where(s => Regex.IsMatch(s.Key, @"^(src/sdk/c|examples/c/(pong|breakout)|tests/integration/c/(pong|breakout)_headless)/.*\.[ch]$")), _ => ["data", "api"])),
    new("a provider in CΔ takes its memory from the ke_allocator it is given", 0,
        Lines(sources.Where(s => s.Key.StartsWith("src/cdelta/", StringComparison.Ordinal) && s.Key.EndsWith(".csz", StringComparison.Ordinal)
            && !s.Key.StartsWith("src/cdelta/memory/", StringComparison.Ordinal) && !s.Key.StartsWith("src/cdelta/sdk/", StringComparison.Ordinal)), l => hiddenHeap.IsMatch(l))),
    new("a contract header declares no export macro", 0,
        Lines(contracts, l => exportMacro.IsMatch(l))),
    new("a contract header declares no plain function", 0,
        Lines(contracts, l => plainFunction.IsMatch(l))),
    new("a library exports only what a factory or SDK header declares", 0,
        zig.Where(s => !s.Key.StartsWith("src/zig/common/", StringComparison.Ordinal)
                && !s.Key.StartsWith("src/zig/result/test/", StringComparison.Ordinal))
            .SelectMany(s => s.Value.Select((l, i) => (s.Key, Line: i + 1, Match: exportFn.Match(l))))
            .Where(x => x.Match.Success && !declaredNames.Contains(x.Match.Groups[1].Value))
            .Select(x => $"{x.Key}:{x.Line}: {x.Match.Groups[1].Value}")),
    new("a provider whose factory takes only dependencies, hooks and settings exports its parts", 0,
        partShaped.Where(f => !declaredNames.Any(n => n.EndsWith("_parts", StringComparison.Ordinal)
                && factoryHeaders.Any(h => h.Key.StartsWith(f.Provider + "/include/", StringComparison.Ordinal) && h.Value.Contains(n))))
            .Select(f => $"{f.Provider}: {f.Factory} has no part")),
    new("a factory header declares one function", 0,
        factoryHeaders.Where(h => h.Value.Count > 1).SelectMany(h => h.Value.Skip(1).Select(n => $"{h.Key}: {n}"))),
    new("a contract declares no defaults", 0,
        Lines(headers.Where(h => !h.Key.StartsWith("src/sdk/", StringComparison.Ordinal)), l => defaultsConstant.IsMatch(l))),
    new("no zero stands for a default", 0,
        Lines(headers, l => zeroDefault.IsMatch(l))),
    new("no file named after impl", 0,
        tracked.Where(p => p.StartsWith("src/", StringComparison.Ordinal) && implName.IsMatch(Path.GetFileNameWithoutExtension(p)))),
    new("no identifier named after impl", 7,
        Lines(zig.Concat(headers), l => !slashComment.IsMatch(l) && !l.TrimStart().StartsWith("//", StringComparison.Ordinal) && implName.IsMatch(l))),
    new("no comment in Zig besides a doc comment", 0,
        Lines(sources.Where(s => s.Key.EndsWith(".zig", StringComparison.Ordinal)), l => slashComment.IsMatch(l))),
    new("no comment in C besides a doc comment", 0,
        Lines(native, l => slashComment.IsMatch(l) || blockComment.IsMatch(l))),
    new("no comment in C# besides a doc comment", 0,
        Lines(managed, l => slashComment.IsMatch(l))),
    new("a shader in the engine leaves its binding numbers to the compiler", 0,
        Lines(sources.Where(s => s.Key.StartsWith("src/", StringComparison.Ordinal) && s.Key.EndsWith(".slang", StringComparison.Ordinal)), l => shaderBindingNumber.IsMatch(l))),
    new("a provider binds a shader's parameters by name, never by number", 0,
        Lines(sources.Where(s => s.Key.StartsWith("src/zig/", StringComparison.Ordinal) && s.Key.EndsWith(".zig", StringComparison.Ordinal)), l => bindingNumber.IsMatch(l))),
    new("no comment in a shader", 0,
        Lines(sources.Where(s => s.Key.EndsWith(".slang", StringComparison.Ordinal)), l => slashComment.IsMatch(l))),
    new("no comment in a build manifest, a workflow or the editor config", 0,
        Lines(sources.Where(s => s.Key.EndsWith(".zon", StringComparison.Ordinal)), l => slashComment.IsMatch(l))
            .Concat(Lines(sources.Where(s => s.Key.EndsWith(".yml", StringComparison.Ordinal) || s.Key == ".editorconfig"), l => hashComment.IsMatch(l)))),
};

var failed = 0;
foreach (var rule in rules)
{
    var found = rule.Found.ToList();
    var verdict = found.Count == rule.Ceiling ? "ok" : found.Count > rule.Ceiling ? "MORE" : "STALE";
    Console.WriteLine($"  {found.Count,4} of {rule.Ceiling,4}  {verdict,-5}  {rule.Name}");
    if (found.Count == rule.Ceiling) continue;
    failed++;
    foreach (var f in found.Take(40)) Console.Error.WriteLine($"        {f}");
}

if (failed == 0) return 0;

Console.Error.WriteLine();
Console.Error.WriteLine($"{failed} rule(s) off their ceiling.");
Console.Error.WriteLine("MORE: the listed places break the rule; fix them, the ceiling is not a budget to spend.");
Console.Error.WriteLine("STALE: fewer remain than the ceiling says; lower it in this script so the progress cannot be given back.");
return 1;

static IEnumerable<string> Segments(string path) => path.Split('/');

static bool IsBuildFile(string path) => Path.GetFileName(path) == "build.zig";

static string? LibraryName(string[] lines)
{
    var text = string.Join('\n', lines);
    var name = Regex.Match(text, @"addLibrary\(\.\{\s*\.name = ""(ke_\w+)""");
    return name.Success ? name.Groups[1].Value : null;
}

static string? LibraryRoot(string buildFile, string[] lines)
{
    var dir = Path.GetDirectoryName(buildFile)!.Replace('\\', '/');
    var root = lines.Select(l => Regex.Match(l, @"\.root_source_file = b\.path\(""([^""]+)""\)")).FirstOrDefault(m => m.Success);
    return root is null ? null : $"{dir}/{root.Groups[1].Value}";
}

static IEnumerable<string> Tracked(string rootDir)
{
    string[] roots = ["src", "scripts", "examples", "tests", "build.zig", "build.zig.zon", ".github", ".editorconfig"];
    string[] skipped = ["obj", "bin", "third_party", ".zig-cache", "zig-out", "zig-pkg", "node_modules"];
    foreach (var root in roots)
    {
        var full = Path.Combine(rootDir, root);
        if (File.Exists(full)) { yield return root; continue; }
        if (!Directory.Exists(full)) continue;
        foreach (var file in Directory.EnumerateFiles(full, "*", SearchOption.AllDirectories))
        {
            var relative = Path.GetRelativePath(rootDir, file).Replace('\\', '/');
            if (relative.Split('/').Any(s => skipped.Contains(s))) continue;
            yield return relative;
        }
    }
}

static IEnumerable<string> Lines(IEnumerable<KeyValuePair<string, string[]>> files, Func<string, bool> breaks, bool outsideTests = false)
{
    foreach (var (path, lines) in files)
    {
        if (outsideTests && Segments(path).Contains("test")) continue;
        for (var i = 0; i < lines.Length; i++)
        {
            if (outsideTests && lines[i].StartsWith("test ", StringComparison.Ordinal)) break;
            if (breaks(lines[i])) yield return $"{path}:{i + 1}: {lines[i].Trim()}";
        }
    }
}

record Rule(string Name, int Ceiling, IEnumerable<string> Found);
