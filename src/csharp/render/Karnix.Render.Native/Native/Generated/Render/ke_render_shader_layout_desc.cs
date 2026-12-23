using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_render_shader_layout_desc
{
    [NativeTypeName("const char *")]
    public sbyte* shader;

    [NativeTypeName("uint32_t")]
    public uint stages;

    [NativeTypeName("const ke_render_binding_hint *")]
    public RenderBindingHint* hints;

    [NativeTypeName("uint32_t")]
    public uint hint_count;
}
