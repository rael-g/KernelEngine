using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.FileSystem.Native;

public unsafe partial struct ke_file_system
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_file_system *, const char *, ke_open_file **)")]
    public delegate* unmanaged[Cdecl]<ke_file_system*, sbyte*, ke_open_file**, Karnix.Result.Native.Result> open;

    [NativeTypeName("ke_result (*)(struct ke_file_system *, ke_open_file *, uint64_t *)")]
    public delegate* unmanaged[Cdecl]<ke_file_system*, ke_open_file*, ulong*, Karnix.Result.Native.Result> size;

    [NativeTypeName("ke_result (*)(struct ke_file_system *, ke_open_file *, uint64_t, void *, size_t, size_t *)")]
    public delegate* unmanaged[Cdecl]<ke_file_system*, ke_open_file*, ulong, void*, nuint, nuint*, Karnix.Result.Native.Result> read_at;

    [NativeTypeName("void (*)(struct ke_file_system *, ke_open_file *)")]
    public delegate* unmanaged[Cdecl]<ke_file_system*, ke_open_file*, void> close;

    [NativeTypeName("ke_result (*)(struct ke_file_system *, const char *, ke_file_stat *)")]
    public delegate* unmanaged[Cdecl]<ke_file_system*, sbyte*, FileStat*, Karnix.Result.Native.Result> stat;

    [NativeTypeName("ke_result (*)(struct ke_file_system *, const char *, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_file_system*, sbyte*, void*, nuint, Karnix.Result.Native.Result> write_file;
}
