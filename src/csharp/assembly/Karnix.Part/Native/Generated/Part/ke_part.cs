using System.Numerics;

using global::Karnix.Logger;
using global::Karnix.Part;

using Karnix.Completion.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Part.Native;

public unsafe partial struct ke_part
{
    [NativeTypeName("const char *")]
    public sbyte* name;

    [NativeTypeName("const char *const *")]
    public sbyte** provides;

    [NativeTypeName("size_t")]
    public nuint provides_count;

    [NativeTypeName("const ke_part_slot *")]
    public ke_part_slot* slots;

    [NativeTypeName("size_t")]
    public nuint slot_count;

    public bool on_demand;

    public void* user_data;

    [NativeTypeName("ke_result (*)(void *, const ke_part_bound *, ke_settings *, ke_owner *)")]
    public delegate* unmanaged[Cdecl]<void*, ke_part_bound*, Karnix.Settings.Native.ke_settings*, ke_owner*, Karnix.Result.Native.Result> create;

    [NativeTypeName("void *(*)(void *, size_t)")]
    public delegate* unmanaged[Cdecl]<void*, nuint, void*> provided;

    [NativeTypeName("ke_result (*)(void *, ke_completion **)")]
    public delegate* unmanaged[Cdecl]<void*, Karnix.Completion.Native.ke_completion**, Karnix.Result.Native.Result> ready;

    [NativeTypeName("void (*)(void *)")]
    public delegate* unmanaged[Cdecl]<void*, void> pump;

    [NativeTypeName("void (*)(ke_log_callback, void *)")]
    public delegate* unmanaged[Cdecl]<delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void>, void*, void> set_log;
}
