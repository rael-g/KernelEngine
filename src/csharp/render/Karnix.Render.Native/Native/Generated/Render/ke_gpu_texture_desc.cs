using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_gpu_texture_desc
{
    [NativeTypeName("const char *")]
    public sbyte* label;

    [NativeTypeName("uint32_t")]
    public uint width;

    [NativeTypeName("uint32_t")]
    public uint height;

    [NativeTypeName("uint32_t")]
    public uint depth_or_array_layers;

    [NativeTypeName("ke_gpu_texture_format")]
    public global::Karnix.Render.GpuTextureFormat format;

    [NativeTypeName("ke_gpu_texture_dimension")]
    public global::Karnix.Render.GpuTextureDimension dimension;

    [NativeTypeName("ke_gpu_texture_usage")]
    public uint usage;

    [NativeTypeName("uint8_t")]
    public byte mip_level_count;

    [NativeTypeName("uint8_t")]
    public byte sample_count;

    [NativeTypeName("const void *")]
    public void* initial_data;

    [NativeTypeName("uint32_t")]
    public uint initial_data_size;
}
