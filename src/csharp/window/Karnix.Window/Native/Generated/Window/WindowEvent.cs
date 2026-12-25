using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Window.Native;

[NativeTypeName("unsigned int")]
public enum WindowEvent : uint
{
    FocusGained = 1,
    FocusLost = 2,
    Suspended = 3,
    Resumed = 4,
    LowMemory = 5,
}
