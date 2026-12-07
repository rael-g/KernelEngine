using Std;

internal static unsafe class Program
{
    static Ke.ke_result PongCreate(Ke.ke_part* self, Ke.ke_part_bound* slots, Ke.ke_settings* settings, Ke.ke_owner* output)
    {
        Ke.ke_result made = Pong.Register((Ke.ke_node_types*)slots[0].instances[0]);
        if (made == Ke.ke_result.KE_OK) *output = new Ke.ke_owner { @ref = Pong.State(), destroy = &PongRelease };
        return made;
    }

    static void PongRelease(void* instance)
    {
    }

    public static Ke.ke_part_slot s_slot;
    public static Ke.ke_part s_part;

    static Ke.ke_result AddTemplate(Ke.ke_assembly* a, delegate*<Ke.ke_composition_handle*, Ke.ke_result> create)
    {
        Ke.ke_composition_handle handle = default;
        Ke.ke_result made = create(&handle);
        if (made == Ke.ke_result.KE_OK) made = handle.@ref->compose(handle.@ref, a);
        if (handle.destroy != null) handle.destroy(handle.@ref);
        return made;
    }

    static int Main()
    {
        Ke.ke_sdk_host host = default;
        Ke.ke_result made = Ke.ke_sdk_host_open("cdelta_pong_project", &host);
        Ke.ke_assembly* a = host.assembly.@ref;
        if (made == Ke.ke_result.KE_OK) made = Ke.ke_sdk_default_parts(a);
        if (made == Ke.ke_result.KE_OK) made = AddTemplate(a, &Ke.ke_composition_template_desktop_create);
        if (made == Ke.ke_result.KE_OK) made = AddTemplate(a, &Ke.ke_composition_template_physics2d_create);
        s_slot = new Ke.ke_part_slot { name = "node_types", contract = "ke_node_types", cardinality = Ke.ke_part_cardinality.KE_PART_CARDINALITY_ONE };
        s_part = new Ke.ke_part { name = "pong_nodes", slots = (Ke.ke_part_slot*)Unsafe.AsPointer(ref s_slot), slot_count = 1, create = &PongCreate };
        if (made == Ke.ke_result.KE_OK) made = a->add_part(a, (Ke.ke_part*)Unsafe.AsPointer(ref s_part));
        if (made == Ke.ke_result.KE_OK) made = a->add_instance(a, "pong_nodes", "pong_nodes", null);
        if (made == Ke.ke_result.KE_OK) made = Ke.ke_sdk_project_compose(&host);
        if (made == Ke.ke_result.KE_OK) made = Ke.ke_sdk_host_run(&host);
        Ke.ke_sdk_host_close(&host);
        if (made != Ke.ke_result.KE_OK)
        {
            C.fprintf(C.stderr, "pong failed with result code 0x%08x\n", __arglist((uint)made));
            return 1;
        }
        return 0;
    }
}
