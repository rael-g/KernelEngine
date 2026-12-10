#!/usr/bin/env dotnet run

using System.Diagnostics;
using System.Text;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

var includes = new List<string>();
var headers = new List<string>();
string? outDir = null;
string zig = "zig";
var statuses = new Dictionary<string, string>();
for (var i = 0; i < args.Length; i++)
{
    switch (args[i])
    {
        case "--out": outDir = args[++i]; break;
        case "--zig": zig = args[++i]; break;
        case "--include": includes.Add(Path.GetFullPath(args[++i])); break;
        case "--status": var parts = args[++i].Split(':'); statuses[parts[0]] = parts[1]; break;
        default: headers.Add(Path.GetFullPath(args[i])); break;
    }
}
if (outDir is null || includes.Count == 0 || headers.Count == 0)
{
    Console.Error.WriteLine("usage: kabic_to_ann.cs --out <dir> --include <dir>... [--zig <zig>] [--status <enum>:<success member>]... <header>...");
    return 2;
}

var skipped = new SortedDictionary<string, int>(StringComparer.Ordinal);
var tablesOfThread = new ThreadLocal<HashSet<string>>(() => []);
var contextAt = new System.Collections.Concurrent.ConcurrentDictionary<string, int>();
var written = 0;
Parallel.ForEach(headers, new ParallelOptions { MaxDegreeOfParallelism = 4 }, header =>
{
    var lines = Convert(header);
    var relative = RelativeToInclude(header);
    var target = Path.Combine(outDir, relative + ".ann");
    if (lines.Count == 0)
    {
        if (File.Exists(target)) File.Delete(target);
        return;
    }
    Directory.CreateDirectory(Path.GetDirectoryName(target)!);
    File.WriteAllText(target, string.Join('\n', lines) + "\n");
    Interlocked.Increment(ref written);
});
foreach (var (tag, count) in skipped) Console.Error.WriteLine($"not converted: [{tag}] x{count}");
Console.WriteLine($"{written} manifests written to {outDir}");
return 0;

string RelativeToInclude(string header)
{
    var root = includes.Where(d => header.StartsWith(d + Path.DirectorySeparatorChar, StringComparison.Ordinal)).OrderByDescending(d => d.Length).FirstOrDefault()
        ?? throw new InvalidOperationException($"{header} is under no --include directory");
    return Path.GetRelativePath(root, header).Replace('\\', '/');
}

List<string> Convert(string header)
{
    var ast = Dump(header);
    var bytes = File.ReadAllText(header);
    var lines = new List<string>();
    string? file = null;
    string? seen = null;
    tablesOfThread.Value = ast["inner"]!.AsArray().OfType<JsonObject>()
        .Where(n => n["kind"]?.GetValue<string>() == "RecordDecl" && n["name"] is not null && n["completeDefinition"]?.GetValue<bool>() == true && IsTable(n))
        .Select(n => n["name"]!.GetValue<string>()).ToHashSet();
    foreach (var typedef in ast["inner"]!.AsArray().OfType<JsonObject>())
    {
        seen = FileOf(typedef) ?? seen;
        if (typedef["kind"]?.GetValue<string>() != "TypedefDecl" || seen is null) continue;
        var typedefName = typedef["name"]!.GetValue<string>();
        var typedefTarget = typedef["type"]?["qualType"]?.GetValue<string>() ?? "";
        if (!typedefTarget.Contains("(*)", StringComparison.Ordinal) || contextAt.ContainsKey(typedefName)) continue;
        var (_, _, typedefDocs, _, _) = Doc(typedef);
        var typedefNames = ParameterNames(typedef, File.ReadAllText(seen), typedefName, SplitParameters(typedefTarget).Count);
        var at = typedefNames.FindIndex(n => typedefDocs.TryGetValue(n, out var t) && t.Contains("context"));
        if (at >= 0) contextAt[typedefName] = at;
    }
    foreach (var node in ast["inner"]!.AsArray().OfType<JsonObject>())
    {
        file = FileOf(node) ?? file;
        if (file is null || Path.GetFullPath(file) != header) continue;
        var kind = node["kind"]?.GetValue<string>();
        var name = node["name"]?.GetValue<string>();
        switch (kind)
        {
            case "FunctionDecl" when name is not null:
                Function(lines, node, name);
                break;
            case "TypedefDecl" when name is not null:
                Typedef(lines, node, name, bytes);
                break;
            case "EnumDecl" when name is not null && statuses.TryGetValue(name, out var success):
                lines.Add($"{name} ann.status(type: {name}, success: {success})");
                break;
            case "RecordDecl" when name is not null && node["completeDefinition"]?.GetValue<bool>() == true:
                Record(lines, node, name, bytes);
                break;
        }
    }
    foreach (var typedef in ast["inner"]!.AsArray().OfType<JsonObject>().Where(n => n["kind"]?.GetValue<string>() == "TypedefDecl"))
    {
        file = FileOf(typedef) ?? file;
        if (file is null || Path.GetFullPath(file) != header) continue;
        var name = typedef["name"]!.GetValue<string>();
        var target = typedef["type"]?["qualType"]?.GetValue<string>() ?? "";
        if (statuses.TryGetValue(name, out var success) && target.StartsWith("enum ", StringComparison.Ordinal) is false && !lines.Contains($"{name} ann.status(type: {name}, success: {success})"))
            lines.Add($"{name} ann.status(type: {name}, success: {success})");
    }
    return lines.Distinct().ToList();
}

void Function(List<string> lines, JsonObject node, string name)
{
    var (summaryTags, _, paramDocs, returnTags, _) = Doc(node);
    var parameters = (node["inner"] as JsonArray ?? []).OfType<JsonObject>().Where(c => c["kind"]?.GetValue<string>() == "ParmVarDecl").ToList();
    var names = parameters.Select((p, i) => p["name"]?.GetValue<string>() ?? i.ToString()).ToList();
    var types = parameters.Select(p => p["type"]?["qualType"]?.GetValue<string>() ?? "").ToList();
    var found = Annotations(returnTags.Concat(summaryTags).ToList(), names, names, "return", "", names.FirstOrDefault());
    if (found.Count > 0) lines.Add($"{name} {string.Join(' ', found)}");
    ParameterLines(lines, name, names, types, paramDocs, false, names.FirstOrDefault());
}

void ParameterLines(List<string> lines, string key, List<string> names, List<string> types, Dictionary<string, List<string>> docs, bool callback, string? self)
{
    List<string> TagsOf(int i) => docs.TryGetValue(names[i], out var d) ? d : [];
    var contexts = new Dictionary<int, (int Callback, int Index, string Scope)>();
    for (var i = 0; i < names.Count; i++)
    {
        var tags = TagsOf(i);
        var closure = tags.FirstOrDefault(t => t.StartsWith("closure:", StringComparison.Ordinal));
        int target = -1;
        var scope = "call";
        if (closure is not null) target = names.IndexOf(closure["closure:".Length..].Trim());
        else if (tags.Contains("callback") && self is null)
        {
            target = Enumerable.Range(i + 1, names.Count - i - 1).FirstOrDefault(j => TagsOf(j).Contains("context"), -1);
            scope = "owner";
        }
        if (target < 0) continue;
        var typeName = Regex.Replace(types[i], @"\bconst\b|\s", "");
        if (contextAt.TryGetValue(typeName, out var at)) contexts[target] = (i, at, scope);
        else Skip("closure-without-callback-type");
    }
    var all = new List<List<string>>();
    for (var i = 0; i < names.Count; i++)
    {
        var found = Annotations(TagsOf(i), names, names, "param", types[i], self, callback);
        if (contexts.TryGetValue(i, out var c)) found.Add($"ann.context(callback: {Name(names, c.Callback)}, index: {c.Index}, scope: {c.Scope})");
        all.Add(found);
    }
    var trailing = true;
    for (var i = names.Count - 1; i >= 0; i--)
    {
        var hasDefault = all[i].Any(a => a.StartsWith("ann.default", StringComparison.Ordinal));
        if (!hasDefault) trailing = false;
        else if (!trailing && !callback)
        {
            all[i].RemoveAll(a => a.StartsWith("ann.default", StringComparison.Ordinal));
            Skip("default-before-required");
        }
    }
    for (var i = 0; i < names.Count; i++)
        if (all[i].Count > 0) lines.Add($"{key}.{(callback || IsPositional(names[i]) ? i.ToString() : names[i])} {string.Join(' ', all[i])}");
}

string Name(List<string> names, int i) => IsPositional(names[i]) ? i.ToString() : names[i];

bool IsPositional(string name) => Regex.IsMatch(name, @"^\d+$");

void Typedef(List<string> lines, JsonObject node, string name, string text)
{
    var (summaryTags, _, paramDocs, _, _) = Doc(node);
    var target = node["type"]?["qualType"]?.GetValue<string>() ?? "";
    if (summaryTags.Contains("id") && !target.Contains('(') && !target.Contains('*'))
    {
        lines.Add($"{name} ann.id");
        summaryTags = summaryTags.Where(t => t != "id").ToList();
    }
    foreach (var tag in summaryTags.Where(t => t is not ("interface" or "owner"))) Skip(tag);
    if (!target.Contains("(*)", StringComparison.Ordinal)) return;
    var types = SplitParameters(target);
    var names = ParameterNames(node, text, name, types.Count);
    ParameterLines(lines, name, names, types, paramDocs, true, null);
}

void Record(List<string> lines, JsonObject node, string name, string text)
{
    var (structTags, _, _, _, _) = Doc(node);
    var fields = (node["inner"] as JsonArray ?? []).OfType<JsonObject>().Where(c => c["kind"]?.GetValue<string>() == "FieldDecl").ToList();
    var fieldNames = fields.Select(f => f["name"]?.GetValue<string>() ?? "").ToList();
    var isSlot = fields.Select(f => (f["type"]?["qualType"]?.GetValue<string>() ?? "").Contains("(*)", StringComparison.Ordinal)).ToList();
    var table = IsTable(node);
    var owner = fieldNames.Contains("ref") && fieldNames.Contains("destroy") && fieldNames.Count == 2;
    if (owner && (structTags.Contains("owner") || name.EndsWith("_handle", StringComparison.Ordinal) || name == "ke_owner")) lines.Add($"{name} ann.owner(value: ref, release: destroy)");
    if (!table && isSlot.Contains(true))
        Console.Error.WriteLine($"not a table: {name} has data fields {string.Join(", ", fields.Where((f, i) => !isSlot[i]).Select(f => f["name"]?.GetValue<string>()))}");
    var self = table ? SelfOf(fields, text) ?? "self" : null;
    foreach (var tag in structTags.Where(t => t is not ("owner" or "interface"))) Skip(tag);
    if (table)
    {
        lines.Add($"{name} ann.table(self: {self})");
        if (fieldNames.Contains("handle")) lines.Add($"{name}.handle ann.hidden");
    }
    foreach (var (field, index) in fields.Select((f, i) => (f, i)))
    {
        var fieldName = field["name"]?.GetValue<string>() ?? "";
        var qual = field["type"]?["qualType"]?.GetValue<string>() ?? "";
        var (tags, _, paramDocs, returnTags, _) = Doc(field);
        List<string> parameters = [];
        List<string> types = [];
        if (isSlot[index])
        {
            types = SplitParameters(qual);
            parameters = ParameterNames(field, text, fieldName, types.Count);
        }
        var found = Annotations(isSlot[index] ? returnTags.Concat(tags).ToList() : tags, fieldNames.Concat(parameters).ToList(), parameters, isSlot[index] ? "return" : "field", isSlot[index] ? "" : qual, null);
        if (found.Count > 0) lines.Add($"{name}.{fieldName} {string.Join(' ', found)}");
        if (isSlot[index]) ParameterLines(lines, $"{name}.{fieldName}", parameters, types, paramDocs, false, table ? null : parameters.FirstOrDefault());
    }
}

bool IsTable(JsonObject record)
{
    var fields = (record["inner"] as JsonArray ?? []).OfType<JsonObject>().Where(c => c["kind"]?.GetValue<string>() == "FieldDecl").ToList();
    var slots = fields.Where(f => (f["type"]?["qualType"]?.GetValue<string>() ?? "").Contains("(*)", StringComparison.Ordinal)).ToList();
    return slots.Count > 0 && fields.Except(slots).All(f => f["name"]?.GetValue<string>() == "handle");
}

List<string> Annotations(List<string> tags, List<string> siblings, List<string> parameters, string place, string type, string? self, bool callback = false)
{
    var found = new List<string>();
    var pointer = type.Contains('*');
    var outParameter = tags.Any(t => t == "out");
    foreach (var tag in tags)
    {
        var colon = tag.IndexOf(':');
        var word = colon < 0 ? tag : tag[..colon];
        var value = colon < 0 ? null : tag[(colon + 1)..].Trim();
        switch (word)
        {
            case "out" when place == "param" && PointsToTable(type): Skip("out-of-a-table"); break;
            case "out" when place == "param": found.Add("ann.out"); break;
            case "inout" when place == "param": found.Add("ann.inout"); break;
            case "optional" or "nullable": found.Add("ann.optional"); break;
            case "utf8": found.Add("ann.text"); break;
            case "array_of" or "bytes_of" when value is not null && place is "param" or "field" && siblings.Contains(value):
                found.Add($"ann.sequence(count: {value})"); break;
            case "bool": found.Add("ann.bool"); break;
            case "enum" when value is not null: found.Add($"ann.enum(type: {value})"); break;
            case "default" when value is not null && Regex.IsMatch(value, @"^-?\d+$"): found.Add($"ann.default(value: {value})"); break;
            case "default" when value is not null && place == "field" && Regex.IsMatch(value, @"^-?\d+\.\d+$"): found.Add($"ann.default(value: {value})"); break;
            case "default" when value == "none" && pointer: found.Add("ann.default(value: null)"); break;
            case "default" when value is not null && Regex.IsMatch(value, @"^[A-Z][A-Z0-9_]+$"): found.Add($"ann.default(value: {value})"); break;
            case "borrowed" when place == "param" && callback: found.Add("ann.borrowed(scope: call)"); break;
            case "borrowed" when place == "param" && outParameter: found.Add(self is null ? "ann.borrowed(scope: owner)" : $"ann.borrowed(scope: owner, param: {self})"); break;
            case "borrowed" when place == "return": found.Add(self is null ? "ann.borrowed(scope: owner)" : $"ann.borrowed(scope: owner, param: {self})"); break;
            case "borrowed" when place == "param": break;
            case "context" or "closure" or "callback": break;
            default: Skip(tag); break;
        }
    }
    return found.Distinct().ToList();
}

bool PointsToTable(string type)
{
    var m = Regex.Match(type, @"^(?:const\s+)?(?:struct\s+)?(\w+)\s*\*\s*\*$");
    return m.Success && tablesOfThread.Value!.Contains(m.Groups[1].Value);
}

void Skip(string tag)
{
    var word = tag.Contains(':') ? tag[..tag.IndexOf(':')] : tag;
    lock (skipped) skipped[word] = skipped.GetValueOrDefault(word) + 1;
}

string? SelfOf(List<JsonObject> fields, string text)
{
    foreach (var field in fields)
    {
        var qual = field["type"]?["qualType"]?.GetValue<string>() ?? "";
        if (!qual.Contains("(*)", StringComparison.Ordinal)) continue;
        var names = ParameterNames(field, text, field["name"]!.GetValue<string>(), SplitParameters(qual).Count);
        if (names.Count > 0 && !Regex.IsMatch(names[0], @"^\d+$")) return names[0];
    }
    return null;
}

List<string> SplitParameters(string qual)
{
    var open = qual.IndexOf("(*)", StringComparison.Ordinal) + 3;
    var start = qual.IndexOf('(', open);
    var end = qual.LastIndexOf(')');
    var list = new List<string>();
    if (start < 0 || end <= start) return list;
    var depth = 0;
    var current = new StringBuilder();
    foreach (var c in qual[(start + 1)..end])
    {
        if (c == '(') depth++;
        if (c == ')') depth--;
        if (c == ',' && depth == 0) { list.Add(current.ToString().Trim()); current.Clear(); continue; }
        current.Append(c);
    }
    if (current.ToString().Trim() is { Length: > 0 } last) list.Add(last);
    return list.Count == 1 && list[0] == "void" ? [] : list;
}

List<string> ParameterNames(JsonObject node, string text, string declared, int count)
{
    var range = node["range"];
    var begin = range?["begin"]?["offset"]?.GetValue<int>();
    var end = range?["end"]?["offset"]?.GetValue<int>();
    var names = new List<string>();
    if (begin is { } b && end is { } e && e >= b)
    {
        var tokenLength = range!["end"]?["tokLen"]?.GetValue<int>() ?? 0;
        var slice = text.Length >= e ? text[b..Math.Min(text.Length, e + tokenLength)] : "";
        var match = Regex.Match(slice, @"\(\s*\*\s*" + Regex.Escape(declared) + @"\s*\)\s*\((?<list>.*)\)", RegexOptions.Singleline);
        if (match.Success)
        {
            var depth = 0;
            var current = new StringBuilder();
            var parts = new List<string>();
            foreach (var c in match.Groups["list"].Value)
            {
                if (c == '(') depth++;
                if (c == ')') depth--;
                if (c == ',' && depth == 0) { parts.Add(current.ToString()); current.Clear(); continue; }
                current.Append(c);
            }
            parts.Add(current.ToString());
            foreach (var part in parts)
            {
                var m = Regex.Match(part.Trim(), @"(\w+)\s*(\[[^\]]*\])?$");
                names.Add(m.Success && part.Trim() != "void" && Regex.IsMatch(part, @"[\s\*]" + m.Groups[1].Value + @"\s*(\[[^\]]*\])?\s*$") ? m.Groups[1].Value : names.Count.ToString());
            }
        }
    }
    while (names.Count < count) names.Add(names.Count.ToString());
    return names.Take(count).ToList();
}

(List<string> SummaryTags, string Summary, Dictionary<string, List<string>> Params, List<string> ReturnTags, string ReturnDoc) Doc(JsonObject node)
{
    var summary = new List<string>();
    var paramChunks = new Dictionary<string, List<string>>();
    var returnChunks = new List<string>();
    void Walk(JsonObject n, List<string> sink)
    {
        var kind = n["kind"]?.GetValue<string>();
        if (kind == "ParamCommandComment")
        {
            var pname = n["param"]?.GetValue<string>() ?? "";
            sink = paramChunks.TryGetValue(pname, out var existing) ? existing : paramChunks[pname] = [];
        }
        else if (kind == "BlockCommandComment" && n["name"]?.GetValue<string>() == "return") sink = returnChunks;
        else if (kind == "TextComment") sink.Add(n["text"]?.GetValue<string>() ?? "");
        else if (kind == "InlineCommandComment" && n["args"] is JsonArray words)
            foreach (var w in words) sink.Add(w!.GetValue<string>());
        if (n["inner"] is JsonArray inner) foreach (var c in inner.OfType<JsonObject>()) Walk(c, sink);
    }
    if (node["inner"] is JsonArray all && all.OfType<JsonObject>().FirstOrDefault(c => c["kind"]?.GetValue<string>() == "FullComment") is { } full) Walk(full, summary);
    return (Tags(summary).Tags, Tags(summary).Text, paramChunks.ToDictionary(kv => kv.Key, kv => Tags(kv.Value).Tags), Tags(returnChunks).Tags, Tags(returnChunks).Text);
}

(List<string> Tags, string Text) Tags(List<string> chunks)
{
    var raw = string.Join(' ', chunks).Trim();
    var tags = new List<string>();
    var block = new Regex(@"^\s*\[([^\]]+)\]\s*");
    while (block.Match(raw) is { Success: true } m)
    {
        tags.AddRange(m.Groups[1].Value.Split(',').Select(t => t.Trim()));
        raw = block.Replace(raw, "", 1);
    }
    return (tags, raw);
}

string? FileOf(JsonObject node)
{
    var loc = node["loc"] as JsonObject;
    return loc?["file"]?.GetValue<string>() ?? loc?["expansionLoc"]?["file"]?.GetValue<string>() ?? loc?["spellingLoc"]?["file"]?.GetValue<string>();
}

JsonObject Dump(string header)
{
    var dir = Path.Combine(Path.GetTempPath(), "kabic_to_ann_" + Guid.NewGuid().ToString("N"));
    Directory.CreateDirectory(dir);
    try
    {
        var unit = Path.Combine(dir, "tu.c");
        File.WriteAllText(unit, $"#include \"{header.Replace('\\', '/')}\"\n");
        var info = new ProcessStartInfo(zig) { RedirectStandardOutput = true, RedirectStandardError = true };
        info.Environment["ZIG_LOCAL_CACHE_DIR"] = Path.Combine(dir, "zig-cache");
        foreach (var a in new[] { "cc", "-std=c2x", "-Xclang", "-ast-dump=json", "-fsyntax-only", "-fparse-all-comments", unit }) info.ArgumentList.Add(a);
        foreach (var d in includes) { info.ArgumentList.Add("-I"); info.ArgumentList.Add(d); }
        using var process = Process.Start(info)!;
        var error = process.StandardError.ReadToEndAsync();
        var output = process.StandardOutput.ReadToEnd();
        process.WaitForExit();
        if (output.Length < 2 || output[0] != '{') throw new InvalidOperationException($"{header} did not parse:\n{error.Result}");
        return JsonNode.Parse(output)!.AsObject();
    }
    finally
    {
        Directory.Delete(dir, recursive: true);
    }
}
