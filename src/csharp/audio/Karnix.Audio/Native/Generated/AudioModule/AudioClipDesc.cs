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

public unsafe partial struct AudioClipDesc
{
    [NativeTypeName("const char *const *")]
    public sbyte** Files;

    [NativeTypeName("uint32_t")]
    public uint FileCount;

    public float VolumeMin;

    public float VolumeMax;

    public float PitchMin;

    public float PitchMax;

    public bool Loop;
}
