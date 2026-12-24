using System.Numerics;

using global::Karnix.Logger;

using Karnix.Audio.Native;
using Karnix.Io.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Audio.MiniAudio.Native;

public unsafe partial struct ke_audio_device_handle
{
    public ke_audio_device* @ref;

    [NativeTypeName("void (*)(ke_audio_device *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_device*, void> destroy;
}
