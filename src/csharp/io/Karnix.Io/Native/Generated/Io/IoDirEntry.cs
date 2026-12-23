using System.Numerics;

using Karnix.Completion.Native;
using Karnix.FileSystem.Native;
using Karnix.Result.Native;

namespace Karnix.Io.Native;

public unsafe partial struct IoDirEntry
{
    [NativeTypeName("const char *")]
    public sbyte* Name;

    [NativeTypeName("ke_file_kind")]
    public Karnix.FileSystem.Native.FileKind Kind;
}
