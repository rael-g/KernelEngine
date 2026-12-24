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

public unsafe partial struct ke_audio_clips
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_audio_clips *, const char *, const ke_audio_clip_desc *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_clips*, sbyte*, AudioClipDesc*, Karnix.Result.Native.Result> create;

    [NativeTypeName("ke_result (*)(struct ke_audio_clips *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_audio_clips*, sbyte*, Karnix.Result.Native.Result> remove;
}
