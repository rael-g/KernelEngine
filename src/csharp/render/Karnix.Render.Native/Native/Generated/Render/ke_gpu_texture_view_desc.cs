using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_gpu_texture_view_desc
{
    [NativeTypeName("const char *")]
    public sbyte* label;

    [NativeTypeName("ke_gpu_texture_format")]
    public global::Karnix.Render.GpuTextureFormat format;

    [NativeTypeName("ke_gpu_texture_dimension")]
    public global::Karnix.Render.GpuTextureDimension dimension;

    [NativeTypeName("ke_gpu_texture_aspect")]
    public uint aspect;

    [NativeTypeName("uint8_t")]
    public byte base_mip_level;

    [NativeTypeName("uint8_t")]
    public byte mip_level_count;

    [NativeTypeName("uint8_t")]
    public byte base_array_layer;

    [NativeTypeName("uint8_t")]
    public byte array_layer_count;
}
