using System.Numerics;

using global::Karnix.Ecs;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Result.Native;

namespace Karnix.Render.Native;

public unsafe partial struct ke_gpu_shader_module_desc
{
    [NativeTypeName("const char *")]
    public sbyte* label;

    [NativeTypeName("const void *")]
    public void* code;

    [NativeTypeName("size_t")]
    public nuint byte_size;
}
