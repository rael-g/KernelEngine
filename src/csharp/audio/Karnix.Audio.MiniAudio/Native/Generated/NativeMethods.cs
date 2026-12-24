using System.Numerics;
using System.Runtime.InteropServices;

using global::Karnix.Logger;

using Karnix.Audio.Native;
using Karnix.Io.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Audio.MiniAudio.Native;

public static unsafe partial class NativeMethods
{
    [DllImport("ke_audio_miniaudio", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_audio_mixer_miniaudio_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result audio_mixer_miniaudio_create([NativeTypeName("ke_io *")] Karnix.Io.Native.ke_io* io, ke_audio_device* device, [NativeTypeName("ke_audio_mixer_handle *")] Karnix.Audio.Native.ke_audio_mixer_handle* out_mixer);

    [DllImport("ke_audio_miniaudio", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_audio_device_miniaudio_create", ExactSpelling = true)]
    [return: NativeTypeName("ke_result")]
    public static extern Karnix.Result.Native.Result audio_device_miniaudio_create([NativeTypeName("ke_settings *")] Karnix.Settings.Native.ke_settings* settings, ke_audio_device_handle* out_device);

    [DllImport("ke_audio_miniaudio", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_audio_miniaudio_set_log_callback", ExactSpelling = true)]
    public static extern void audio_miniaudio_set_log_callback([NativeTypeName("ke_log_callback")] delegate* unmanaged[Cdecl]<void*, global::Karnix.Logger.LogLevel, sbyte*, sbyte*, void> callback, void* ctx);

    [DllImport("ke_audio_miniaudio", CallingConvention = CallingConvention.Cdecl, EntryPoint = "ke_audio_miniaudio_parts", ExactSpelling = true)]
    [return: NativeTypeName("const ke_part *")]
    public static extern Karnix.Part.Native.ke_part* audio_miniaudio_parts([NativeTypeName("size_t *")] nuint* out_count);
}
