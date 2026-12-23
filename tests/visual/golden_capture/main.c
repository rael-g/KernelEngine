#include "pong.h"

#include <kernel_engine/assembly/templates/composition_template_physics2d_create.h>
#include <kernel_engine/assembly/templates/composition_template_render_create.h>
#include <kernel_engine/assembly/templates/composition_template_runtime_create.h>
#include <kernel_engine/render/cluster/render_cluster_parts.h>
#include <kernel_engine/render/gpu/gpu_device.h>
#include <kernel_engine/render/gpu/gpu_render_target.h>
#include <kernel_engine/render/shadow/render_shadow_parts.h>
#include <kernel_engine/render/texture_target/gpu_render_target_texture_parts.h>
#include <kernel_engine/runner/headless/runner_headless_parts.h>
#include <kernel_engine/scheduling/runner.h>
#include <kernel_engine/sdk/defaults.h>
#include <kernel_engine/sdk/node.h>
#include <kernel_engine/sdk/host.h>

#include <stb_image_write.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct bind_to
{
    const char *slot;
    const char *target;
} bind_to;

typedef struct instance
{
    const char *name;
    const char *part;
    const char *section;
    bind_to     binds[8];
} instance;

static const instance optional_passes[] = {
    { "cluster", "render_cluster", NULL, { { "render_prepare", "render_prepare" }, { "render_queue", "render_queue" } } },
    { "shadow", "render_shadow", NULL, { { "render_prepare", "render_prepare" }, { "render_queue", "render_queue" } } },
};

static pong_game game;
static ke_gpu_render_target *target;
static int64_t capture_frame;
static int64_t frames_run;

static void die_result(const char *what, ke_result result)
{
    fprintf(stderr, "%s failed with result code 0x%08x\n", what, (unsigned)result);
    exit(1);
}

static void die(const char *what)
{
    fprintf(stderr, "%s\n", what);
    exit(1);
}

static void check(const char *what, ke_result result)
{
    if (result != KE_OK) die_result(what, result);
}

static void print_log(void *ctx, ke_log_level level, const char *scope, const char *message)
{
    (void)ctx;
    fprintf(stderr, "[%s] (%d): %s\n", scope, (int)level, message);
}

static void pong_release(void *ref)
{
    (void)ref;
}

static ke_result pong_create(void *user_data, const ke_part_bound *slots, ke_settings *settings, ke_owner *out)
{
    (void)user_data;
    (void)settings;
    game.types = slots[0].instances[0];
    game.shape_sets = slots[1].instances[0];
    ke_result made = pong_register(&game);
    if (made == KE_OK) *out = (ke_owner){ .ref = &game, .destroy = pong_release };
    return made;
}

static const ke_part_slot pong_slots[] = {
    { .name = "node_types", .contract = "ke_node_types", .cardinality = KE_PART_CARDINALITY_ONE },
    { .name = "shape_sets", .contract = "ke_shape_sets_2d", .cardinality = KE_PART_CARDINALITY_ONE },
};

static const ke_part pong_part = { .name = "pong_nodes", .slots = pong_slots, .slot_count = 2, .create = pong_create };

static ke_result capture_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor cursor;
    (void)user_data;
    while (ctx->next(ctx, &cursor))
    {
        if (frames_run == capture_frame)
        {
            uint8_t asking = 0;
            size_t bytes = 0;
            ke_result asked = target->read(target, &asking, sizeof asking, &bytes);
            if (asked != KE_RESULT_PENDING) die_result("read request", asked);
        }
        ++frames_run;
    }
    return KE_OK;
}

static void add_parts(ke_assembly *assembly, const ke_part *(*parts)(size_t *))
{
    size_t count = 0;
    const ke_part *all = parts(&count);
    for (size_t i = 0; i < count; ++i) check("add_part", assembly->add_part(assembly, &all[i]));
}

static void compose(ke_assembly *a, ke_configuration *configuration)
{
    check("default parts", ke_sdk_default_parts(a));
    add_parts(a, ke_gpu_render_target_texture_parts);
    add_parts(a, ke_runner_headless_parts);
    add_parts(a, ke_render_cluster_parts);
    add_parts(a, ke_render_shadow_parts);
    check("add_part", a->add_part(a, &pong_part));

    check("template", a->add_template(a, ke_composition_template_runtime_create));
    check("template", a->add_template(a, ke_composition_template_physics2d_create));

    check("template", a->add_template(a, ke_composition_template_render_create));
    check("add_instance", a->add_instance(a, "target", "gpu_render_target_texture", "target"));
    for (size_t i = 0; i < sizeof optional_passes / sizeof optional_passes[0]; ++i)
    {
        const instance *in = &optional_passes[i];
        if (!configuration->get_bool(configuration, "capture", in->name, false)) continue;
        check("add_instance", a->add_instance(a, in->name, in->part, in->section));
        for (size_t b = 0; in->binds[b].slot; ++b) check("bind", a->bind(a, in->name, in->binds[b].slot, in->binds[b].target));
    }
    check("add_instance", a->add_instance(a, "pong_nodes", "pong_nodes", NULL));
    check("add_instance", a->add_instance(a, "runner", "runner_headless", "runner"));
}

static void *instance_of(ke_assembly *a, const char *name, const char *contract)
{
    void *found = NULL;
    check(name, a->get(a, name, contract, &found));
    return found;
}

static void spawn_capture_probe(ke_assembly *a)
{
    ke_node_types *types = instance_of(a, "node_types", "ke_node_types");
    const ke_node_type_desc probe = { .name = "test.capture", .update = capture_update };
    ke_node_type_id type = KE_COMPONENT_INVALID;
    check("register the probe", types->register_type(types, &probe, &type));
    check("add the probe", types->add_root(types, type, "Capture", NULL, 0));
}

int main(int argc, char **argv)
{
    if (argc < 3) die("usage: c_golden_capture <scene name> <output.png>");
    char project[256];
    snprintf(project, sizeof project, "golden_scenes/%s", argv[1]);
    ke_sdk_host host;
    check("opening the project", ke_sdk_host_open(project, &host));
    capture_frame = host.configuration->get_int(host.configuration, "capture", "frame", 0);
    ke_assembly *a = host.assembly;
    check("route_log", a->route_log(a, print_log, NULL));
    compose(a, host.configuration);
    check("start", ke_sdk_host_start(&host));

    target = instance_of(a, "target", "ke_gpu_render_target");
    spawn_capture_probe(a);
    ke_runner *runner = instance_of(a, "runner", "ke_runner");
    check("run", runner->run(runner));

    uint32_t width = 0;
    uint32_t height = 0;
    target->size(target, &width, &height);
    size_t capacity = (size_t)width * height * 4;
    uint8_t *pixels = malloc(capacity);
    if (!pixels) die("out of memory");
    ke_gpu_device *device = instance_of(a, "device", "ke_gpu_device");
    ke_gpu_queue queue = device->get_default_queue(device);
    size_t bytes = 0;
    ke_result read;
    while ((read = target->read(target, pixels, capacity, &bytes)) == KE_RESULT_PENDING) device->queue_wait_idle(device, queue);
    check("read", read);
    if (frames_run <= capture_frame) die("the run ended before the capture frame");
    int written = stbi_write_png(argv[2], (int)width, (int)height, 4, pixels, (int)width * 4);
    printf("%s %s\n", written ? "wrote" : "failed to write", argv[2]);
    free(pixels);

    ke_sdk_host_close(&host);
    return written ? 0 : 1;
}
