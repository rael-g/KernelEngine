using System.Numerics;

using global::Karnix.Render;

using Karnix.Result.Native;
using Karnix.Text.Native;

namespace Karnix.Asset.Native;

public unsafe partial struct ke_asset_loader_handle
{
    public ke_asset_loader* @ref;

    [NativeTypeName("void (*)(ke_asset_loader *)")]
    public delegate* unmanaged[Cdecl]<ke_asset_loader*, void> destroy;
}
