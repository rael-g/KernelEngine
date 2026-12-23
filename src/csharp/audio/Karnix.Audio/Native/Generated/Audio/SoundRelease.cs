using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Audio.Native;

[NativeTypeName("unsigned int")]
public enum SoundRelease : uint
{
    Keep = 0,
    WhenDone = 1,
}
