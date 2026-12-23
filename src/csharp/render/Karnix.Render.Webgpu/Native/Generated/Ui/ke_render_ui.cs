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

public unsafe partial struct ke_render_ui
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_render_ui *, const char *, ke_texture_handle, const ke_glyph_metrics *, uint32_t, float, float, ke_ui_font_handle *)")]
    public delegate* unmanaged[Cdecl]<ke_render_ui*, sbyte*, global::Karnix.Render.TextureHandle, global::Karnix.Text.GlyphMetrics*, uint, float, float, global::Karnix.Render.UiFontHandle*, Karnix.Result.Native.Result> load_font;
}
