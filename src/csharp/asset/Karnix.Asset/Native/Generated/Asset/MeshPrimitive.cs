using System.Numerics;

using global::Karnix.Render;

using Karnix.Result.Native;
using Karnix.Text.Native;

namespace Karnix.Asset.Native;

[NativeTypeName("unsigned int")]
public enum MeshPrimitive : uint
{
    Quad = 0,
    Plane = 1,
    Cube = 2,
    Sphere = 3,
}
