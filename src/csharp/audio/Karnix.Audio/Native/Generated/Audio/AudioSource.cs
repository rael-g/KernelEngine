using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Audio.Native;

public unsafe partial struct AudioSource
{
    [NativeTypeName("ke_name")]
    public sbyte* Clip;

    public float Volume;

    public float Pitch;

    public bool Playing;

    [NativeTypeName("ke_name")]
    public sbyte* MixerGroup;

    [NativeTypeName("ke_audio_release")]
    public AudioRelease Release;
}
