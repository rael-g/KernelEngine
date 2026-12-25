using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Window.Native;

[NativeTypeName("unsigned int")]
public enum WindowScreenMode : uint
{
    Windowed = 0,
    Borderless = 1,
    Exclusive = 2,
}
