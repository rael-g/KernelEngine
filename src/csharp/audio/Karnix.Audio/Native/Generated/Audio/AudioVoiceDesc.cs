using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Audio.Native;

public partial struct AudioVoiceDesc
{
    [NativeTypeName("ke_audio_clip")]
    public uint Clip;

    [NativeTypeName("ke_audio_group")]
    public uint Group;

    public float Volume;

    public float Pitch;

    public float Pan;

    public float Delay;

    public float FadeIn;

    public bool Loop;
}
