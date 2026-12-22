#include "breakout.h"

#include <kernel_engine/assembly/templates/composition_template_desktop_create.h>
#include <kernel_engine/assembly/templates/composition_template_physics2d_create.h>
#include <kernel_engine/assembly/templates/composition_template_runtime_create.h>
#include <kernel_engine/sdk/defaults.h>

#include <stdio.h>

static breakout_game game;

static void breakout_release(void *ref)
{
    (void)ref;
}

static ke_result breakout_create(void *user_data, const ke_part_bound *slots, ke_settings *settings, ke_owner *out)
{
    (void)user_data;
    (void)settings;
    game.types = slots[0].instances[0];
    game.shape_sets = slots[1].instances[0];
    ke_result made = breakout_register(&game);
    if (made == KE_OK) *out = (ke_owner){ .ref = &game, .destroy = breakout_release };
    return made;
}

static const ke_part_slot breakout_slots[] = {
    { .name = "node_types", .contract = "ke_node_types", .cardinality = KE_PART_CARDINALITY_ONE },
    { .name = "shape_sets", .contract = "ke_shape_sets_2d", .cardinality = KE_PART_CARDINALITY_ONE },
};

static const ke_part breakout_part = { .name = "breakout_nodes", .slots = breakout_slots, .slot_count = 2, .create = breakout_create };

typedef ke_result (*template_fn)(ke_composition_handle *out);

static ke_result add_templates(ke_assembly *a)
{
    static const template_fn templates[] = {
        ke_composition_template_desktop_create, ke_composition_template_physics2d_create,
    };
    ke_result made = KE_OK;
    for (size_t i = 0; made == KE_OK && i < sizeof templates / sizeof templates[0]; ++i)
    {
        ke_composition_handle template_handle = { 0 };
        made = templates[i](&template_handle);
        if (made == KE_OK) made = template_handle.ref->compose(template_handle.ref, a);
        if (template_handle.destroy) template_handle.destroy(template_handle.ref);
    }
    return made;
}

int main(void)
{
    ke_sdk_host host;
    ke_result made = ke_sdk_host_open("breakout", &host);
    ke_assembly *a = host.assembly.ref;
    if (made == KE_OK) made = ke_sdk_default_parts(a);
    if (made == KE_OK) made = add_templates(a);
    if (made == KE_OK) made = a->add_part(a, &breakout_part);
    if (made == KE_OK) made = a->add_instance(a, "breakout_nodes", "breakout_nodes", NULL);
    if (made == KE_OK) made = ke_sdk_project_compose(&host);
    if (made == KE_OK) made = ke_sdk_host_run(&host);
    ke_sdk_host_close(&host);
    if (made != KE_OK)
    {
        fprintf(stderr, "breakout failed with result code 0x%08x\n", (unsigned)made);
        return 1;
    }
    return 0;
}
