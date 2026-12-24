using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Framework.Nodes;
using global::Karnix.Logger;

using Karnix.Ecs.Native;
using Karnix.Framework.Nodes.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;
using Karnix.Settings.Native;

namespace Karnix.Audio.Native;

public unsafe partial struct ke_audio_clips_handle
{
    public ke_audio_clips* @ref;

    [NativeTypeName("void (*)(ke_audio_clips *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_clips*, void> destroy;
}
