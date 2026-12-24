using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Audio.Native;

[NativeTypeName("unsigned int")]
public enum AudioRelease : uint
{
    Keep = 0,
    WhenDone = 1,
}
