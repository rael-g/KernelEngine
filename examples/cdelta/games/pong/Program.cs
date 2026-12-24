using CDelta;
using Karnix;
using Karnix.Sdk;
using Std;

internal static unsafe class Program
{
    static Ke.ke_result PongCreate(void* userData, Ke.ke_part_bound* slots, Ke.ke_settings* settings, Ke.ke_owner* output)
    {
        Ke.ke_result made = Pong.Register((Ke.ke_node_types*)slots[0].instances[0], (Ke.ke_shape_sets_2d*)slots[1].instances[0], (Ke.ke_audio_clips*)slots[2].instances[0]);
        if (made == Ke.ke_result.KE_OK) *output = new Ke.ke_owner { @ref = Pong.State(), destroy = &PongRelease };
        return made;
    }

    static void PongRelease(void* instance)
    {
    }

    public static PartSlots3 s_slots;
    public static Ke.ke_part s_part;

    static uint Compose(IAssembly assembly)
    {
        Ke.ke_assembly* raw = AssemblyBridge.RawTable(assembly);
        uint made = (uint)raw->add_template(raw, &Ke.ke_composition_template_desktop_create);
        if (made == 0) made = (uint)raw->add_template(raw, &Ke.ke_composition_template_physics2d_create);
        s_slots[0] = new Ke.ke_part_slot { name = "node_types", contract = "ke_node_types", cardinality = Ke.ke_part_cardinality.KE_PART_CARDINALITY_ONE };
        s_slots[1] = new Ke.ke_part_slot { name = "shape_sets", contract = "ke_shape_sets_2d", cardinality = Ke.ke_part_cardinality.KE_PART_CARDINALITY_ONE };
        s_slots[2] = new Ke.ke_part_slot { name = "audio_clips", contract = "ke_audio_clips", cardinality = Ke.ke_part_cardinality.KE_PART_CARDINALITY_ONE };
        s_part = new Ke.ke_part { name = "pong_nodes", slots = (Ke.ke_part_slot*)Unsafe.AsPointer(ref s_slots), slot_count = 3, create = &PongCreate };
        if (made == 0 && assembly.AddPart(in s_part).TryGet(out _, out ResultError added) is false) made = (uint)added;
        if (made == 0 && assembly.AddInstance("pong_nodes", "pong_nodes", null).TryGet(out _, out ResultError error) is false) made = (uint)error;
        return made;
    }

    static int Main()
    {
        var host = new KarnixHost();
        uint made = host.Open("cdelta_pong_project");
        if (made == 0)
        {
            host.Add(&Compose);
            made = host.Run();
        }
        host.Stop();
        if (made != 0)
        {
            C.fprintf(C.stderr, "pong failed with result code 0x%08x\n", __arglist(made));
            return 1;
        }
        return 0;
    }
}
