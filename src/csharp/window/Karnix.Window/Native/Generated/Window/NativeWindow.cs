using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Window.Native;

public unsafe partial struct NativeWindow
{
    [NativeTypeName("ke_native_window_kind")]
    public NativeWindowKind Kind;

    public void* Display;

    public void* Window;
}
