using System.Numerics;

using global::Karnix.Logger;

using Karnix.Audio.Native;
using Karnix.Io.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Audio.MiniAudio.Native;

public unsafe partial struct ke_audio_device
{
    public void* handle;

    [NativeTypeName("uint32_t (*)(struct ke_audio_device *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_device*, uint> sample_rate;

    [NativeTypeName("uint32_t (*)(struct ke_audio_device *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_device*, uint> channels;

    [NativeTypeName("ke_result (*)(struct ke_audio_device *, ke_audio_fill_fn, void *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_device*, delegate* unmanaged[Cdecl]<void*, float*, uint, void>, void*, Karnix.Result.Native.Result> start;

    [NativeTypeName("void (*)(struct ke_audio_device *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_device*, void> stop;
}
