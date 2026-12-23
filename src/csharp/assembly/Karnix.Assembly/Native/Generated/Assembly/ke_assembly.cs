using System.Numerics;

using global::Karnix.Assembly;
using global::Karnix.Logger;

using Karnix.Part.Native;
using Karnix.Result.Native;

namespace Karnix.Assembly.Native;

public unsafe partial struct ke_assembly
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_assembly *, ke_log_callback, void *)")]
    public delegate* unmanaged[Cdecl]<ke_assembly*, delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void>, void*, Karnix.Result.Native.Result> route_log;

    [NativeTypeName("ke_result (*)(struct ke_assembly *, const ke_part *)")]
    public delegate* unmanaged[Cdecl]<ke_assembly*, Karnix.Part.Native.ke_part*, Karnix.Result.Native.Result> add_part;

    [NativeTypeName("ke_result (*)(struct ke_assembly *, ke_composition_template_fn)")]
    public delegate* unmanaged[Cdecl]<ke_assembly*, delegate* unmanaged[Cdecl]<ke_composition_handle*, Karnix.Result.Native.Result>, Karnix.Result.Native.Result> add_template;

    [NativeTypeName("ke_result (*)(struct ke_assembly *, const char *, const char *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_assembly*, sbyte*, sbyte*, sbyte*, Karnix.Result.Native.Result> add_instance;

    [NativeTypeName("ke_result (*)(struct ke_assembly *, const char *, const char *, void *)")]
    public delegate* unmanaged[Cdecl]<ke_assembly*, sbyte*, sbyte*, void*, Karnix.Result.Native.Result> add_external;

    [NativeTypeName("ke_result (*)(struct ke_assembly *, const char *, const char *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_assembly*, sbyte*, sbyte*, sbyte*, Karnix.Result.Native.Result> bind;

    [NativeTypeName("ke_result (*)(struct ke_assembly *, const char *, const char *, const char *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_assembly*, sbyte*, sbyte*, sbyte*, sbyte*, Karnix.Result.Native.Result> order;

    [NativeTypeName("ke_result (*)(struct ke_assembly *, const char *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_assembly*, sbyte*, sbyte*, Karnix.Result.Native.Result> set_default;

    [NativeTypeName("ke_result (*)(struct ke_assembly *, ke_assembly_report_fn, void *)")]
    public delegate* unmanaged[Cdecl]<ke_assembly*, delegate* unmanaged[Cdecl]<void*, global::Karnix.Assembly.AssemblyFailure, sbyte*, sbyte*, sbyte*, void>, void*, Karnix.Result.Native.Result> resolve;

    [NativeTypeName("ke_result (*)(struct ke_assembly *)")]
    public delegate* unmanaged[Cdecl]<ke_assembly*, Karnix.Result.Native.Result> advance;

    [NativeTypeName("ke_result (*)(struct ke_assembly *, const char *, const char *, void **)")]
    public delegate* unmanaged[Cdecl]<ke_assembly*, sbyte*, sbyte*, void**, Karnix.Result.Native.Result> get;
}
