#include "breakout.h"

#include <kernel_engine/physics/node_types.h>
#include <kernel_engine/render/ui/component_fields.h>
#include <kernel_engine/sdk/field.h>
#include <kernel_engine/sdk/node.h>
#include <kernel_engine/ecs/component_fields.h>

#include <math.h>
#include <stddef.h>
#include <stdio.h>

#define BREAKOUT_FIELD_HALF_WIDTH 7.5f
#define BREAKOUT_WALL_HALF_THICKNESS 0.25f
#define BREAKOUT_WALL_SIDE_HALF_HEIGHT 5.25f
#define BREAKOUT_WALL_TOP_HALF_WIDTH 8.0f
#define BREAKOUT_BALL_RADIUS 0.15f
#define BREAKOUT_PADDLE_HALF_WIDTH 1.0f
#define BREAKOUT_PADDLE_HALF_HEIGHT 0.15f
#define BREAKOUT_BRICK_HALF_WIDTH 0.9f
#define BREAKOUT_BRICK_HALF_HEIGHT 0.2f
#define BREAKOUT_BALL_REST_HEIGHT 0.3f
#define BREAKOUT_LOST_Y -5.3f
#define BREAKOUT_SERVE_SPREAD 0.3f
#define BREAKOUT_PATH_MAX 128
#define BREAKOUT_LABEL_MAX 32
#define BREAKOUT_MENU_SCENE "res://scenes/Menu.scene.toml"
#define BREAKOUT_MAIN_SCENE "res://scenes/Main.scene.toml"

#define BREAKOUT_MATCH(S, F, FA, P, PA) \
    F(S, int32_t, lives) \
    P(S, int32_t, score) \
    P(S, int32_t, level) \
    P(S, breakout_state, state)

KE_STRUCT(breakout_match, BREAKOUT_MATCH);

static const breakout_match breakout_match_initial = { .lives = 3 };

KE_FIELD_TABLE(breakout_match, BREAKOUT_MATCH);

#define BREAKOUT_PADDLE(S, F, FA, P, PA) \
    F(S, ke_action_ref, move_action) \
    F(S, float, speed) \
    F(S, float, half_width)

KE_STRUCT(breakout_paddle, BREAKOUT_PADDLE);

static const breakout_paddle breakout_paddle_initial = { .speed = 10.0f, .half_width = BREAKOUT_PADDLE_HALF_WIDTH };

KE_FIELD_TABLE(breakout_paddle, BREAKOUT_PADDLE);

#define BREAKOUT_BALL(S, F, FA, P, PA) \
    F(S, float, initial_speed) \
    P(S, bool, waiting) \
    P(S, int32_t, serves)

KE_STRUCT(breakout_ball, BREAKOUT_BALL);

static const breakout_ball breakout_ball_initial = { .initial_speed = 8.0f, .waiting = true };

KE_FIELD_TABLE(breakout_ball, BREAKOUT_BALL);

#define BREAKOUT_BRICK(S, F, FA, P, PA) \
    F(S, int32_t, points) \
    P(S, bool, hit) \
    P(S, bool, broken)

KE_STRUCT(breakout_brick, BREAKOUT_BRICK);

static const breakout_brick breakout_brick_initial = { .points = 10 };

KE_FIELD_TABLE(breakout_brick, BREAKOUT_BRICK);

#define BREAKOUT_LEVEL(S, F, FA, P, PA) \
    F(S, int32_t, number) \
    FA(S, char, next_scene, BREAKOUT_PATH_MAX) \
    P(S, int32_t, bricks_left)

KE_STRUCT(breakout_level, BREAKOUT_LEVEL);

static const breakout_level breakout_level_initial = { .number = 1 };

KE_FIELD_TABLE(breakout_level, BREAKOUT_LEVEL);

typedef struct breakout_brick_spawned
{
    bool spawned;
} breakout_brick_spawned;

typedef struct breakout_brick_broken
{
    int32_t points;
} breakout_brick_broken;

typedef struct breakout_ball_lost
{
    bool lost;
} breakout_ball_lost;

typedef struct breakout_level_started
{
    int32_t number;
} breakout_level_started;

typedef struct breakout_game_won
{
    bool won;
} breakout_game_won;

typedef struct breakout_serve_requested
{
    bool requested;
} breakout_serve_requested;

static const ke_component_desc breakout_brick_spawned_params = KE_COMPONENT_UNTABLED(breakout_brick_spawned, "breakout.brick_spawned");
static const ke_component_desc breakout_brick_broken_params = KE_COMPONENT_UNTABLED(breakout_brick_broken, "breakout.brick_broken");
static const ke_component_desc breakout_ball_lost_params = KE_COMPONENT_UNTABLED(breakout_ball_lost, "breakout.ball_lost");
static const ke_component_desc breakout_level_started_params = KE_COMPONENT_UNTABLED(breakout_level_started, "breakout.level_started");
static const ke_component_desc breakout_game_won_params = KE_COMPONENT_UNTABLED(breakout_game_won, "breakout.game_won");
static const ke_component_desc breakout_serve_requested_params = KE_COMPONENT_UNTABLED(breakout_serve_requested, "breakout.serve_requested");
static const ke_component_desc breakout_score_changed_params = KE_COMPONENT_UNTABLED(breakout_score_changed, "breakout.score_changed");

static ke_entity find_node(ke_node_ctx *ctx, ke_entity parent, const char *name)
{
    ke_entity found = ctx->child(ctx, parent, name);
    for (ke_entity c = ctx->first_child(ctx, parent); found == KE_ENTITY_INVALID && c != KE_ENTITY_INVALID; c = ctx->next_sibling(ctx, c))
        found = find_node(ctx, c, name);
    return found;
}

static ke_entity root_of(ke_node_ctx *ctx, ke_entity node)
{
    for (ke_entity up = ctx->parent(ctx, node); up != KE_ENTITY_INVALID; up = ctx->parent(ctx, node)) node = up;
    return node;
}

static void show(ke_node_ctx *ctx, ke_entity parent, const char *child, const char *text)
{
    ke_label_component *label = ke_sdk_get(ctx, ctx->child(ctx, parent, child), KE_COMPONENT_NAME_LABEL);
    if (label) snprintf(label->text, sizeof label->text, "%s", text);
}

static ke_result announce(ke_node_ctx *ctx, const breakout_game *game, const breakout_match *match)
{
    const breakout_score_changed changed = { .score = match->score, .lives = match->lives, .level = match->level, .state = match->state };
    return ctx->raise(ctx, game->score_changed, &changed, sizeof changed);
}

static ke_result match_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    breakout_game *game = user_data;
    KE_FOR_EACH_NODE(ctx, node, breakout_match, match)
    {
        if (ctx->pressed_named(ctx, "Quit")) return ctx->change_scene(ctx, BREAKOUT_MENU_SCENE);
        if (match->state == BREAKOUT_STATE_SERVING && ctx->pressed_named(ctx, "Launch"))
        {
            match->state = BREAKOUT_STATE_PLAYING;
            const breakout_serve_requested serve = { .requested = true };
            ke_result raised = ctx->raise(ctx, game->serve_requested, &serve, sizeof serve);
            if (raised == KE_OK) raised = announce(ctx, game, match);
            if (raised != KE_OK) return raised;
        }
    }
    return KE_OK;
}

static ke_result match_on(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    breakout_game *game = user_data;
    KE_FOR_EACH_NODE(ctx, node, breakout_match, match)
    {
        if (node.event_type == game->brick_broken)
        {
            const breakout_brick_broken *broken = node.event;
            match->score += broken->points;
        }
        else if (node.event_type == game->ball_lost)
        {
            match->lives--;
            match->state = match->lives > 0 ? BREAKOUT_STATE_SERVING : BREAKOUT_STATE_GAME_OVER;
        }
        else if (node.event_type == game->level_started)
        {
            const breakout_level_started *started = node.event;
            match->level = started->number;
            match->state = BREAKOUT_STATE_SERVING;
        }
        else if (node.event_type == game->game_won)
        {
            match->state = BREAKOUT_STATE_WON;
        }
        ke_result raised = announce(ctx, game, match);
        if (raised != KE_OK) return raised;
    }
    return KE_OK;
}

static ke_result paddle_fixed_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    (void)user_data;
    KE_FOR_EACH_NODE(ctx, node, breakout_paddle, paddle)
    {
        ke_kinematic_body2d_component *body = ke_sdk_get(ctx, node.self, KE_COMPONENT_NAME_KINEMATIC_BODY2D);
        const ke_transform2d_component *pose = ke_sdk_get(ctx, node.self, KE_COMPONENT_NAME_TRANSFORM2D);
        float vx = ctx->axis(ctx, &paddle->move_action) * paddle->speed;
        float max_x = BREAKOUT_FIELD_HALF_WIDTH - paddle->half_width;
        if (vx > 0 && pose->position.x >= max_x) vx = 0;
        if (vx < 0 && pose->position.x <= -max_x) vx = 0;
        body->linear_velocity = (ke_vec2){ vx, 0.0f };
    }
    return KE_OK;
}

static ke_result ball_on(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    breakout_game *game = user_data;
    KE_FOR_EACH_NODE(ctx, node, breakout_ball, ball)
    {
        if (node.event_type == game->level_started)
        {
            ball->waiting = true;
            continue;
        }
        ke_rigidbody2d_component *body = ke_sdk_get(ctx, node.self, KE_COMPONENT_NAME_RIGIDBODY2D);
        float dir_x = (ball->serves % 2 == 0 ? 1.0f : -1.0f) * BREAKOUT_SERVE_SPREAD;
        float length = sqrtf(dir_x * dir_x + 1.0f);
        ball->serves++;
        ball->waiting = false;
        body->linear_velocity = (ke_vec2){ dir_x / length * ball->initial_speed, ball->initial_speed / length };
    }
    return KE_OK;
}

static ke_result ball_fixed_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    breakout_game *game = user_data;
    KE_FOR_EACH_NODE(ctx, node, breakout_ball, ball)
    {
        ke_rigidbody2d_component *body = ke_sdk_get(ctx, node.self, KE_COMPONENT_NAME_RIGIDBODY2D);
        ke_transform2d_component *pose = ke_sdk_get(ctx, node.self, KE_COMPONENT_NAME_TRANSFORM2D);
        if (ball->waiting)
        {
            ke_entity paddle = find_node(ctx, root_of(ctx, node.self), "Paddle");
            const ke_transform2d_component *rest = ke_sdk_get(ctx, paddle, KE_COMPONENT_NAME_TRANSFORM2D);
            if (rest) pose->position = (ke_vec2){ rest->position.x, rest->position.y + BREAKOUT_BALL_REST_HEIGHT + BREAKOUT_BALL_RADIUS };
            body->linear_velocity = (ke_vec2){ 0.0f, 0.0f };
            continue;
        }
        if (pose->position.y >= BREAKOUT_LOST_Y) continue;
        ball->waiting = true;
        const breakout_ball_lost lost = { .lost = true };
        ke_result raised = ctx->raise(ctx, game->ball_lost, &lost, sizeof lost);
        if (raised != KE_OK) return raised;
    }
    return KE_OK;
}

static ke_result brick_ready(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    breakout_game *game = user_data;
    KE_FOR_EACH_NODE(ctx, node, breakout_brick, brick)
    {
        (void)brick;
        const breakout_brick_spawned spawned = { .spawned = true };
        ke_result raised = ctx->raise(ctx, game->brick_spawned, &spawned, sizeof spawned);
        if (raised != KE_OK) return raised;
    }
    return KE_OK;
}

static ke_result brick_on(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    (void)user_data;
    ke_node_cursor node;
    KE_FOR_EACH_NODE(ctx, node, breakout_brick, brick) brick->hit = true;
    return KE_OK;
}

static ke_result brick_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    breakout_game *game = user_data;
    KE_FOR_EACH_NODE(ctx, node, breakout_brick, brick)
    {
        if (!brick->hit || brick->broken) continue;
        brick->broken = true;
        const breakout_brick_broken broken = { .points = brick->points };
        ke_result raised = ctx->destroy(ctx, node.self);
        if (raised == KE_OK) raised = ctx->raise(ctx, game->brick_broken, &broken, sizeof broken);
        if (raised != KE_OK) return raised;
    }
    return KE_OK;
}

static ke_result level_ready(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    breakout_game *game = user_data;
    KE_FOR_EACH_NODE(ctx, node, breakout_level, level)
    {
        const breakout_level_started started = { .number = level->number };
        ke_result raised = ctx->raise(ctx, game->level_started, &started, sizeof started);
        if (raised != KE_OK) return raised;
    }
    return KE_OK;
}

static ke_result level_on(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    breakout_game *game = user_data;
    KE_FOR_EACH_NODE(ctx, node, breakout_level, level)
    {
        if (node.event_type == game->brick_spawned)
        {
            level->bricks_left++;
            continue;
        }
        if (--level->bricks_left != 0) continue;
        if (level->next_scene[0] != '\0') return ctx->change_scene(ctx, level->next_scene);
        const breakout_game_won won = { .won = true };
        ke_result raised = ctx->raise(ctx, game->game_won, &won, sizeof won);
        if (raised != KE_OK) return raised;
    }
    return KE_OK;
}

static ke_result hud_on(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    (void)user_data;
    while (ctx->next(ctx, &node))
    {
        const breakout_score_changed *changed = node.event;
        char text[BREAKOUT_LABEL_MAX];
        snprintf(text, sizeof text, "Score %d", changed->score);
        show(ctx, node.self, "Score", text);
        snprintf(text, sizeof text, "Lives %d", changed->lives);
        show(ctx, node.self, "Lives", text);
        snprintf(text, sizeof text, "Level %d", changed->level);
        show(ctx, node.self, "Level", text);
        static const char *const hints[] = { "Press Space to launch", "", "Game over - Escape to leave", "You win - Escape to leave" };
        show(ctx, node.self, "Hint", hints[changed->state]);
    }
    return KE_OK;
}

static ke_result menu_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    (void)user_data;
    while (ctx->next(ctx, &node))
    {
        if (ctx->pressed_named(ctx, "Launch")) return ctx->change_scene(ctx, BREAKOUT_MAIN_SCENE);
        if (ctx->pressed_named(ctx, "Quit")) ctx->exit(ctx);
    }
    return KE_OK;
}

static ke_result make_shapes(ke_physics_2d *physics)
{
    const struct
    {
        const char *name;
        ke_shape_kind_2d kind;
        ke_vec2 half_extents;
        float radius;
    } shapes[] = {
        { "breakout.ball", KE_SHAPE_KIND_2D_CIRCLE, { 0.0f, 0.0f }, BREAKOUT_BALL_RADIUS },
        { "breakout.paddle", KE_SHAPE_KIND_2D_BOX, { BREAKOUT_PADDLE_HALF_WIDTH, BREAKOUT_PADDLE_HALF_HEIGHT }, 0.0f },
        { "breakout.brick", KE_SHAPE_KIND_2D_BOX, { BREAKOUT_BRICK_HALF_WIDTH, BREAKOUT_BRICK_HALF_HEIGHT }, 0.0f },
        { "breakout.wall_side", KE_SHAPE_KIND_2D_BOX, { BREAKOUT_WALL_HALF_THICKNESS, BREAKOUT_WALL_SIDE_HALF_HEIGHT }, 0.0f },
        { "breakout.wall_top", KE_SHAPE_KIND_2D_BOX, { BREAKOUT_WALL_TOP_HALF_WIDTH, BREAKOUT_WALL_HALF_THICKNESS }, 0.0f },
    };
    for (size_t i = 0; i < sizeof shapes / sizeof shapes[0]; ++i)
    {
        const ke_shape_desc_2d shape = { .kind = shapes[i].kind, .half_extents = shapes[i].half_extents, .radius = shapes[i].radius, .friction = 0.0f, .bounciness = 1.0f, .density = 1.0f };
        ke_shape_set_2d set;
        ke_result made = physics->create_shape_set(physics, shapes[i].name, &shape, 1, &set);
        if (made != KE_OK) return made;
    }
    return KE_OK;
}

ke_result breakout_register(breakout_game *game)
{
    ke_result shaped = make_shapes(game->physics);
    if (shaped != KE_OK) return shaped;
    ke_node_types *types = game->types;
    ke_result made = types->find_component(types, KE_PHYSICS_EVENT_COLLISION_ENTER, &game->collision_enter);
    if (made == KE_OK) made = types->register_event(types, &breakout_brick_spawned_params, &game->brick_spawned);
    if (made == KE_OK) made = types->register_event(types, &breakout_brick_broken_params, &game->brick_broken);
    if (made == KE_OK) made = types->register_event(types, &breakout_ball_lost_params, &game->ball_lost);
    if (made == KE_OK) made = types->register_event(types, &breakout_level_started_params, &game->level_started);
    if (made == KE_OK) made = types->register_event(types, &breakout_game_won_params, &game->game_won);
    if (made == KE_OK) made = types->register_event(types, &breakout_serve_requested_params, &game->serve_requested);
    if (made == KE_OK) made = types->register_event(types, &breakout_score_changed_params, &game->score_changed);
    if (made != KE_OK) return made;

    const ke_component_id match_events[] = { game->brick_broken, game->ball_lost, game->level_started, game->game_won };
    const ke_component_id ball_events[] = { game->serve_requested, game->level_started };
    const ke_component_id brick_events[] = { game->collision_enter };
    const ke_component_id level_events[] = { game->brick_spawned, game->brick_broken };
    const ke_component_id hud_events[] = { game->score_changed };
    const ke_node_type_desc descs[] = {
        { .name = "breakout.match", KE_NODE_FIELDS(breakout_match, breakout_match_fields), .initial = &breakout_match_initial, .initial_size = sizeof breakout_match_initial, .update = match_update, KE_NODE_EVENTS(match_events), .on = match_on, .user_data = game },
        { .name = "breakout.paddle", KE_NODE_FIELDS(breakout_paddle, breakout_paddle_fields), .initial = &breakout_paddle_initial, .initial_size = sizeof breakout_paddle_initial, KE_NODE_WITH(ke_kinematic_body2d_node_with), .fixed_update = paddle_fixed_update, .user_data = game },
        { .name = "breakout.ball", KE_NODE_FIELDS(breakout_ball, breakout_ball_fields), .initial = &breakout_ball_initial, .initial_size = sizeof breakout_ball_initial, KE_NODE_WITH(ke_rigidbody2d_node_with), .fixed_update = ball_fixed_update, KE_NODE_EVENTS(ball_events), .on = ball_on, .user_data = game },
        { .name = "breakout.brick", KE_NODE_FIELDS(breakout_brick, breakout_brick_fields), .initial = &breakout_brick_initial, .initial_size = sizeof breakout_brick_initial, KE_NODE_WITH(ke_static_body2d_node_with), .ready = brick_ready, .update = brick_update, KE_NODE_EVENTS(brick_events), .on = brick_on, .user_data = game },
        { .name = "breakout.level", KE_NODE_FIELDS(breakout_level, breakout_level_fields), .initial = &breakout_level_initial, .initial_size = sizeof breakout_level_initial, .ready = level_ready, KE_NODE_EVENTS(level_events), .on = level_on, .user_data = game },
        { .name = "breakout.hud", KE_NODE_EVENTS(hud_events), .on = hud_on, .user_data = game },
        { .name = "breakout.menu_controller", .update = menu_update, .user_data = game },
    };
    for (size_t i = 0; i < sizeof descs / sizeof descs[0]; ++i)
    {
        ke_component_id type = KE_COMPONENT_INVALID;
        ke_result registered = types->register_type(types, &descs[i], &type);
        if (registered != KE_OK) return registered;
    }
    return KE_OK;
}
