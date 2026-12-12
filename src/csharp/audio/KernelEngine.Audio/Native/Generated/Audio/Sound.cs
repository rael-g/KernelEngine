using System.Numerics;

using KernelEngine.Result.Native;

namespace KernelEngine.Audio.Native;

public unsafe partial struct Sound
{
    [NativeTypeName("ke_name")]
    public sbyte* Path;

    public float Volume;

    public float Pitch;

    public bool Loop;

    public bool Playing;

    [NativeTypeName("ke_sound_release")]
    public SoundRelease Release;

    [NativeTypeName("ke_audio_sound")]
    public uint Clip;

    [NativeTypeName("ke_audio_voice")]
    public uint Voice;
}
