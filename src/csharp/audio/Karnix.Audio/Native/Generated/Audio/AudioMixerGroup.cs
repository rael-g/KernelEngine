using System.Numerics;

using Karnix.Result.Native;

namespace Karnix.Audio.Native;

public unsafe partial struct AudioMixerGroup
{
    [NativeTypeName("ke_name")]
    public sbyte* Group;

    public float Volume;

    public bool Muted;
}
