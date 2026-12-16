#!/usr/bin/env dotnet run

using System.Runtime.CompilerServices;

static string ScriptDir([CallerFilePath] string path = "") => Path.GetDirectoryName(path)!;
var docsDir = Path.Combine(Path.GetFullPath(Path.Combine(ScriptDir(), "..")), "docs");

File.Copy(Path.Combine(docsDir, "README.md"), Path.Combine(docsDir, "index.md"), overwrite: true);
Console.WriteLine("wrote docs/index.md from docs/README.md");
return 0;
