using CDelta;
using KernelEngine;
using KernelEngine.Sdk;
using Std;

internal static unsafe class Program
{
    static Ke.ke_result BreakoutCreate(void* userData, Ke.ke_part_bound* slots, Ke.ke_settings* settings, Ke.ke_owner* output)
    {
        Ke.ke_result made = Breakout.Register(NodeTypesBridge.FromRaw(slots[0].instances[0]), ShapeSets2dBridge.FromRaw(slots[1].instances[0]));
        if (made == Ke.ke_result.KE_OK) *output = new Ke.ke_owner { @ref = Breakout.State(), destroy = &BreakoutRelease };
        return made;
    }

    static void BreakoutRelease(void* instance)
    {
    }

    public static PartSlots2 s_slots;
    public static Ke.ke_part s_part;

    static uint AddTemplate(IAssembly assembly, Result<Ke.ke_composition_handle, ResultError> created)
    {
        if (created.TryGet(out Ke.ke_composition_handle handle, out ResultError failure) is false) return (uint)failure;
        Result<Void, ResultError> composed = handle.Ref().Compose(assembly);
        handle.Dispose();
        return composed.TryGet(out _, out ResultError error) ? 0 : (uint)error;
    }

    static uint Compose(IAssembly assembly)
    {
        uint made = AddTemplate(assembly, KernelEngine.Api.CompositionTemplateDesktopCreate());
        if (made == 0) made = AddTemplate(assembly, KernelEngine.Api.CompositionTemplatePhysics2dCreate());
        s_slots[0] = new Ke.ke_part_slot { name = "node_types", contract = "ke_node_types", cardinality = Ke.ke_part_cardinality.KE_PART_CARDINALITY_ONE };
        s_slots[1] = new Ke.ke_part_slot { name = "shape_sets", contract = "ke_shape_sets_2d", cardinality = Ke.ke_part_cardinality.KE_PART_CARDINALITY_ONE };
        s_part = new Ke.ke_part { name = "breakout_nodes", slots = (Ke.ke_part_slot*)Unsafe.AsPointer(ref s_slots), slot_count = 2, create = &BreakoutCreate };
        if (made == 0 && assembly.AddPart(in s_part).TryGet(out _, out ResultError added) is false) made = (uint)added;
        if (made == 0 && assembly.AddInstance("breakout_nodes", "breakout_nodes", null).TryGet(out _, out ResultError error) is false) made = (uint)error;
        return made;
    }

    static int Main()
    {
        var host = new KernelEngineHost();
        uint made = host.Open("cdelta_breakout_project");
        if (made == 0)
        {
            host.Add(&Compose);
            made = host.Run();
        }
        host.Stop();
        if (made != 0)
        {
            C.fprintf(C.stderr, "breakout failed with result code 0x%08x\n", __arglist(made));
            return 1;
        }
        return 0;
    }
}
