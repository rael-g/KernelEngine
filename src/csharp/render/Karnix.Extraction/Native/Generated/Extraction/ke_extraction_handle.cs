using System.Numerics;

using global::Karnix.Ecs;

using Karnix.Completion.Native;
using Karnix.Ecs.Native;
using Karnix.Result.Native;

namespace Karnix.Extraction.Native;

public unsafe partial struct ke_extraction_handle
{
    public ke_extraction* @ref;

    [NativeTypeName("void (*)(ke_extraction *)")]
    public delegate* unmanaged[Cdecl]<ke_extraction*, void> destroy;
}
