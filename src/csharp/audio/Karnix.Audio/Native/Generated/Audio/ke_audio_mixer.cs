using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Audio.Native;

public unsafe partial struct ke_audio_mixer
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_audio_mixer *, const char *, ke_audio_clip *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, sbyte*, uint*, Karnix.Result.Native.Result> load_clip;

    [NativeTypeName("void (*)(struct ke_audio_mixer *, ke_audio_clip)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, void> unload_clip;

    [NativeTypeName("ke_result (*)(struct ke_audio_mixer *, const ke_audio_voice_desc *, ke_audio_voice *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, AudioVoiceDesc*, uint*, Karnix.Result.Native.Result> voice_start;

    [NativeTypeName("void (*)(struct ke_audio_mixer *, ke_audio_voice, float)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, float, void> voice_stop;

    [NativeTypeName("bool (*)(struct ke_audio_mixer *, ke_audio_voice)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, bool> voice_playing;

    [NativeTypeName("ke_result (*)(struct ke_audio_mixer *, ke_audio_voice, float *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, float*, Karnix.Result.Native.Result> voice_position;

    [NativeTypeName("ke_result (*)(struct ke_audio_mixer *, ke_audio_voice, float)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, float, Karnix.Result.Native.Result> voice_set_volume;

    [NativeTypeName("ke_result (*)(struct ke_audio_mixer *, ke_audio_voice, float)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, float, Karnix.Result.Native.Result> voice_set_pitch;

    [NativeTypeName("ke_result (*)(struct ke_audio_mixer *, ke_audio_voice, float)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, float, Karnix.Result.Native.Result> voice_set_pan;

    [NativeTypeName("ke_result (*)(struct ke_audio_mixer *, ke_audio_voice, ke_audio_group)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, uint, Karnix.Result.Native.Result> voice_set_group;

    [NativeTypeName("ke_result (*)(struct ke_audio_mixer *, ke_audio_group, ke_audio_group *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, uint*, Karnix.Result.Native.Result> group_create;

    [NativeTypeName("void (*)(struct ke_audio_mixer *, ke_audio_group)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, void> group_destroy;

    [NativeTypeName("ke_result (*)(struct ke_audio_mixer *, ke_audio_group, ke_audio_group)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, uint, Karnix.Result.Native.Result> group_set_parent;

    [NativeTypeName("ke_result (*)(struct ke_audio_mixer *, ke_audio_group, float)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, float, Karnix.Result.Native.Result> group_set_volume;

    [NativeTypeName("ke_result (*)(struct ke_audio_mixer *, ke_audio_group, bool)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, uint, bool, Karnix.Result.Native.Result> group_set_muted;
}
