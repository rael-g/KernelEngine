using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.FileSystem.Native;

public unsafe partial struct ke_file_handle
{
    public ke_file* @ref;

    [NativeTypeName("void (*)(ke_file *)")]
    public delegate* unmanaged[Cdecl]<ke_file*, void> destroy;
}
