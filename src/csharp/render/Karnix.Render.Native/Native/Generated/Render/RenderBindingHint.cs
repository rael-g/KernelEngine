using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct RenderBindingHint
{
    [NativeTypeName("const char *")]
    public sbyte* Name;

    [NativeTypeName("uint32_t")]
    public uint Flags;
}
