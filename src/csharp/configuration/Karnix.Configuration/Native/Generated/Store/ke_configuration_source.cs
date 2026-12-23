using System.Numerics;

using global::Karnix.Logger;

using Karnix.Result.Native;
using Karnix.Settings.Native;

namespace Karnix.Configuration.Native;

public unsafe partial struct ke_configuration_source
{
    public void* handle;

    [NativeTypeName("ke_result (*)(struct ke_configuration_source *, ke_configuration *, const char *)")]
    public delegate* unmanaged[Cdecl]<ke_configuration_source*, ke_configuration*, sbyte*, Karnix.Result.Native.Result> load;
}
