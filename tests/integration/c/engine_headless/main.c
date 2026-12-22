#include <kernel_engine/assembly/default/assembly_default_create.h>
#include <kernel_engine/assembly/templates/composition_template_physics2d_create.h>
#include <kernel_engine/assembly/templates/composition_template_runtime_create.h>
#include <kernel_engine/async/enki/async_enki_parts.h>
#include <kernel_engine/audio/module/audio_module_parts.h>
#include <kernel_engine/configuration/configuration_create.h>
#include <kernel_engine/configuration/toml/configuration_toml.h>
#include <kernel_engine/ecs/ecs_flecs_parts.h>
#include <kernel_engine/file_system/std/file_system_std_create.h>
#include <kernel_engine/framework/framework_parts.h>
#include <kernel_engine/framework/nodes.h>
#include <kernel_engine/input/default/input_default_parts.h>
#include <kernel_engine/io/std/io_std_parts.h>
#include <kernel_engine/job/enki/job_system_enki_parts.h>
#include <kernel_engine/physics/body2d/physics_body2d_parts.h>
#include <kernel_engine/physics/box2d/physics_2d_box2d_parts.h>
#include <kernel_engine/physics/node_types.h>
#include <kernel_engine/physics/shape_sets_2d.h>
#include <kernel_engine/render/ui/node_types.h>
#include <kernel_engine/render/scene/render_scene_parts.h>
#include <kernel_engine/render/ui/render_ui_parts.h>
#include <kernel_engine/runner/headless/runner_headless_parts.h>
#include <kernel_engine/scheduler/scheduler_parts.h>
#include <kernel_engine/schedule/schedule_parts.h>
#include <kernel_engine/scheduling/runner.h>
#include <kernel_engine/sdk/field.h>
#include <kernel_engine/sdk/node.h>
#include <kernel_engine/sdk/paths.h>

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { PATH_CAPACITY = 4096, FRAME_CAPACITY = 1024 };

typedef const ke_part *(*parts_fn)(size_t *out_count);
typedef ke_result (*template_fn)(ke_composition_handle *out);

typedef struct frame_sample
{
    float   axis;
    bool    confirm;
    bool    fire;
    bool    ghost;
    int32_t steps;
    float   free_y;
    float   free_vy;
    float   lander_y;
    int32_t root_tag;
    int32_t inner_tag;
    int32_t other_tag;
    bool    inner_under_root;
    bool    short_text_read;
    bool    long_text_read;
} frame_sample;

static frame_sample samples[FRAME_CAPACITY];
static uint32_t     frames_seen;
static int          failures;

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

static void add_parts(ke_assembly *assembly, parts_fn parts)
{
    size_t count = 0;
    const ke_part *all = parts(&count);
    for (size_t i = 0; i < count; ++i) check("add_part", assembly->add_part(assembly, &all[i]));
}

static void compose(ke_assembly *a, bool physics)
{
    static const parts_fn libraries[] = {
        ke_job_system_enki_parts, ke_async_enki_parts, ke_io_std_parts, ke_input_default_parts, ke_ecs_flecs_parts,
        ke_schedule_parts, ke_scheduler_parts, ke_framework_parts, ke_physics_2d_box2d_parts,
        ke_physics_body2d_parts, ke_render_scene_parts, ke_render_ui_parts, ke_audio_module_parts, ke_runner_headless_parts,
    };
    for (size_t i = 0; i < sizeof libraries / sizeof libraries[0]; ++i) add_parts(a, libraries[i]);

    const template_fn templates[] = { ke_composition_template_runtime_create, ke_composition_template_physics2d_create };
    for (size_t i = 0; i < (physics ? 2u : 1u); ++i)
    {
        ke_composition_handle template_handle;
        check("template", templates[i](&template_handle));
        check("compose", template_handle.ref->compose(template_handle.ref, a));
        template_handle.destroy(template_handle.ref);
    }
    check("add_instance", a->add_instance(a, "runner", "runner_headless", "runner"));
}

static void *instance_of(ke_assembly *a, const char *name, const char *contract)
{
    void *instance = NULL;
    check(name, a->get(a, name, contract, &instance));
    return instance;
}

static ke_entity find_node(ke_node_ctx *ctx, ke_entity parent, const char *name)
{
    ke_entity found = ctx->child(ctx, parent, name);
    for (ke_entity c = ctx->first_child(ctx, parent); found == KE_ENTITY_INVALID && c != KE_ENTITY_INVALID; c = ctx->next_sibling(ctx, c))
        found = find_node(ctx, c, name);
    return found;
}

static frame_sample *next_sample(void)
{
    return frames_seen < FRAME_CAPACITY ? &samples[frames_seen++] : NULL;
}

static ke_node_type_id register_node(ke_node_types *types, const ke_node_type_desc *desc)
{
    ke_node_type_id type = KE_COMPONENT_INVALID;
    check(desc->name, types->register_type(types, desc, &type));
    return type;
}

static void spawn_at_startup(ke_assembly *a, ke_node_type_id type, const char *name)
{
    ke_node_types *types = instance_of(a, "node_types", "ke_node_types");
    check(name, types->add_root(types, type, name, NULL, 0));
}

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

static bool pressed_once_within(uint32_t first, uint32_t last, bool (*pressed)(const frame_sample *))
{
    if (last >= frames_seen) return false;
    int count = 0;
    for (uint32_t f = first; f <= last; ++f) count += pressed(&samples[f]) ? 1 : 0;
    return count == 1;
}

static bool never_pressed(bool (*pressed)(const frame_sample *))
{
    for (uint32_t f = 0; f < frames_seen; ++f)
        if (pressed(&samples[f])) return false;
    return true;
}

#define INPUT_PROBE(S, F, P) \
    F(S, ke_action_ref, move) \
    F(S, ke_action_ref, confirm) \
    F(S, ke_action_ref, fire) \
    F(S, ke_action_ref, ghost)

KE_STRUCT(input_probe, INPUT_PROBE);
KE_FIELD_TABLE(input_probe, INPUT_PROBE);

static const input_probe input_probe_initial = { .move = { .name = "Move" }, .confirm = { .name = "Confirm" }, .fire = { .name = "Fire" }, .ghost = { .name = "Ghost" } };

static ke_result input_probe_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor cursor;
    (void)user_data;
    while (ctx->next(ctx, &cursor))
    {
        input_probe *probe = cursor.fields;
        frame_sample *sample = next_sample();
        if (!sample) return KE_OK;
        sample->axis = ctx->axis(ctx, &probe->move);
        sample->confirm = ctx->pressed(ctx, &probe->confirm);
        sample->fire = ctx->pressed(ctx, &probe->fire);
        sample->ghost = ctx->pressed(ctx, &probe->ghost);
    }
    return KE_OK;
}

static bool axis_is(const frame_sample *s, float value) { return fabsf(s->axis - value) < 0.001f; }
static bool axis_zero(const frame_sample *s) { return axis_is(s, 0.0f); }
static bool axis_positive(const frame_sample *s) { return axis_is(s, 1.0f); }
static bool axis_negative(const frame_sample *s) { return axis_is(s, -1.0f); }
static bool confirm_pressed(const frame_sample *s) { return s->confirm; }
static bool fire_pressed(const frame_sample *s) { return s->fire; }
static bool ghost_pressed(const frame_sample *s) { return s->ghost; }

enum
{
    AXIS_IDLE_LAST = 9,
    AXIS_POSITIVE_FIRST = 11,
    AXIS_POSITIVE_LAST = 19,
    AXIS_RELEASED_FIRST = 22,
    AXIS_RELEASED_LAST = 29,
    AXIS_NEGATIVE_FIRST = 31,
    AXIS_NEGATIVE_LAST = 39,
    AXIS_CANCEL_FIRST = 54,
    AXIS_CANCEL_LAST = 59,
    CONFIRM_FIRST = 70,
    CONFIRM_LAST = 72,
};

static int run_input(ke_assembly *a)
{
    ke_node_types *types = instance_of(a, "node_types", "ke_node_types");
    const ke_node_type_desc probe = { .name = "test.input_probe", KE_NODE_FIELDS(input_probe), .initial = &input_probe_initial, .update = input_probe_update };
    spawn_at_startup(a, register_node(types, &probe), "Probe");
    return 0;
}

static int verify_input(void)
{
    expect(always(0, AXIS_IDLE_LAST, axis_zero), "an axis from a key pair rests at zero before a key is held", 0, AXIS_IDLE_LAST);
    expect(always(AXIS_POSITIVE_FIRST, AXIS_POSITIVE_LAST, axis_positive), "the positive key of the pair holds the axis at +1", AXIS_POSITIVE_FIRST, AXIS_POSITIVE_LAST);
    expect(always(AXIS_RELEASED_FIRST, AXIS_RELEASED_LAST, axis_zero), "releasing the key returns the axis to zero", AXIS_RELEASED_FIRST, AXIS_RELEASED_LAST);
    expect(always(AXIS_NEGATIVE_FIRST, AXIS_NEGATIVE_LAST, axis_negative), "the negative key of the pair holds the axis at -1", AXIS_NEGATIVE_FIRST, AXIS_NEGATIVE_LAST);
    expect(always(AXIS_CANCEL_FIRST, AXIS_CANCEL_LAST, axis_zero), "both keys of the pair held cancel out", AXIS_CANCEL_FIRST, AXIS_CANCEL_LAST);
    expect(pressed_once_within(CONFIRM_FIRST, CONFIRM_LAST, confirm_pressed), "the higher priority map sees the key pressed once", CONFIRM_FIRST, CONFIRM_LAST);
    expect(never_pressed(fire_pressed), "the lower priority map never sees a key the higher one binds", 0, frames_seen);
    expect(never_pressed(ghost_pressed), "a disabled map's action is never pressed", 0, frames_seen);
    return failures;
}

typedef struct faller
{
    int32_t steps;
} faller;

static const ke_component_field faller_fields[] = { KE_FIELD(faller, int32_t, steps), { 0 } };

static ke_result faller_fixed_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor cursor;
    (void)user_data;
    while (ctx->next(ctx, &cursor))
    {
        faller *node = cursor.fields;
        node->steps++;
    }
    return KE_OK;
}

static ke_part_id faller_component;
static ke_part_id node2d_part;
static ke_part_id rigidbody2d_part;

static ke_result physics_probe_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor cursor;
    (void)user_data;
    while (ctx->next(ctx, &cursor))
    {
        frame_sample *sample = next_sample();
        if (!sample) return KE_OK;
        ke_entity root = ctx->parent(ctx, cursor.self);
        ke_entity free_body = find_node(ctx, root, "Free");
        ke_entity lander = find_node(ctx, root, "Lander");
        const faller *counted = ctx->part(ctx, free_body, faller_component, sizeof(faller));
        const ke_node2d *free_pose = ctx->part(ctx, free_body, node2d_part, sizeof(ke_node2d));
        const ke_rigidbody2d *free_motion = ctx->part(ctx, free_body, rigidbody2d_part, sizeof(ke_rigidbody2d));
        const ke_node2d *lander_pose = ctx->part(ctx, lander, node2d_part, sizeof(ke_node2d));
        sample->steps = counted ? counted->steps : -1;
        sample->free_y = free_pose ? free_pose->position.y : NAN;
        sample->free_vy = free_motion ? free_motion->linear_velocity.y : NAN;
        sample->lander_y = lander_pose ? lander_pose->position.y : NAN;
    }
    return KE_OK;
}

static void spawn_body(ke_node_types *types, ke_nodes *nodes, ke_ecs_commands *commands, ke_entity stage, ke_node_type_id type, const char *name, ke_vec2 position, const char *body_component, const void *body, size_t body_size)
{
    ke_part_id transform_id = KE_COMPONENT_INVALID;
    ke_part_id body_id = KE_COMPONENT_INVALID;
    check("transform2d", types->find_part(types, KE_PART_NAME_TRANSFORM2D, &transform_id));
    check(body_component, types->find_part(types, body_component, &body_id));

    ke_node2d pose = ke_transform2d_node_initial;
    pose.position = position;
    const ke_node_component components[] = { { transform_id, &pose, sizeof pose }, { body_id, body, body_size } };
    ke_entity node = KE_ENTITY_INVALID;
    check(name, nodes->spawn(nodes, commands, type, name, stage, components, 2, &node));
}

static void make_box(ke_shape_sets_2d *shape_sets, const char *name, ke_vec2 half_extents)
{
    const ke_shape_desc_2d shape = { .kind = KE_SHAPE_KIND_2D_BOX, .half_extents = half_extents, .friction = 0.3f, .density = 1.0f };
    check(name, shape_sets->create(shape_sets, name, &shape, 1));
}

enum
{
    FALL_STEPS_FIRST = 20,
    FALL_STEPS_LAST = 170,
    FALL_CHECK_FRAME = 129,
    LAND_FRAME_FIRST = 100,
    LAND_FRAME_LAST = 170,
};

static const uint32_t ALL_LAYERS = 0xFFFFFFFFu;
static const float GRAVITY = 10.0f;
static const float FIXED_DT = 0.03125f;
static const float FREE_START_Y = 50.0f;
static const float LANDED_Y = 1.0f;
static const float TOLERANCE = 0.05f;

static int run_physics(ke_assembly *a)
{
    ke_node_types *types = instance_of(a, "node_types", "ke_node_types");
    ke_schedule *pre_update = instance_of(a, "pre_update", "ke_schedule");
    ke_ecs_commands *commands = pre_update->commands(pre_update);
    ke_nodes *nodes = instance_of(a, "node_types", "ke_nodes");

    const ke_node_type_desc faller_desc = { .name = "test.faller", KE_NODE_FIELDS(faller), .with = ke_rigidbody2d_node_with, .fixed_update = faller_fixed_update };
    ke_node_type_id faller_type = register_node(types, &faller_desc);
    check("faller component", types->find_part(types, "test.faller", &faller_component));
    check("transform2d part", types->find_part(types, KE_PART_NAME_TRANSFORM2D, &node2d_part));
    check("rigidbody2d part", types->find_part(types, KE_PART_NAME_RIGIDBODY2D, &rigidbody2d_part));
    ke_node_type_id floor_type = KE_COMPONENT_INVALID;
    check("static_body2d type", types->find_type(types, KE_PART_NAME_STATIC_BODY2D, &floor_type));
    ke_shape_sets_2d *shape_sets = instance_of(a, "physics", "ke_shape_sets_2d");
    make_box(shape_sets, "test.box", (ke_vec2){ 0.5f, 0.5f });
    make_box(shape_sets, "test.floor", (ke_vec2){ 10.0f, 0.5f });

    ke_node_type_id stage_type = KE_COMPONENT_INVALID;
    check("node type", types->find_type(types, "node", &stage_type));
    ke_entity stage = KE_ENTITY_INVALID;
    check("stage", nodes->spawn(nodes, commands, stage_type, "Stage", KE_ENTITY_INVALID, NULL, 0, &stage));
    ke_rigidbody2d free_body = ke_rigidbody2d_node_initial;
    free_body.shapes = "test.box";
    free_body.collision_mask = 0;
    spawn_body(types, nodes, commands, stage, faller_type, "Free", (ke_vec2){ 5.0f, FREE_START_Y }, KE_PART_NAME_RIGIDBODY2D, &free_body, sizeof free_body);
    ke_rigidbody2d lander_body = ke_rigidbody2d_node_initial;
    lander_body.shapes = "test.box";
    lander_body.collision_mask = ALL_LAYERS;
    spawn_body(types, nodes, commands, stage, faller_type, "Lander", (ke_vec2){ 0.0f, 5.0f }, KE_PART_NAME_RIGIDBODY2D, &lander_body, sizeof lander_body);
    ke_static_body2d floor_body = ke_static_body2d_node_initial;
    floor_body.shapes = "test.floor";
    floor_body.collision_mask = ALL_LAYERS;
    spawn_body(types, nodes, commands, stage, floor_type, "Floor", (ke_vec2){ 0.0f, 0.0f }, KE_PART_NAME_STATIC_BODY2D, &floor_body, sizeof floor_body);

    const ke_node_type_desc probe = { .name = "test.physics_probe", .update = physics_probe_update };
    spawn_at_startup(a, register_node(types, &probe), "Probe");
    return 0;
}

static int verify_physics(void)
{
    bool stepped = frames_seen > FALL_STEPS_LAST;
    for (uint32_t f = FALL_STEPS_FIRST; stepped && f <= FALL_STEPS_LAST; ++f)
        stepped = samples[f].steps == (int32_t)((f + 1) / 2);
    expect(stepped, "one fixed step runs for every two frames, no more, no fewer", FALL_STEPS_FIRST, FALL_STEPS_LAST);

    bool falls = frames_seen > FALL_CHECK_FRAME;
    if (falls)
    {
        float t = (float)samples[FALL_CHECK_FRAME].steps * FIXED_DT;
        float expected = FREE_START_Y - 0.5f * GRAVITY * t * t;
        falls = fabsf(samples[FALL_CHECK_FRAME].free_y - expected) < 0.5f && fabsf(samples[FALL_CHECK_FRAME].free_vy + GRAVITY * t) < TOLERANCE;
    }
    expect(falls, "a body falls with the world's gravity along the free-fall curve", FALL_CHECK_FRAME, FALL_CHECK_FRAME);

    bool landed = frames_seen > LAND_FRAME_LAST;
    for (uint32_t f = LAND_FRAME_FIRST; landed && f <= LAND_FRAME_LAST; ++f)
        landed = fabsf(samples[f].lander_y - LANDED_Y) < TOLERANCE;
    expect(landed, "a box dropped on a static floor comes to rest on top of it", LAND_FRAME_FIRST, LAND_FRAME_LAST);
    return failures;
}

typedef struct marker
{
    int32_t tag;
} marker;

static const ke_component_field marker_fields[] = { KE_FIELD(marker, int32_t, tag), { 0 } };

#define SWITCHER(S, F, P) \
    F(S, ke_action_ref, change)

KE_STRUCT(switcher, SWITCHER);
KE_FIELD_TABLE(switcher, SWITCHER);

static const switcher switcher_initial = { .change = { .name = "Switch" } };

static ke_part_id marker_component;
static const char     *SECOND_SCENE = "res://scenes/B.scene.toml";

static ke_result switcher_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor cursor;
    (void)user_data;
    while (ctx->next(ctx, &cursor))
    {
        switcher *node = cursor.fields;
        if (ctx->pressed(ctx, &node->change)) return ctx->change_scene(ctx, SECOND_SCENE);
    }
    return KE_OK;
}

static bool has_ancestor_with(ke_node_ctx *ctx, ke_entity node, ke_part_id part, size_t size)
{
    for (ke_entity up = ctx->parent(ctx, node); up != KE_ENTITY_INVALID; up = ctx->parent(ctx, up))
        if (ctx->part(ctx, up, part, size) != NULL) return true;
    return false;
}

static int32_t tag_of(ke_node_ctx *ctx, ke_entity node)
{
    if (node == KE_ENTITY_INVALID) return -1;
    const marker *found = ctx->part(ctx, node, marker_component, sizeof(marker));
    return found ? found->tag : -2;
}

static ke_result scenes_probe_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor cursor;
    (void)user_data;
    while (ctx->next(ctx, &cursor))
    {
        frame_sample *sample = next_sample();
        if (!sample) return KE_OK;
        ke_entity top = ctx->parent(ctx, cursor.self);
        ke_entity root = find_node(ctx, top, "Root");
        ke_entity inner = find_node(ctx, top, "Nested");
        sample->root_tag = tag_of(ctx, root);
        sample->inner_tag = tag_of(ctx, inner);
        sample->other_tag = tag_of(ctx, find_node(ctx, top, "Other"));
        sample->inner_under_root = inner != KE_ENTITY_INVALID && root != KE_ENTITY_INVALID && has_ancestor_with(ctx, inner, marker_component, sizeof(marker));
    }
    return KE_OK;
}

static int run_scenes(ke_assembly *a)
{
    ke_node_types *types = instance_of(a, "node_types", "ke_node_types");
    const ke_node_type_desc marker_desc = { .name = "test.marker", KE_NODE_FIELDS(marker) };
    register_node(types, &marker_desc);
    check("marker component", types->find_part(types, "test.marker", &marker_component));
    const ke_node_type_desc switcher_desc = { .name = "test.switcher", KE_NODE_FIELDS(switcher), .initial = &switcher_initial, .update = switcher_update };
    register_node(types, &switcher_desc);
    const ke_node_type_desc probe = { .name = "test.scenes_probe", .update = scenes_probe_update };
    spawn_at_startup(a, register_node(types, &probe), "Probe");
    return 0;
}

enum
{
    OPENED_FIRST = 8,
    OPENED_LAST = 29,
    SWITCHED_FIRST = 40,
    SWITCHED_LAST = 59,
};

static bool first_scene_shown(const frame_sample *s) { return s->root_tag == 1 && s->inner_tag == 2 && s->inner_under_root && s->other_tag == -1; }
static bool second_scene_shown(const frame_sample *s) { return s->root_tag == -1 && s->inner_tag == -1 && s->other_tag == 9; }

static int verify_scenes(void)
{
    expect(always(OPENED_FIRST, OPENED_LAST, first_scene_shown), "the first scene opens with the scene it instantiates under its node, fields read from the files", OPENED_FIRST, OPENED_LAST);
    expect(always(SWITCHED_FIRST, SWITCHED_LAST, second_scene_shown), "changing the scene replaces the nodes of the first with those of the second", SWITCHED_FIRST, SWITCHED_LAST);
    return failures;
}

enum { LONG_TEXT_LENGTH = 600, SHORT_TEXT_SET = 0, LONG_TEXT_SET = 1, SHORT_TEXT_READ = 1, LONG_TEXT_READ = 2 };

static const int SHORT_TEXT_NUMBER = 7;
static char      long_text[LONG_TEXT_LENGTH + 1];
static ke_part_id label_part;

static ke_result texter_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    (void)user_data;
    ke_node_cursor cursor;
    while (ctx->next(ctx, &cursor))
    {
        const uint32_t frame = frames_seen;
        frame_sample *sample = next_sample();
        if (!sample) return KE_OK;
        ke_label *label = ctx->part(ctx, cursor.self, label_part, sizeof *label);
        if (!label) return KE_RESULT_NOT_FOUND;
        sample->short_text_read = frame == SHORT_TEXT_READ && label->text && strcmp(label->text, "Score 7") == 0;
        sample->long_text_read = frame == LONG_TEXT_READ && label->text && strcmp(label->text, long_text) == 0;
        if (frame == SHORT_TEXT_SET) KE_TRY(ke_sdk_set_textf(ctx, &label->text, "Score %d", SHORT_TEXT_NUMBER));
        if (frame == LONG_TEXT_SET) KE_TRY(ke_sdk_set_textf(ctx, &label->text, "%s", long_text));
    }
    return KE_OK;
}

static int run_text(ke_assembly *a)
{
    ke_node_types *types = instance_of(a, "node_types", "ke_node_types");
    memset(long_text, 'x', LONG_TEXT_LENGTH);
    check("label part", types->find_part(types, KE_PART_NAME_LABEL, &label_part));
    const ke_node_type_desc texter = { .name = "test.texter", .with = ke_label_node_with, .update = texter_update };
    spawn_at_startup(a, register_node(types, &texter), "Texter");
    return 0;
}

static int verify_text(void)
{
    expect(frames_seen > LONG_TEXT_READ && samples[SHORT_TEXT_READ].short_text_read, "a text that fits the stack is formatted into the field", SHORT_TEXT_READ, SHORT_TEXT_READ);
    expect(frames_seen > LONG_TEXT_READ && samples[LONG_TEXT_READ].long_text_read, "a text longer than the stack is formatted into the field whole", LONG_TEXT_READ, LONG_TEXT_READ);
    return failures;
}

typedef struct scenario
{
    const char *name;
    bool        physics;
    int       (*run)(ke_assembly *a);
    int       (*verify)(void);
} scenario;

static const scenario scenarios[] = {
    { "input", false, run_input, verify_input },
    { "physics", true, run_physics, verify_physics },
    { "scenes", false, run_scenes, verify_scenes },
    { "text", false, run_text, verify_text },
};

int main(int argc, char **argv)
{
    const scenario *chosen = NULL;
    for (size_t i = 0; argc > 1 && i < sizeof scenarios / sizeof scenarios[0]; ++i)
        if (strcmp(argv[1], scenarios[i].name) == 0) chosen = &scenarios[i];
    if (!chosen)
    {
        fprintf(stderr, "usage: engine_headless <input|physics|scenes|text>\n");
        return 2;
    }

    char base[PATH_CAPACITY];
    char project_dir[PATH_CAPACITY + 64];
    char project_file[PATH_CAPACITY + 128];
    if (!ke_sdk_beside_executable(base, sizeof base, "engine_headless")) die_result("finding the project", KE_RESULT_NOT_FOUND);
    snprintf(project_dir, sizeof project_dir, "%s/%s", base, chosen->name);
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
    compose(a, chosen->physics);
    check("resolve", a->resolve(a, print_failure, NULL));
    ke_result made = KE_RESULT_PENDING;
    while (made == KE_RESULT_PENDING) made = a->advance(a);
    check("advance", made);

    chosen->run(a);
    ke_runner *runner = instance_of(a, "runner", "ke_runner");
    ke_result ran = runner->run(runner);

    assembly.destroy(assembly.ref);
    source.destroy(source.ref);
    configuration.destroy(configuration.ref);
    files.destroy(files.ref);

    check("run", ran);
    int failed = chosen->verify();
    if (failed != 0) fprintf(stderr, "frames seen %u\n", frames_seen);
    else printf("engine headless %s: %u frames\n", chosen->name, frames_seen);
    return failed != 0 ? 1 : 0;
}
