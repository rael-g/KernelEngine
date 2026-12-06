#include "pong.h"

#include <kernel_engine/assembly/default/assembly_default_create.h>
#include <kernel_engine/assembly/templates/composition_template_physics2d_create.h>
#include <kernel_engine/assembly/templates/composition_template_runtime_create.h>
#include <kernel_engine/configuration/configuration_create.h>
#include <kernel_engine/configuration/toml/configuration_toml.h>
#include <kernel_engine/file_system/std/file_system_std_create.h>
#include <kernel_engine/render/cluster/render_cluster_parts.h>
#include <kernel_engine/render/shadow/render_shadow_parts.h>
#include <kernel_engine/render/texture_target/gpu_render_target_texture_parts.h>
#include <kernel_engine/runner/headless/runner_headless_parts.h>
#include <kernel_engine/scheduling/runner.h>
#include <kernel_engine/sdk/defaults.h>
#include <kernel_engine/sdk/node.h>
#include <kernel_engine/sdk/paths.h>

#include <stb_image_write.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef ke_result (*template_fn)(ke_composition_handle *out);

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

static const instance render_instances[] = {
    { "render_world", "ecs_flecs", "ecs", { { 0 } } },
    { "render_begin", "schedule", "schedule", { { "ecs", "render_world" } } },
    { "render_prepare", "schedule", "schedule", { { "ecs", "render_world" } } },
    { "render_queue", "schedule", "schedule", { { "ecs", "render_world" } } },
    { "render_submit", "schedule", "schedule", { { "ecs", "render_world" } } },
    { "extraction", "extraction", NULL, { { "render", "render_world" } } },
    { "extraction_history", "extraction_history", NULL, { { "fixed_pre_update", "fixed_pre_update" } } },
    { "fonts", "font_loader_stb", NULL, { { 0 } } },
    { "device", "gpu_device_webgpu", "device", { { 0 } } },
    { "target", "gpu_render_target_texture", "target", { { 0 } } },
    { "binder", "render_binder_grouped", "binder", { { 0 } } },
    { "service", "render_service", "service", { { 0 } } },
    { "graph", "render_graph_simple", NULL, { { 0 } } },
    { "view_space", "view_space_rh", NULL, { { 0 } } },
    { "camera", "render_camera", NULL, { { 0 } } },
    { "render_assets", "render_assets", NULL, { { 0 } } },
    { "scene", "render_scene_resolve", NULL, { { "render", "render_world" } } },
    { "scene_systems", "render_scene_resolve_systems", NULL, { { "update", "update" }, { "post_update", "post_update" } } },
    { "frame", "render_frame", "frame", { { "ecs", "render_world" } } },
    { "frame_systems", "render_frame_systems", NULL, { { "render_begin", "render_begin" }, { "render_submit", "render_submit" } } },
    { "gbuffer", "render_gbuffer", NULL, { { "render_prepare", "render_prepare" }, { "render_queue", "render_queue" } } },
    { "deferred_lighting", "render_deferred_lighting", "deferred_lighting", { { "render_queue", "render_queue" } } },
    { "forward", "render_forward", "forward", { { "render_queue", "render_queue" } } },
    { "tonemap", "render_tonemap", NULL, { { "render_queue", "render_queue" } } },
    { "ui", "render_ui", NULL, { { "render", "render_world" } } },
    { "ui_systems", "render_ui_systems", NULL, { { "render_prepare", "render_prepare" }, { "render_queue", "render_queue" } } },
    { "labels", "render_label_resolve", "labels", { { "update", "update" } } },
};

static const char *const every_tick[] = { "extraction", "render_begin", "render_prepare", "render_queue", "render_submit" };
static const char *const frame_order[] = { "post_update", "extraction", "render_begin", "render_prepare", "render_queue", "render_submit", "shutdown" };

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

static void print_failure(void *ctx, ke_assembly_failure failure, const char *instance_name, const char *name, const char *detail)
{
    (void)ctx;
    fprintf(stderr, "unresolved (%d): %s %s: %s\n", (int)failure, instance_name ? instance_name : "-", name ? name : "-", detail);
}

static void pong_release(void *ref)
{
    (void)ref;
}

static ke_result pong_create(const ke_part *self, const ke_part_bound *slots, ke_settings *settings, ke_owner *out)
{
    (void)self;
    (void)settings;
    game.types = slots[0].instances[0];
    ke_result made = pong_register(&game);
    if (made == KE_OK) *out = (ke_owner){ .ref = &game, .destroy = pong_release };
    return made;
}

static const ke_part_slot pong_slots[] = { { .name = "node_types", .contract = "ke_node_types", .cardinality = KE_PART_CARDINALITY_ONE } };

static const ke_part pong_part = { .name = "pong_nodes", .slots = pong_slots, .slot_count = 1, .create = pong_create };

static ke_result capture_update(ke_node_ctx *ctx, void *user_data)
{
    (void)user_data;
    while (ctx->next(ctx))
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

static void add_template(ke_assembly *a, template_fn make)
{
    ke_composition_handle handle = { 0 };
    check("template", make(&handle));
    check("compose", handle.ref->compose(handle.ref, a));
    handle.destroy(handle.ref);
}

static void compose(ke_assembly *a, ke_configuration *configuration)
{
    check("default parts", ke_sdk_default_parts(a));
    add_parts(a, ke_gpu_render_target_texture_parts);
    add_parts(a, ke_runner_headless_parts);
    add_parts(a, ke_render_cluster_parts);
    add_parts(a, ke_render_shadow_parts);
    check("add_part", a->add_part(a, &pong_part));

    add_template(a, ke_composition_template_runtime_create);
    add_template(a, ke_composition_template_physics2d_create);

    for (size_t i = 0; i < sizeof render_instances / sizeof render_instances[0]; ++i)
    {
        const instance *in = &render_instances[i];
        check("add_instance", a->add_instance(a, in->name, in->part, in->section));
    }
    for (size_t i = 0; i < sizeof render_instances / sizeof render_instances[0]; ++i)
    {
        const instance *in = &render_instances[i];
        for (size_t b = 0; in->binds[b].slot; ++b) check("bind", a->bind(a, in->name, in->binds[b].slot, in->binds[b].target));
    }
    for (size_t i = 0; i < sizeof optional_passes / sizeof optional_passes[0]; ++i)
    {
        const instance *in = &optional_passes[i];
        if (!configuration->get_bool(configuration, "capture", in->name, false)) continue;
        check("add_instance", a->add_instance(a, in->name, in->part, in->section));
        for (size_t b = 0; in->binds[b].slot; ++b) check("bind", a->bind(a, in->name, in->binds[b].slot, in->binds[b].target));
    }
    for (size_t i = 0; i < sizeof every_tick / sizeof every_tick[0]; ++i) check("bind", a->bind(a, "layout", "every_tick", every_tick[i]));
    for (size_t i = 1; i < sizeof frame_order / sizeof frame_order[0]; ++i) check("order", a->order(a, "layout", NULL, frame_order[i - 1], frame_order[i]));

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
    ke_schedule *pre_update = instance_of(a, "pre_update", "ke_schedule");
    const ke_node_type_desc probe = { .name = "test.capture", .update = capture_update };
    ke_component_id type = KE_COMPONENT_INVALID;
    check("register the probe", types->register_type(types, &probe, &type));
    ke_entity node = KE_ENTITY_INVALID;
    check("spawn the probe", types->spawn(types, pre_update->commands(pre_update), type, "Capture", KE_ENTITY_INVALID, NULL, 0, &node));
}

int main(int argc, char **argv)
{
    if (argc < 3) die("usage: c_golden_capture <scene name> <output.png>");
    char scenes_dir[4096];
    char scene_dir[4096 + 256];
    if (!ke_sdk_beside_executable(scenes_dir, sizeof scenes_dir, "golden_scenes")) die_result("finding the scenes", KE_RESULT_NOT_FOUND);
    snprintf(scene_dir, sizeof scene_dir, "%s/%s", scenes_dir, argv[1]);
    char project_file[4096 + 16];
    snprintf(project_file, sizeof project_file, "%s/Project", scene_dir);

    ke_file_system_handle files;
    check("file system", ke_file_system_std_create(scene_dir, &files));
    ke_configuration_handle configuration;
    check("configuration", ke_configuration_create(&configuration));
    ke_configuration_source_handle source;
    check("configuration source", ke_configuration_toml_create(files.ref, &source));
    check("loading the project", source.ref->load(source.ref, configuration.ref, project_file));
    capture_frame = configuration.ref->get_int(configuration.ref, "capture", "frame", 0);
    char shader_dir[4096];
    char font[4096 + 64];
    if (!ke_sdk_beside_executable(shader_dir, sizeof shader_dir, "shaders")) die_result("finding the shaders", KE_RESULT_NOT_FOUND);
    check("binder settings", configuration.ref->set_string(configuration.ref, "binder", "shader_dir", shader_dir));
    check("service settings", configuration.ref->set_string(configuration.ref, "service", "shader_dir", shader_dir));
    snprintf(font, sizeof font, "%s/assets/fonts/LiberationSans-Regular.ttf", scene_dir);
    check("labels settings", configuration.ref->set_string(configuration.ref, "labels", "default_font", font));

    ke_assembly_handle assembly;
    check("assembly", ke_assembly_default_create(configuration.ref, &assembly));
    ke_assembly *a = assembly.ref;
    check("route_log", a->route_log(a, print_log, NULL));
    check("add_external", a->add_external(a, "file_system", "ke_file_system", files.ref));
    compose(a, configuration.ref);
    check("resolve", a->resolve(a, print_failure, NULL));
    ke_result made = KE_RESULT_PENDING;
    while (made == KE_RESULT_PENDING) made = a->advance(a);
    check("advance", made);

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

    assembly.destroy(assembly.ref);
    source.destroy(source.ref);
    configuration.destroy(configuration.ref);
    files.destroy(files.ref);
    return written ? 0 : 1;
}
