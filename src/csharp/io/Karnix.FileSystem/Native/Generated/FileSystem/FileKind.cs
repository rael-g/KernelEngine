using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.FileSystem.Native;

[NativeTypeName("unsigned int")]
public enum FileKind : uint
{
    File = 1,
    Directory = 2,
    Other = 3,
}
