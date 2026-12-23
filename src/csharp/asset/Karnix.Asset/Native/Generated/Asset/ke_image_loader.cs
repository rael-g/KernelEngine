using System.Numerics;

using global::Karnix.Render;

using Karnix.Result.Native;
using Karnix.Text.Native;

namespace Karnix.Asset.Native;

public unsafe partial struct ke_image_loader
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_image_loader *, const char *, ke_texture_data **)")]
    public delegate* unmanaged[Cdecl]<ke_image_loader*, sbyte*, ke_texture_data**, Karnix.Result.Native.Result> load_image;

    [NativeTypeName("void (*)(struct ke_image_loader *, ke_texture_data *)")]
    public delegate* unmanaged[Cdecl]<ke_image_loader*, ke_texture_data*, void> free_image;
}
