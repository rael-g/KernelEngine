using System.Numerics;

using global::Karnix.Common;

using Karnix.Result.Native;

namespace Karnix.Common.Native;

public unsafe partial struct ke_resource_cache_handle
{
    public ke_resource_cache* @ref;

    [NativeTypeName("void (*)(ke_resource_cache *)")]
    public delegate* unmanaged[Cdecl]<ke_resource_cache*, void> destroy;
}
