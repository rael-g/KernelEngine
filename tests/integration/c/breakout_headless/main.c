#include "breakout.h"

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

static breakout_game game;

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

static void breakout_release(void *ref)
{
    (void)ref;
}

static ke_result breakout_create(void *user_data, const ke_part_bound *slots, ke_settings *settings, ke_owner *out)
{
    (void)user_data;
    (void)settings;
    game.types = slots[0].instances[0];
    game.physics = slots[1].instances[0];
    ke_result made = breakout_register(&game);
    if (made == KE_OK) *out = (ke_owner){ .ref = &game, .destroy = breakout_release };
    return made;
}

static const ke_part_slot breakout_slots[] = {
    { .name = "node_types", .contract = "ke_node_types", .cardinality = KE_PART_CARDINALITY_ONE },
    { .name = "physics", .contract = "ke_physics_2d", .cardinality = KE_PART_CARDINALITY_ONE },
};

static const ke_part breakout_part = { .name = "breakout_nodes", .slots = breakout_slots, .slot_count = 2, .create = breakout_create };

enum { FRAME_CAPACITY = 4096 };


typedef struct frame_sample
{
    bool    menu;
    bool    match;
    int32_t bricks;
    int32_t score;
    int32_t lives;
    int32_t level;
    int32_t state;
} frame_sample;

static frame_sample samples[FRAME_CAPACITY];
static uint32_t     frames_seen;
static breakout_score_changed latest;
static int          announcements;
static ke_component_id brick_component;

static ke_entity find_node(ke_node_ctx *ctx, ke_entity parent, const char *name)
{
    ke_entity found = ctx->child(ctx, parent, name);
    for (ke_entity c = ctx->first_child(ctx, parent); found == KE_ENTITY_INVALID && c != KE_ENTITY_INVALID; c = ctx->next_sibling(ctx, c))
        found = find_node(ctx, c, name);
    return found;
}

static int32_t count_nodes(ke_node_ctx *ctx, ke_entity parent, ke_component_id component)
{
    int32_t count = 0;
    for (ke_entity c = ctx->first_child(ctx, parent); c != KE_ENTITY_INVALID; c = ctx->next_sibling(ctx, c))
        count += (ctx->part(ctx, c, component, sizeof(breakout_brick)) != NULL ? 1 : 0) + count_nodes(ctx, c, component);
    return count;
}

static ke_result probe_on(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor cursor;
    (void)user_data;
    while (ctx->next(ctx, &cursor))
    {
        const breakout_score_changed *changed = breakout_score_changed_of(&cursor);
        latest = *changed;
        ++announcements;
    }
    return KE_OK;
}

static ke_result probe_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor cursor;
    (void)user_data;
    ke_component_id brick = KE_COMPONENT_INVALID;
    while (ctx->next(ctx, &cursor))
    {
        if (frames_seen >= FRAME_CAPACITY) return KE_OK;
        frame_sample *sample = &samples[frames_seen++];
        ke_entity root = ctx->parent(ctx, cursor.self);
        sample->menu = find_node(ctx, root, "Controller") != KE_ENTITY_INVALID;
        ke_entity match = find_node(ctx, root, "Match");
        sample->match = match != KE_ENTITY_INVALID;
        brick = brick_component;
        sample->bricks = match != KE_ENTITY_INVALID && brick != KE_COMPONENT_INVALID ? count_nodes(ctx, match, brick) : 0;
        sample->score = latest.score;
        sample->lives = latest.lives;
        sample->level = latest.level;
        sample->state = (int32_t)latest.state;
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
    check("add_part", a->add_part(a, &breakout_part));

    static const template_fn templates[] = { ke_composition_template_runtime_create, ke_composition_template_audio_create, ke_composition_template_physics2d_create };
    for (size_t i = 0; i < sizeof templates / sizeof templates[0]; ++i)
    {
        ke_composition_handle template_handle;
        check("template", templates[i](&template_handle));
        check("compose", template_handle.ref->compose(template_handle.ref, a));
        template_handle.destroy(template_handle.ref);
    }
    check("add_instance", a->add_instance(a, "breakout_nodes", "breakout_nodes", NULL));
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
    static const ke_node_handler handlers[] = { KE_HANDLER(breakout_score_changed, probe_on) };
    const ke_node_type_desc probe = { .name = "test.probe", KE_NODE_HANDLERS(handlers), .update = probe_update };
    check("brick component", types->find_component(types, "breakout.brick", &brick_component));
    ke_component_id type = KE_COMPONENT_INVALID;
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
    START_FIRST = 50,
    SERVE_FRAME = 90,
    BRICK_FIRST = 92,
    BRICK_LAST = 200,
    FIRST_LOSS_FIRST = 100,
    FIRST_LOSS_LAST = 280,
    SECOND_LOSS_FIRST = 300,
    SECOND_LOSS_LAST = 500,
    THIRD_LOSS_FIRST = 520,
    THIRD_LOSS_LAST = 720,
    OVER_FIRST = 740,
    OVER_LAST = 890,
    MENU_RETURN_FIRST = 910,
    MENU_RETURN_LAST = 970,
    EXIT_FIRST = 981,
    EXIT_LAST = 985,
    POINTS_PER_BRICK = 10,
    LIVES_AT_START = 3,
    STATE_SERVING = BREAKOUT_STATE_SERVING,
    STATE_GAME_OVER = BREAKOUT_STATE_GAME_OVER,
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

static int32_t bricks_at_start;

static bool in_menu(const frame_sample *s) { return s->menu && !s->match; }
static bool in_match(const frame_sample *s) { return s->match && !s->menu; }
static bool fresh_match(const frame_sample *s) { return s->score == 0 && s->lives == LIVES_AT_START && s->level == 1 && s->state == STATE_SERVING && s->bricks == bricks_at_start; }
static bool scores_what_it_broke(const frame_sample *s) { return s->score == POINTS_PER_BRICK * (bricks_at_start - s->bricks); }
static bool game_is_over(const frame_sample *s) { return s->lives == 0 && s->state == STATE_GAME_OVER; }

static uint32_t first_frame_where(uint32_t from, bool (*holds)(const frame_sample *))
{
    for (uint32_t f = from; f < frames_seen; ++f)
        if (holds(&samples[f])) return f;
    return frames_seen;
}

static bool broke_a_brick(const frame_sample *s) { return s->bricks < bricks_at_start; }
static bool lost_a_life(const frame_sample *s) { return s->lives == LIVES_AT_START - 1; }
static bool lost_two_lives(const frame_sample *s) { return s->lives == LIVES_AT_START - 2; }
static bool lost_every_life(const frame_sample *s) { return s->lives == 0; }

static int verify(int64_t frame_budget)
{
    bricks_at_start = frames_seen > START_FIRST ? samples[START_FIRST].bricks : 0;
    expect(always(MENU_SHOWN_FIRST, MENU_SHOWN_LAST, in_menu), "the menu is shown before Launch", MENU_SHOWN_FIRST, MENU_SHOWN_LAST);
    expect(always(MATCH_SHOWN_FIRST, MATCH_SHOWN_LAST, in_match), "Launch leaves the menu for the match", MATCH_SHOWN_FIRST, MATCH_SHOWN_LAST);
    expect(bricks_at_start > 0 && always(START_FIRST, SERVE_FRAME - 1, fresh_match), "the match starts on level 1 with every brick, no score and every life", START_FIRST, SERVE_FRAME - 1);

    uint32_t broke = first_frame_where(SERVE_FRAME, broke_a_brick);
    expect(broke >= BRICK_FIRST && broke <= BRICK_LAST, "the ball breaks a brick after the serve", BRICK_FIRST, BRICK_LAST);
    expect(frames_seen > OVER_LAST && samples[OVER_LAST].score >= POINTS_PER_BRICK, "a brick the ball broke scores its points", BRICK_FIRST, OVER_LAST);

    uint32_t first_loss = first_frame_where(SERVE_FRAME, lost_a_life);
    expect(first_loss >= FIRST_LOSS_FIRST && first_loss <= FIRST_LOSS_LAST, "a ball past the paddle costs a life", FIRST_LOSS_FIRST, FIRST_LOSS_LAST);
    uint32_t second_loss = first_frame_where(SERVE_FRAME, lost_two_lives);
    expect(second_loss >= SECOND_LOSS_FIRST && second_loss <= SECOND_LOSS_LAST, "the second serve is lost too", SECOND_LOSS_FIRST, SECOND_LOSS_LAST);
    uint32_t third_loss = first_frame_where(SERVE_FRAME, lost_every_life);
    expect(third_loss >= THIRD_LOSS_FIRST && third_loss <= THIRD_LOSS_LAST, "the third serve is lost, and with it the last life", THIRD_LOSS_FIRST, THIRD_LOSS_LAST);
    expect(always(OVER_FIRST, OVER_LAST, game_is_over), "without a life the game is over and stays over", OVER_FIRST, OVER_LAST);
    expect(frames_seen > OVER_LAST && samples[OVER_LAST].bricks == samples[OVER_FIRST].bricks, "a Launch once the game is over serves nothing", OVER_FIRST, OVER_LAST);
    expect(frames_seen > OVER_LAST && scores_what_it_broke(&samples[OVER_LAST]), "the score is the points of the bricks broken", OVER_FIRST, OVER_LAST);
    expect(frames_seen > OVER_LAST && samples[OVER_LAST].level == 1, "the level stays 1 while level 1 has bricks", OVER_FIRST, OVER_LAST);

    expect(always(MENU_RETURN_FIRST, MENU_RETURN_LAST, in_menu), "Quit returns from the match to the menu", MENU_RETURN_FIRST, MENU_RETURN_LAST);
    expect(frames_seen >= EXIT_FIRST && frames_seen <= EXIT_LAST && (int64_t)frames_seen < frame_budget, "a second Quit exits before the frame budget", EXIT_FIRST, EXIT_LAST);

    if (failures != 0) { fprintf(stderr, "frames seen %u\n", frames_seen); return 1; }
    printf("breakout headless: %u frames of a budget of %lld, score %d, lives %d, level %d\n", frames_seen, (long long)frame_budget, (int)latest.score, (int)latest.lives, (int)latest.level);
    return 0;
}

int main(void)
{
    char project_dir[PATH_CAPACITY];
    char project_file[PATH_CAPACITY + 16];
    if (!ke_sdk_beside_executable(project_dir, sizeof project_dir, "breakout_headless")) die_result("finding the project", KE_RESULT_NOT_FOUND);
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
