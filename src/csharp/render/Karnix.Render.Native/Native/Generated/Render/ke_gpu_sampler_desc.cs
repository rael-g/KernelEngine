using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_gpu_sampler_desc
{
    [NativeTypeName("const char *")]
    public sbyte* label;

    [NativeTypeName("ke_gpu_filter")]
    public global::Karnix.Render.GpuFilter min_filter;

    [NativeTypeName("ke_gpu_filter")]
    public global::Karnix.Render.GpuFilter mag_filter;

    [NativeTypeName("ke_gpu_sampler_mipmap_filter")]
    public global::Karnix.Render.GpuSamplerMipmapFilter mipmap_filter;

    [NativeTypeName("ke_gpu_address_mode")]
    public global::Karnix.Render.GpuAddressMode address_mode_u;

    [NativeTypeName("ke_gpu_address_mode")]
    public global::Karnix.Render.GpuAddressMode address_mode_v;

    [NativeTypeName("ke_gpu_address_mode")]
    public global::Karnix.Render.GpuAddressMode address_mode_w;

    public float lod_min_clamp;

    public float lod_max_clamp;

    [NativeTypeName("ke_gpu_compare_function")]
    public global::Karnix.Render.GpuCompareFunction compare;

    [NativeTypeName("uint16_t")]
    public ushort max_anisotropy;
}
