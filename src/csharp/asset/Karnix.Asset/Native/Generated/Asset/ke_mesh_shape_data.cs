using System.Numerics;

using global::Karnix.Render;

using Karnix.Result.Native;
using Karnix.Text.Native;

namespace Karnix.Asset.Native;

public unsafe partial struct ke_mesh_shape_data
{
    [NativeTypeName("ke_vertex *")]
    public Vertex* vertices;

    [NativeTypeName("uint32_t")]
    public uint vertex_count;

    [NativeTypeName("uint16_t *")]
    public ushort* indices;

    [NativeTypeName("uint32_t")]
    public uint index_count;
}
