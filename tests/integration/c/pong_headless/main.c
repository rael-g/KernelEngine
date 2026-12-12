#include "pong.h"

#include <kernel_engine/assembly/default/assembly_default_create.h>
#include <kernel_engine/assembly/templates/composition_template_audio_create.h>
#include <kernel_engine/assembly/templates/composition_template_physics2d_create.h>
#include <kernel_engine/assembly/templates/composition_template_runtime_create.h>
#include <kernel_engine/async/enki/async_enki_parts.h>
#include <kernel_engine/audio/miniaudio/audio_miniaudio_parts.h>
#include <kernel_engine/audio/module/audio_module_parts.h>
#include <kernel_engine/configuration/configuration_create.h>
#include <kernel_engine/configuration/toml/configuration_toml.h>
#include <kernel_engine/ecs/ecs_flecs_parts.h>
#include <kernel_engine/file_system/std/file_system_std_create.h>
#include <kernel_engine/framework/framework_parts.h>
#include <kernel_engine/input/default/input_default_parts.h>
#include <kernel_engine/io/std/io_std_parts.h>
#include <kernel_engine/job/enki/job_system_enki_parts.h>
#include <kernel_engine/physics/body2d/physics_body2d_parts.h>
#include <kernel_engine/physics/box2d/physics_2d_box2d_parts.h>
#include <kernel_engine/render/scene/render_scene_parts.h>
#include <kernel_engine/render/ui/render_ui_parts.h>
#include <kernel_engine/runner/headless/runner_headless_parts.h>
#include <kernel_engine/scheduler/scheduler_parts.h>
#include <kernel_engine/schedule/schedule_parts.h>
#include <kernel_engine/scheduling/runner.h>
#include <kernel_engine/sdk/node.h>
#include <kernel_engine/sdk/paths.h>

#include <stdio.h>
#include <stdlib.h>

enum { PATH_CAPACITY = 4096 };

typedef const ke_part *(*parts_fn)(size_t *out_count);
typedef ke_result (*template_fn)(ke_composition_handle *out);

static pong_game game;

static void die_result(const char *what, ke_result result)
{
    fprintf(stderr, "%s failed with result code 0x%08x\n", what, (unsigned)result);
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

static void print_failure(void *ctx, ke_assembly_failure failure, const char *instance, const char *name, const char *detail)
{
    (void)ctx;
    fprintf(stderr, "unresolved (%d): %s %s: %s\n", (int)failure, instance ? instance : "-", name ? name : "-", detail);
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
    game.physics = slots[1].instances[0];
    ke_result made = pong_register(&game);
    if (made == KE_OK) *out = (ke_owner){ .ref = &game, .destroy = pong_release };
    return made;
}

static const ke_part_slot pong_slots[] = {
    { .name = "node_types", .contract = "ke_node_types", .cardinality = KE_PART_CARDINALITY_ONE },
    { .name = "physics", .contract = "ke_physics_2d", .cardinality = KE_PART_CARDINALITY_ONE },
};

static const ke_part pong_part = { .name = "pong_nodes", .slots = pong_slots, .slot_count = 2, .create = pong_create };

enum { FRAME_CAPACITY = 4096 };

typedef struct frame_sample
{
    bool    menu;
    bool    match;
    int32_t sounds;
    int32_t left;
    int32_t right;
} frame_sample;

static frame_sample samples[FRAME_CAPACITY];
static uint32_t     frames_seen;
static int32_t      left_now;
static int32_t      right_now;
static int          scores_seen;
static ke_part_id match_component;

static ke_entity find_node(ke_node_ctx *ctx, ke_entity parent, const char *name)
{
    ke_entity found = ctx->child(ctx, parent, name);
    for (ke_entity c = ctx->first_child(ctx, parent); found == KE_ENTITY_INVALID && c != KE_ENTITY_INVALID; c = ctx->next_sibling(ctx, c))
        found = find_node(ctx, c, name);
    return found;
}

static ke_result probe_on(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor cursor;
    (void)user_data;
    while (ctx->next(ctx, &cursor))
    {
        ++scores_seen;
    }
    return KE_OK;
}

static ke_result probe_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor cursor;
    (void)user_data;
    while (ctx->next(ctx, &cursor))
    {
        if (frames_seen >= FRAME_CAPACITY) return KE_OK;
        frame_sample *sample = &samples[frames_seen++];
        ke_entity root = ctx->parent(ctx, cursor.self);
        sample->menu = find_node(ctx, root, "Controller") != KE_ENTITY_INVALID;
        ke_entity match = find_node(ctx, root, "Match");
        sample->match = match != KE_ENTITY_INVALID;
        sample->sounds = match != KE_ENTITY_INVALID && ctx->child(ctx, match, "Sound") != KE_ENTITY_INVALID ? 1 : 0;
        const pong_match *scored = match != KE_ENTITY_INVALID ? ctx->part(ctx, match, match_component, sizeof(pong_match)) : NULL;
        if (scored)
        {
            left_now = scored->left;
            right_now = scored->right;
        }
        sample->left = left_now;
        sample->right = right_now;
    }
    return KE_OK;
}

static void add_parts(ke_assembly *assembly, parts_fn parts)
{
    size_t count = 0;
    const ke_part *all = parts(&count);
    for (size_t i = 0; i < count; ++i) check("add_part", assembly->add_part(assembly, &all[i]));
}

static void compose(ke_assembly *a)
{
    static const parts_fn libraries[] = {
        ke_job_system_enki_parts, ke_async_enki_parts, ke_io_std_parts, ke_input_default_parts, ke_ecs_flecs_parts,
        ke_schedule_parts, ke_scheduler_parts, ke_framework_parts, ke_physics_2d_box2d_parts,
        ke_physics_body2d_parts, ke_render_scene_parts, ke_render_ui_parts, ke_audio_module_parts, ke_audio_miniaudio_parts, ke_runner_headless_parts,
    };
    for (size_t i = 0; i < sizeof libraries / sizeof libraries[0]; ++i) add_parts(a, libraries[i]);
    check("add_part", a->add_part(a, &pong_part));

    static const template_fn templates[] = { ke_composition_template_runtime_create, ke_composition_template_audio_create, ke_composition_template_physics2d_create };
    for (size_t i = 0; i < sizeof templates / sizeof templates[0]; ++i)
    {
        ke_composition_handle template_handle;
        check("template", templates[i](&template_handle));
        check("compose", template_handle.ref->compose(template_handle.ref, a));
        template_handle.destroy(template_handle.ref);
    }
    check("add_instance", a->add_instance(a, "pong_nodes", "pong_nodes", NULL));
    check("add_instance", a->add_instance(a, "runner", "runner_headless", "runner"));
}

static void *instance_of(ke_assembly *a, const char *name, const char *contract)
{
    void *instance = NULL;
    check(name, a->get(a, name, contract, &instance));
    return instance;
}

static void spawn_probe(ke_assembly *a)
{
    ke_node_types *types = instance_of(a, "node_types", "ke_node_types");
    ke_schedule *pre_update = instance_of(a, "pre_update", "ke_schedule");
    static const ke_node_handler handlers[] = { { PONG_SCORE_CHANGED, probe_on, sizeof(pong_score_changed) }, { 0 } };
    const ke_node_type_desc probe = { .name = "test.probe", .handlers = handlers, .update = probe_update };
    check("match component", types->find_part(types, "pong.match", &match_component));
    ke_node_type_id type = KE_COMPONENT_INVALID;
    check("register the probe", types->register_type(types, &probe, &type));
    ke_entity node = KE_ENTITY_INVALID;
    check("spawn the probe", types->spawn(types, pre_update->commands(pre_update), type, "Probe", KE_ENTITY_INVALID, NULL, 0, &node));
}

enum
{
    MENU_SHOWN_FIRST = 25,
    MENU_SHOWN_LAST = 29,
    MATCH_SHOWN_FIRST = 40,
    MATCH_SHOWN_LAST = 60,
    SERVE_FRAME = 90,
    GOAL_FIRST = 92,
    GOAL_LAST = 250,
    SOUND_SPAWN_SLACK = 3,
    SOUND_GONE_FIRST = 12,
    SOUND_GONE_LAST = 30,
    MENU_RETURN_FIRST = 265,
    MENU_RETURN_LAST = 280,
    EXIT_FIRST = 341,
    EXIT_LAST = 345,
};

static int failures;

static void expect(bool ok, const char *what, uint32_t first, uint32_t last)
{
    if (ok) return;
    fprintf(stderr, "FAILED: %s (expected within frames %u..%u)\n", what, first, last);
    ++failures;
}

static bool always(uint32_t first, uint32_t last, bool (*holds)(const frame_sample *))
{
    if (last >= frames_seen) return false;
    for (uint32_t f = first; f <= last; ++f)
        if (!holds(&samples[f])) return false;
    return true;
}

static bool in_menu(const frame_sample *s) { return s->menu && !s->match; }
static bool in_match(const frame_sample *s) { return s->match && !s->menu; }
static bool unscored(const frame_sample *s) { return s->left == 0 && s->right == 0; }

static uint32_t first_frame_scored(void)
{
    for (uint32_t f = SERVE_FRAME; f < frames_seen; ++f)
        if (samples[f].left + samples[f].right > 0) return f;
    return frames_seen;
}

static int verify(int64_t frame_budget)
{
    expect(always(MENU_SHOWN_FIRST, MENU_SHOWN_LAST, in_menu), "the menu is shown before Launch", MENU_SHOWN_FIRST, MENU_SHOWN_LAST);
    expect(always(MATCH_SHOWN_FIRST, MATCH_SHOWN_LAST, in_match), "Launch leaves the menu for the match", MATCH_SHOWN_FIRST, MATCH_SHOWN_LAST);
    expect(always(MATCH_SHOWN_FIRST, SERVE_FRAME - 1, unscored), "the match starts at 0-0", MATCH_SHOWN_FIRST, SERVE_FRAME - 1);

    uint32_t goal = first_frame_scored();
    expect(goal >= GOAL_FIRST && goal <= GOAL_LAST, "a goal changes the score after the serve", GOAL_FIRST, GOAL_LAST);
    bool sound = false;
    for (uint32_t f = goal; f < frames_seen && f <= goal + SOUND_SPAWN_SLACK; ++f) sound = sound || samples[f].sounds > 0;
    expect(sound, "the goal's sound node spawns", goal, goal + SOUND_SPAWN_SLACK);
    bool gone = goal + SOUND_GONE_LAST < frames_seen;
    for (uint32_t f = goal + SOUND_GONE_FIRST; gone && f <= goal + SOUND_GONE_LAST; ++f) gone = samples[f].sounds == 0;
    expect(gone, "the goal's sound node is gone once its sound ends", goal + SOUND_GONE_FIRST, goal + SOUND_GONE_LAST);
    expect(scores_seen == 1 && left_now + right_now == 1, "exactly one goal is scored before Quit", GOAL_FIRST, MENU_RETURN_FIRST);

    expect(always(MENU_RETURN_FIRST, MENU_RETURN_LAST, in_menu), "Quit returns from the match to the menu", MENU_RETURN_FIRST, MENU_RETURN_LAST);
    expect(frames_seen >= EXIT_FIRST && frames_seen <= EXIT_LAST && (int64_t)frames_seen < frame_budget, "a second Quit exits before the frame budget", EXIT_FIRST, EXIT_LAST);

    if (failures != 0) { fprintf(stderr, "frames seen %u\n", frames_seen); return 1; }
    printf("pong headless: %u frames of a budget of %lld, score %d-%d\n", frames_seen, (long long)frame_budget, (int)left_now, (int)right_now);
    return 0;
}

int main(void)
{
    char project_dir[PATH_CAPACITY];
    char project_file[PATH_CAPACITY + 16];
    if (!ke_sdk_beside_executable(project_dir, sizeof project_dir, "pong_headless")) die_result("finding the project", KE_RESULT_NOT_FOUND);
    snprintf(project_file, sizeof project_file, "%s/Project", project_dir);

    ke_file_system_handle files;
    check("file system", ke_file_system_std_create(project_dir, &files));
    ke_configuration_handle configuration;
    check("configuration", ke_configuration_create(&configuration));
    ke_configuration_source_handle source;
    check("configuration source", ke_configuration_toml_create(files.ref, &source));
    check("loading the project", source.ref->load(source.ref, configuration.ref, project_file));

    ke_assembly_handle assembly;
    check("assembly", ke_assembly_default_create(configuration.ref, &assembly));
    ke_assembly *a = assembly.ref;
    check("route_log", a->route_log(a, print_log, NULL));
    check("add_external", a->add_external(a, "file_system", "ke_file_system", files.ref));
    compose(a);
    check("resolve", a->resolve(a, print_failure, NULL));
    ke_result made = KE_RESULT_PENDING;
    while (made == KE_RESULT_PENDING) made = a->advance(a);
    check("advance", made);

    spawn_probe(a);
    int64_t frame_budget = configuration.ref->get_int(configuration.ref, "runner", "frames", 0);
    ke_runner *runner = instance_of(a, "runner", "ke_runner");
    ke_result ran = runner->run(runner);

    assembly.destroy(assembly.ref);
    source.destroy(source.ref);
    configuration.destroy(configuration.ref);
    files.destroy(files.ref);

    check("run", ran);
    return verify(frame_budget);
}
