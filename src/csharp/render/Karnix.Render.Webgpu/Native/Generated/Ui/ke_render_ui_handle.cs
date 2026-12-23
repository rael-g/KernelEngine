using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Framework.Nodes;
using global::Karnix.Logger;
using global::Karnix.Render;
using global::Karnix.RenderGraph;
using global::Karnix.Text;

using Karnix.Ecs.Native;
using Karnix.Extraction.Native;
using Karnix.Framework.Nodes.Native;
using Karnix.Part.Native;
using Karnix.Render.Frame.Native;
using Karnix.Render.Native;
using Karnix.Result.Native;
using Karnix.Schedule.Native;

namespace Karnix.Render.Webgpu.Native;

public unsafe partial struct ke_render_ui_handle
{
    public ke_render_ui* @ref;

    [NativeTypeName("void (*)(ke_render_ui *)")]
    public delegate* unmanaged[Cdecl]<ke_render_ui*, void> destroy;
}
