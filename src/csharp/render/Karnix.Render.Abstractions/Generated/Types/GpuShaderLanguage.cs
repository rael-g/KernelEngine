using System.Numerics;

using global::Karnix.Ecs;

namespace Karnix.Render;

public enum GpuShaderLanguage : uint
{
    LangWgsl = 0,
    LangSpirv = 1,
    LangMsl = 2,
    LangDxil = 3,
}
