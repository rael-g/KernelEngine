using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Window.Native;

public unsafe partial struct ke_window
{
    public void* handle;

    [NativeTypeName("bool (*)(struct ke_window *)")]
    public delegate* unmanaged[Cdecl]<ke_window*, bool> should_close;

    [NativeTypeName("void (*)(struct ke_window *)")]
    public delegate* unmanaged[Cdecl]<ke_window*, void> poll_events;

    [NativeTypeName("void (*)(struct ke_window *, int32_t *, int32_t *)")]
    public delegate* unmanaged[Cdecl]<ke_window*, int*, int*, void> get_size;

    [NativeTypeName("ke_result (*)(struct ke_window *, ke_native_window *)")]
    public delegate* unmanaged[Cdecl]<ke_window*, NativeWindow*, Karnix.Result.Native.Result> get_native_window;

    [NativeTypeName("uint32_t (*)(struct ke_window *, ke_window_event *, uint32_t)")]
    public delegate* unmanaged[Cdecl]<ke_window*, WindowEvent*, uint, uint> drain_events;

    [NativeTypeName("float (*)(struct ke_window *)")]
    public delegate* unmanaged[Cdecl]<ke_window*, float> get_scale;

    [NativeTypeName("ke_result (*)(struct ke_window *, ke_window_screen_mode)")]
    public delegate* unmanaged[Cdecl]<ke_window*, WindowScreenMode, Karnix.Result.Native.Result> set_screen_mode;
}
