using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_gpu_render_pass_desc
{
    [NativeTypeName("const char *")]
    public sbyte* label;

    [NativeTypeName("const ke_gpu_color_attachment *")]
    public GpuColorAttachment* color_attachments;

    [NativeTypeName("uint32_t")]
    public uint color_attachment_count;

    [NativeTypeName("const ke_gpu_depth_stencil_attachment *")]
    public global::Karnix.Render.GpuDepthStencilAttachment* depth_stencil_attachment;
}
