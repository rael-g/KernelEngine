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
}
