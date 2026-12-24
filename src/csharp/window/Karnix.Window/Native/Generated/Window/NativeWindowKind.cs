using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Window.Native;

[NativeTypeName("unsigned int")]
public enum NativeWindowKind : uint
{
    None = 0,
    Win32 = 1,
    Xlib = 2,
    Wayland = 3,
    MetalLayer = 4,
    Android = 5,
}
