using System.Numerics;

using global::Karnix.Logger;
using global::Karnix.Render;

using Karnix.Common.Native;
using Karnix.Part.Native;
using Karnix.Result.Native;

namespace Karnix.View.Native;

public unsafe partial struct ke_view_space_handle
{
    public ke_view_space* @ref;

    [NativeTypeName("void (*)(ke_view_space *)")]
    public delegate* unmanaged[Cdecl]<ke_view_space*, void> destroy;
}
