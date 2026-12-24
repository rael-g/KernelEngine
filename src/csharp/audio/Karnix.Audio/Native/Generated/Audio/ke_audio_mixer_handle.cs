using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Audio.Native;

public unsafe partial struct ke_audio_mixer_handle
{
    public ke_audio_mixer* @ref;

    [NativeTypeName("void (*)(ke_audio_mixer *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_mixer*, void> destroy;
}
