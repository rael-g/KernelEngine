using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.FileSystem.Native;

public unsafe partial struct ke_file
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_file *, uint64_t *)")]
    public delegate* unmanaged[Cdecl]<ke_file*, ulong*, Karnix.Result.Native.Result> size;

    [NativeTypeName("ke_result (*)(struct ke_file *, uint64_t, void *, size_t, size_t *)")]
    public delegate* unmanaged[Cdecl]<ke_file*, ulong, void*, nuint, nuint*, Karnix.Result.Native.Result> read_at;
}
