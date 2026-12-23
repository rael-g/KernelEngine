using System.Numerics;

using Karnix.Completion.Native;
using Karnix.FileSystem.Native;
using Karnix.Result.Native;

namespace Karnix.Io.Native;

public unsafe partial struct ke_io_handle
{
    public ke_io* @ref;

    [NativeTypeName("void (*)(ke_io *)")]
    public delegate* unmanaged[Cdecl]<ke_io*, void> destroy;
}
