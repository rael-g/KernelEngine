using System.Numerics;

using global::Karnix.Logger;

using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Configuration.Native;

public unsafe partial struct ke_configuration
{
    public void* handle;

    [NativeTypeName("int64_t (*)(struct ke_configuration *, const char *, const char *, int64_t)")]
    public delegate* unmanaged[Cdecl]<ke_configuration*, sbyte*, sbyte*, long, long> get_int;

    [NativeTypeName("double (*)(struct ke_configuration *, const char *, const char *, double)")]
    public delegate* unmanaged[Cdecl]<ke_configuration*, sbyte*, sbyte*, double, double> get_double;

    [NativeTypeName("bool (*)(struct ke_configuration *, const char *, const char *, bool)")]
    public delegate* unmanaged[Cdecl]<ke_configuration*, sbyte*, sbyte*, bool, bool> get_bool;

    [NativeTypeName("const char *(*)(struct ke_configuration *, const char *, const char *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_configuration*, sbyte*, sbyte*, sbyte*, sbyte*> get_string;

    [NativeTypeName("ke_result (*)(struct ke_configuration *, const char *, const char *, int64_t)")]
    public delegate* unmanaged[Cdecl]<ke_configuration*, sbyte*, sbyte*, long, Karnix.Result.Native.Result> set_int;

    [NativeTypeName("ke_result (*)(struct ke_configuration *, const char *, const char *, double)")]
    public delegate* unmanaged[Cdecl]<ke_configuration*, sbyte*, sbyte*, double, Karnix.Result.Native.Result> set_double;

    [NativeTypeName("ke_result (*)(struct ke_configuration *, const char *, const char *, bool)")]
    public delegate* unmanaged[Cdecl]<ke_configuration*, sbyte*, sbyte*, bool, Karnix.Result.Native.Result> set_bool;

    [NativeTypeName("ke_result (*)(struct ke_configuration *, const char *, const char *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_configuration*, sbyte*, sbyte*, sbyte*, Karnix.Result.Native.Result> set_string;

    [NativeTypeName("ke_result (*)(struct ke_configuration *, const char *, ke_settings **)")]
    public delegate* unmanaged[Cdecl]<ke_configuration*, sbyte*, Karnix.Settings.Native.ke_settings**, Karnix.Result.Native.Result> section;

    [NativeTypeName("ke_result (*)(struct ke_configuration *, const char *, ke_configuration_child_func, void *)")]
    public delegate* unmanaged[Cdecl]<ke_configuration*, sbyte*, delegate* unmanaged[Cdecl]<sbyte*, void*, void>, void*, Karnix.Result.Native.Result> for_each_child;
}
