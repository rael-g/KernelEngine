using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.FileSystem.Native;

public unsafe partial struct ke_file_system
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_file_system *, const char *, ke_file_handle *)")]
    public delegate* unmanaged[Cdecl]<ke_file_system*, sbyte*, ke_file_handle*, Karnix.Result.Native.Result> open;

    [NativeTypeName("ke_result (*)(struct ke_file_system *, const char *, ke_file_stat *)")]
    public delegate* unmanaged[Cdecl]<ke_file_system*, sbyte*, FileStat*, Karnix.Result.Native.Result> stat;

    [NativeTypeName("ke_result (*)(struct ke_file_system *, const char *, const void *, size_t)")]
    public delegate* unmanaged[Cdecl]<ke_file_system*, sbyte*, void*, nuint, Karnix.Result.Native.Result> write_file;
}
