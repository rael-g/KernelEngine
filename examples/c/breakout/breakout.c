#include "breakout.h"

#include <kernel_engine/physics/node_types.h>
#include <kernel_engine/render/ui/components.h>
#include <kernel_engine/sdk/field.h>
#include <kernel_engine/sdk/node.h>

#include <math.h>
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
#define BREAKOUT_MENU_SCENE "res://scenes/Menu.scene.toml"
#define BREAKOUT_MAIN_SCENE "res://scenes/Main.scene.toml"

#define BREAKOUT_MATCH(S, F, FA, P, PA) \
    F(S, ke_action_ref, launch) \
    F(S, int32_t, lives) \
    P(S, int32_t, score) \
    P(S, int32_t, level) \
    P(S, breakout_state, state)
KE_STRUCT(breakout_match, BREAKOUT_MATCH);
KE_FIELD_TABLE(breakout_match, BREAKOUT_MATCH);
#define BREAKOUT_CONTROLLER(S, F, FA, P, PA) \
    F(S, ke_action_ref, quit)
KE_STRUCT(breakout_controller, BREAKOUT_CONTROLLER);
KE_FIELD_TABLE(breakout_controller, BREAKOUT_CONTROLLER);
static const breakout_controller breakout_controller_initial = { .quit = KE_ACTION("Quit") };
#define BREAKOUT_MENU(S, F, FA, P, PA) \
    F(S, ke_action_ref, launch) \
    F(S, ke_action_ref, quit)
KE_STRUCT(breakout_menu, BREAKOUT_MENU);
KE_FIELD_TABLE(breakout_menu, BREAKOUT_MENU);
static const breakout_menu breakout_menu_initial = { .launch = KE_ACTION("Launch"), .quit = KE_ACTION("Quit") };
static const breakout_match breakout_match_initial = { .launch = KE_ACTION("Launch"), .lives = 3 };

#define BREAKOUT_PADDLE(S, F, FA, P, PA) \
    F(S, ke_action_ref, move_action) \
    F(S, float, speed) \
    F(S, float, half_width)
KE_STRUCT(breakout_paddle, BREAKOUT_PADDLE);
KE_FIELD_TABLE(breakout_paddle, BREAKOUT_PADDLE);
static const breakout_paddle breakout_paddle_initial = { .speed = 10.0f, .half_width = BREAKOUT_PADDLE_HALF_WIDTH };

#define BREAKOUT_BALL(S, F, FA, P, PA) \
    F(S, float, initial_speed) \
    F(S, ke_node_ref, paddle) \
    P(S, bool, waiting) \
    P(S, int32_t, serves)
KE_STRUCT(breakout_ball, BREAKOUT_BALL);
KE_FIELD_TABLE(breakout_ball, BREAKOUT_BALL);
static const breakout_ball breakout_ball_initial = { .initial_speed = 8.0f, .waiting = true };

KE_FIELD_TABLE(breakout_brick, BREAKOUT_BRICK);
static const breakout_brick breakout_brick_initial = { .points = 10 };

#define BREAKOUT_LEVEL(S, F, FA, P, PA) \
    F(S, int32_t, number) \
    F(S, ke_name, next_scene) \
    P(S, int32_t, bricks_left)
KE_STRUCT(breakout_level, BREAKOUT_LEVEL);
KE_FIELD_TABLE(breakout_level, BREAKOUT_LEVEL);
static const breakout_level breakout_level_initial = { .number = 1 };

#define BREAKOUT_HUD(S, F, FA, P, PA) \
    F(S, ke_node_ref, score) \
    F(S, ke_node_ref, lives) \
    F(S, ke_node_ref, level) \
    F(S, ke_node_ref, hint)
KE_STRUCT(breakout_hud, BREAKOUT_HUD);
KE_FIELD_TABLE(breakout_hud, BREAKOUT_HUD);

typedef struct breakout_brick_broken
{
    int32_t points;
} breakout_brick_broken;
KE_EVENT_TYPE(breakout_brick_broken, "breakout.brick_broken", KE_BROADCAST);

typedef struct breakout_level_started
{
    int32_t number;
} breakout_level_started;
KE_EVENT_TYPE(breakout_level_started, "breakout.level_started", KE_BROADCAST);

KE_SIGNAL(breakout_brick_spawned, "breakout.brick_spawned");
KE_SIGNAL(breakout_ball_lost, "breakout.ball_lost");
KE_SIGNAL(breakout_game_won, "breakout.game_won");
KE_SIGNAL(breakout_serve_requested, "breakout.serve_requested");

static ke_result label_text(ke_node_ctx *ctx, const breakout_game *game, ke_entity label, const char *text)
{
    ke_label_component *part = KE_PART(ctx, label, game->parts.label, ke_label_component);
    if (!part) return KE_RESULT_NOT_FOUND;
    snprintf(part->text, sizeof part->text, "%s", text);
    return KE_OK;
}

static ke_result announce(ke_node_ctx *ctx, const breakout_game *game, const breakout_match *match)
{
    const breakout_score_changed changed = { .score = match->score, .lives = match->lives, .level = match->level, .state = match->state };
    return breakout_score_changed_raise(ctx, game->score_changed, &changed);
}

static ke_result match_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    breakout_game *game = user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_match *match = node.fields;
        if (match->state != BREAKOUT_STATE_SERVING || !ctx->pressed(ctx, &match->launch)) continue;
        match->state = BREAKOUT_STATE_PLAYING;
        KE_TRY(breakout_serve_requested_raise(ctx, game->serve_requested));
        KE_TRY(announce(ctx, game, match));
    }
    return KE_OK;
}

static ke_result match_on_brick_broken(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_match *match = node.fields;
        const breakout_brick_broken *broken = breakout_brick_broken_of(&node);
        match->score += broken->points;
        KE_TRY(announce(ctx, user_data, match));
    }
    return KE_OK;
}

static ke_result match_on_ball_lost(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_match *match = node.fields;
        match->lives--;
        match->state = match->lives > 0 ? BREAKOUT_STATE_SERVING : BREAKOUT_STATE_GAME_OVER;
        KE_TRY(announce(ctx, user_data, match));
    }
    return KE_OK;
}

static ke_result match_on_level_started(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_match *match = node.fields;
        const breakout_level_started *started = breakout_level_started_of(&node);
        match->level = started->number;
        match->state = BREAKOUT_STATE_SERVING;
        KE_TRY(announce(ctx, user_data, match));
    }
    return KE_OK;
}

static ke_result match_on_game_won(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_match *match = node.fields;
        match->state = BREAKOUT_STATE_WON;
        KE_TRY(announce(ctx, user_data, match));
    }
    return KE_OK;
}

static ke_result paddle_fixed_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    const breakout_game *game = user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_paddle *paddle = node.fields;
        ke_kinematic_body2d_component *body = KE_PART(ctx, node.self, game->parts.kinematic_body2d, ke_kinematic_body2d_component);
        const ke_transform2d_component *pose = KE_PART(ctx, node.self, game->parts.node2d, ke_transform2d_component);
        float vx = ctx->axis(ctx, &paddle->move_action) * paddle->speed;
        float max_x = BREAKOUT_FIELD_HALF_WIDTH - paddle->half_width;
        if (vx > 0 && pose->position.x >= max_x) vx = 0;
        if (vx < 0 && pose->position.x <= -max_x) vx = 0;
        body->linear_velocity = (ke_vec2){ vx, 0.0f };
    }
    return KE_OK;
}

static ke_result ball_on_serve_requested(ke_node_ctx *ctx, void *user_data)
{
    const breakout_game *game = user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_ball *ball = node.fields;
        ke_rigidbody2d_component *body = KE_PART(ctx, node.self, game->parts.rigidbody2d, ke_rigidbody2d_component);
        float dir_x = (ball->serves % 2 == 0 ? 1.0f : -1.0f) * BREAKOUT_SERVE_SPREAD;
        float length = sqrtf(dir_x * dir_x + 1.0f);
        ball->serves++;
        ball->waiting = false;
        body->linear_velocity = (ke_vec2){ dir_x / length * ball->initial_speed, ball->initial_speed / length };
    }
    return KE_OK;
}

static ke_result ball_on_level_started(ke_node_ctx *ctx, void *user_data)
{
    (void)user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_ball *ball = node.fields;
        ball->waiting = true;
    }
    return KE_OK;
}

static ke_result ball_fixed_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    const breakout_game *game = user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_ball *ball = node.fields;
        ke_rigidbody2d_component *body = KE_PART(ctx, node.self, game->parts.rigidbody2d, ke_rigidbody2d_component);
        ke_transform2d_component *pose = KE_PART(ctx, node.self, game->parts.node2d, ke_transform2d_component);
        if (ball->waiting)
        {
            const ke_transform2d_component *rest = KE_PART(ctx, ball->paddle, game->parts.node2d, ke_transform2d_component);
            if (rest) pose->position = (ke_vec2){ rest->position.x, rest->position.y + BREAKOUT_BALL_REST_HEIGHT + BREAKOUT_BALL_RADIUS };
            body->linear_velocity = (ke_vec2){ 0.0f, 0.0f };
            continue;
        }
        if (pose->position.y >= BREAKOUT_LOST_Y) continue;
        ball->waiting = true;
        KE_TRY(breakout_ball_lost_raise(ctx, game->ball_lost));
    }
    return KE_OK;
}

static ke_result brick_ready(ke_node_ctx *ctx, void *user_data)
{
    const breakout_game *game = user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node)) KE_TRY(breakout_brick_spawned_raise(ctx, game->brick_spawned));
    return KE_OK;
}

static ke_result brick_on_collision_enter(ke_node_ctx *ctx, void *user_data)
{
    const breakout_game *game = user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_brick *brick = node.fields;
        if (brick->broken) continue;
        brick->broken = true;
        const breakout_brick_broken broken = { .points = brick->points };
        KE_TRY(ctx->destroy(ctx, node.self));
        KE_TRY(breakout_brick_broken_raise(ctx, game->brick_broken, &broken));
    }
    return KE_OK;
}

static ke_result level_ready(ke_node_ctx *ctx, void *user_data)
{
    const breakout_game *game = user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_level *level = node.fields;
        const breakout_level_started started = { .number = level->number };
        KE_TRY(breakout_level_started_raise(ctx, game->level_started, &started));
    }
    return KE_OK;
}

static ke_result level_on_brick_spawned(ke_node_ctx *ctx, void *user_data)
{
    (void)user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_level *level = node.fields;
        level->bricks_left++;
    }
    return KE_OK;
}

static ke_result level_on_brick_broken(ke_node_ctx *ctx, void *user_data)
{
    const breakout_game *game = user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_level *level = node.fields;
        if (--level->bricks_left != 0) continue;
        if (level->next_scene) return ctx->change_scene(ctx, level->next_scene);
        KE_TRY(breakout_game_won_raise(ctx, game->game_won));
    }
    return KE_OK;
}

static ke_result hud_on_score_changed(ke_node_ctx *ctx, void *user_data)
{
    static const char *const hints[] = { "Press Space to launch", "", "Game over - Escape to leave", "You win - Escape to leave" };
    const breakout_game *game = user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_hud *hud = node.fields;
        const breakout_score_changed *changed = breakout_score_changed_of(&node);
        char text[KE_LABEL_MAX_TEXT];
        snprintf(text, sizeof text, "Score %d", changed->score);
        KE_TRY(label_text(ctx, game, hud->score, text));
        snprintf(text, sizeof text, "Lives %d", changed->lives);
        KE_TRY(label_text(ctx, game, hud->lives, text));
        snprintf(text, sizeof text, "Level %d", changed->level);
        KE_TRY(label_text(ctx, game, hud->level, text));
        KE_TRY(label_text(ctx, game, hud->hint, hints[changed->state]));
    }
    return KE_OK;
}

static ke_result controller_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt; (void)user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_controller *controller = node.fields;
        if (ctx->pressed(ctx, &controller->quit)) return ctx->change_scene(ctx, BREAKOUT_MENU_SCENE);
    }
    return KE_OK;
}

static ke_result menu_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt; (void)user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        breakout_menu *menu = node.fields;
        if (ctx->pressed(ctx, &menu->launch)) return ctx->change_scene(ctx, BREAKOUT_MAIN_SCENE);
        if (ctx->pressed(ctx, &menu->quit)) ctx->exit(ctx);
    }
    return KE_OK;
}

static ke_result make_shapes(ke_physics_2d *physics)
{
    const struct
    {
        const char *name;
        ke_shape_desc_2d shape;
    } shapes[] = {
        { "breakout.ball", { .kind = KE_SHAPE_KIND_2D_CIRCLE, .radius = BREAKOUT_BALL_RADIUS, .bounciness = 1.0f, .density = 1.0f } },
        { "breakout.paddle", { .kind = KE_SHAPE_KIND_2D_BOX, .half_extents = { BREAKOUT_PADDLE_HALF_WIDTH, BREAKOUT_PADDLE_HALF_HEIGHT }, .bounciness = 1.0f, .density = 1.0f } },
        { "breakout.brick", { .kind = KE_SHAPE_KIND_2D_BOX, .half_extents = { BREAKOUT_BRICK_HALF_WIDTH, BREAKOUT_BRICK_HALF_HEIGHT }, .bounciness = 1.0f, .density = 1.0f } },
        { "breakout.wall_side", { .kind = KE_SHAPE_KIND_2D_BOX, .half_extents = { BREAKOUT_WALL_HALF_THICKNESS, BREAKOUT_WALL_SIDE_HALF_HEIGHT }, .bounciness = 1.0f, .density = 1.0f } },
        { "breakout.wall_top", { .kind = KE_SHAPE_KIND_2D_BOX, .half_extents = { BREAKOUT_WALL_TOP_HALF_WIDTH, BREAKOUT_WALL_HALF_THICKNESS }, .bounciness = 1.0f, .density = 1.0f } },
    };
    for (uint32_t i = 0; i < KE_COUNT(shapes); ++i)
    {
        ke_shape_set_2d set;
        KE_TRY(physics->create_shape_set(physics, shapes[i].name, &shapes[i].shape, 1, &set));
    }
    return KE_OK;
}

static ke_result register_events(ke_node_types *types, breakout_game *game)
{
    const struct
    {
        ke_component_desc desc;
        ke_component_id *id;
    } events[] = {
        { KE_SIGNAL_DESC(breakout_brick_spawned), &game->brick_spawned },
        { KE_EVENT_DESC(breakout_brick_broken), &game->brick_broken },
        { KE_SIGNAL_DESC(breakout_ball_lost), &game->ball_lost },
        { KE_EVENT_DESC(breakout_level_started), &game->level_started },
        { KE_SIGNAL_DESC(breakout_game_won), &game->game_won },
        { KE_SIGNAL_DESC(breakout_serve_requested), &game->serve_requested },
        { KE_EVENT_DESC(breakout_score_changed), &game->score_changed },
    };
    for (uint32_t i = 0; i < KE_COUNT(events); ++i) KE_TRY(types->register_event(types, &events[i].desc, false, events[i].id));
    return KE_OK;
}

static const ke_node_handler match_handlers[] = {
    KE_HANDLER(breakout_brick_broken, match_on_brick_broken),
    KE_SIGNAL_HANDLER(breakout_ball_lost, match_on_ball_lost),
    KE_HANDLER(breakout_level_started, match_on_level_started),
    KE_SIGNAL_HANDLER(breakout_game_won, match_on_game_won),
};
static const ke_node_handler ball_handlers[] = {
    KE_SIGNAL_HANDLER(breakout_serve_requested, ball_on_serve_requested),
    KE_HANDLER(breakout_level_started, ball_on_level_started),
};
static const ke_node_handler brick_handlers[] = {
    { KE_PHYSICS_EVENT_COLLISION_ENTER, brick_on_collision_enter, sizeof(ke_collision2d) },
};
static const ke_node_handler level_handlers[] = {
    KE_SIGNAL_HANDLER(breakout_brick_spawned, level_on_brick_spawned),
    KE_HANDLER(breakout_brick_broken, level_on_brick_broken),
};
static const ke_node_handler hud_handlers[] = {
    KE_HANDLER(breakout_score_changed, hud_on_score_changed),
};

ke_result breakout_register(breakout_game *game)
{
    ke_node_types *types = game->types;
    KE_TRY(make_shapes(game->physics));
    KE_TRY(ke_sdk_find_parts(types, &game->parts));
    KE_TRY(register_events(types, game));

    const ke_node_type_desc descs[] = {
        { .name = "breakout.match", KE_NODE_FIELDS(breakout_match, breakout_match_fields), KE_NODE_INITIAL(breakout_match_initial), .update = match_update, KE_NODE_HANDLERS(match_handlers), .user_data = game },
        { .name = "breakout.paddle", KE_NODE_FIELDS(breakout_paddle, breakout_paddle_fields), KE_NODE_INITIAL(breakout_paddle_initial), KE_NODE_WITH(ke_kinematic_body2d_node_with), .fixed_update = paddle_fixed_update, .user_data = game },
        { .name = "breakout.ball", KE_NODE_FIELDS(breakout_ball, breakout_ball_fields), KE_NODE_INITIAL(breakout_ball_initial), KE_NODE_WITH(ke_rigidbody2d_node_with), .fixed_update = ball_fixed_update, KE_NODE_HANDLERS(ball_handlers), .user_data = game },
        { .name = "breakout.brick", KE_NODE_FIELDS(breakout_brick, breakout_brick_fields), KE_NODE_INITIAL(breakout_brick_initial), KE_NODE_WITH(ke_static_body2d_node_with), .ready = brick_ready, KE_NODE_HANDLERS(brick_handlers), .user_data = game },
        { .name = "breakout.level", KE_NODE_FIELDS(breakout_level, breakout_level_fields), KE_NODE_INITIAL(breakout_level_initial), .ready = level_ready, KE_NODE_HANDLERS(level_handlers), .user_data = game },
        { .name = "breakout.hud", KE_NODE_FIELDS(breakout_hud, breakout_hud_fields), KE_NODE_HANDLERS(hud_handlers), .user_data = game },
        { .name = "breakout.controller", KE_NODE_FIELDS(breakout_controller, breakout_controller_fields), KE_NODE_INITIAL(breakout_controller_initial), .update = controller_update, .user_data = game },
        { .name = "breakout.menu_controller", KE_NODE_FIELDS(breakout_menu, breakout_menu_fields), KE_NODE_INITIAL(breakout_menu_initial), .update = menu_update, .user_data = game },
    };
    for (uint32_t i = 0; i < KE_COUNT(descs); ++i)
    {
        ke_component_id type;
        KE_TRY(types->register_type(types, &descs[i], &type));
    }
    return KE_OK;
}
