#include "pong.h"

#include <kernel_engine/audio/node_types.h>
#include <kernel_engine/physics/node_types.h>
#include <kernel_engine/render/ui/component_fields.h>
#include <kernel_engine/sdk/field.h>
#include <kernel_engine/sdk/node.h>
#include <kernel_engine/ecs/component_fields.h>

#include <math.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>

#define PONG_FIELD_HALF_WIDTH 8.0f
#define PONG_FIELD_HALF_HEIGHT 4.5f
#define PONG_WALL_HALF_THICKNESS 0.25f
#define PONG_GOAL_LINE_MARGIN 0.5f
#define PONG_SERVE_SPREAD 0.6f
#define PONG_MENU_SCENE "res://scenes/Menu.scene.toml"
#define PONG_MAIN_SCENE "res://scenes/Main.scene.toml"
#define PONG_LAUNCH_HINT "Press Space to launch"

static const pong_match pong_match_initial = { .score_volume = 1.0f, .launch = KE_ACTION("Launch"), .serving = true };

KE_FIELD_TABLE(pong_match, PONG_MATCH);

#define PONG_CONTROLLER(S, F, FA, P, PA) \
    F(S, ke_action_ref, quit)

KE_STRUCT(pong_controller, PONG_CONTROLLER);
KE_FIELD_TABLE(pong_controller, PONG_CONTROLLER);

static const pong_controller pong_controller_initial = { .quit = KE_ACTION("Quit") };

#define PONG_MENU(S, F, FA, P, PA) \
    F(S, ke_action_ref, launch) \
    F(S, ke_action_ref, quit)

KE_STRUCT(pong_menu, PONG_MENU);
KE_FIELD_TABLE(pong_menu, PONG_MENU);

static const pong_menu pong_menu_initial = { .launch = KE_ACTION("Launch"), .quit = KE_ACTION("Quit") };

#define PONG_PADDLE(S, F, FA, P, PA) \
    F(S, ke_action_ref, move_action) \
    F(S, float, speed) \
    F(S, float, half_height)

KE_STRUCT(pong_paddle, PONG_PADDLE);

static const pong_paddle pong_paddle_initial = { .speed = 7.0f, .half_height = 0.9f };

KE_FIELD_TABLE(pong_paddle, PONG_PADDLE);

#define PONG_BALL(S, F, FA, P, PA) \
    F(S, ke_name, hit_sound) \
    F(S, float, hit_volume) \
    F(S, float, initial_speed) \
    P(S, ke_vec2, last_velocity) \
    P(S, int32_t, serves)

KE_STRUCT(pong_ball, PONG_BALL);

static const pong_ball pong_ball_initial = { .hit_volume = 1.0f, .initial_speed = 6.0f };

KE_FIELD_TABLE(pong_ball, PONG_BALL);

typedef struct pong_goal_scored
{
    bool left_scored;
} pong_goal_scored;
KE_EVENT_TYPE(pong_goal_scored, "pong.goal_scored", KE_BROADCAST);

KE_SIGNAL(pong_serve_requested, "pong.serve_requested");

static ke_result play(ke_node_ctx *ctx, const pong_game *game, ke_entity parent, const char *path, float volume)
{
    ke_sound_component sound = ke_sound_node_initial;
    snprintf(sound.path, sizeof sound.path, "%s", path);
    sound.volume = volume;
    sound.playing = true;
    sound.release = KE_SOUND_RELEASE_WHEN_DONE;
    const ke_node_component given[] = { { game->parts.sound, &sound, sizeof sound } };
    ke_entity node = KE_ENTITY_INVALID;
    return ctx->spawn(ctx, game->sound_type, "Sound", parent, given, KE_COUNT(given), &node);
}

static void show(ke_node_ctx *ctx, const pong_game *game, ke_entity parent, const char *child, const char *text)
{
    ke_label_component *label = KE_PART(ctx, ctx->child(ctx, parent, child), game->parts.label, ke_label_component);
    if (label) snprintf(label->text, sizeof label->text, "%s", text);
}

static ke_result match_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    pong_game *game = user_data;
    while (ctx->next(ctx, &node))
    {
        pong_match *match = node.fields;
        if (match->serving && ctx->pressed(ctx, &match->launch))
        {
            match->serving = false;
            KE_TRY(pong_serve_requested_raise(ctx, game->serve_requested));
        }
    }
    return KE_OK;
}

static ke_result match_on_goal_scored(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor node;
    pong_game *game = user_data;
    while (ctx->next(ctx, &node))
    {
        pong_match *match = node.fields;
        const pong_goal_scored *goal = pong_goal_scored_of(&node);
        if (goal->left_scored) match->left++;
        else match->right++;
        match->serving = true;
        const pong_score_changed score = { .left = match->left, .right = match->right };
        KE_TRY(pong_score_changed_raise(ctx, game->score_changed, &score));
        KE_TRY(play(ctx, game, node.self, match->score_sound, match->score_volume));
    }
    return KE_OK;
}

static ke_result paddle_fixed_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    const pong_game *game = user_data;
    while (ctx->next(ctx, &node))
    {
        pong_paddle *paddle = node.fields;
        ke_kinematic_body2d_component *body = KE_PART(ctx, node.self, game->parts.kinematic_body2d, ke_kinematic_body2d_component);
        const ke_transform2d_component *pose = KE_PART(ctx, node.self, game->parts.node2d, ke_transform2d_component);
        float vy = ctx->axis(ctx, &paddle->move_action) * paddle->speed;
        float max_y = PONG_FIELD_HALF_HEIGHT - PONG_WALL_HALF_THICKNESS - paddle->half_height;
        if (vy > 0 && pose->position.y >= max_y) vy = 0;
        if (vy < 0 && pose->position.y <= -max_y) vy = 0;
        body->linear_velocity = (ke_vec2){ 0.0f, vy };
    }
    return KE_OK;
}

static ke_result ball_on_serve_requested(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor node;
    const pong_game *game = user_data;
    while (ctx->next(ctx, &node))
    {
        pong_ball *ball = node.fields;
        ke_rigidbody2d_component *body = KE_PART(ctx, node.self, game->parts.rigidbody2d, ke_rigidbody2d_component);
        float dir_x = ball->serves % 2 == 0 ? 1.0f : -1.0f;
        ball->serves++;
        float dir_y = ((float)rand() / (float)RAND_MAX - 0.5f) * PONG_SERVE_SPREAD;
        float length = sqrtf(dir_x * dir_x + dir_y * dir_y);
        body->linear_velocity = (ke_vec2){ dir_x / length * ball->initial_speed, dir_y / length * ball->initial_speed };
        ball->last_velocity = body->linear_velocity;
    }
    return KE_OK;
}

static ke_result ball_fixed_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    pong_game *game = user_data;
    while (ctx->next(ctx, &node))
    {
        pong_ball *ball = node.fields;
        ke_rigidbody2d_component *body = KE_PART(ctx, node.self, game->parts.rigidbody2d, ke_rigidbody2d_component);
        ke_transform2d_component *pose = KE_PART(ctx, node.self, game->parts.node2d, ke_transform2d_component);
        bool bounced = ball->last_velocity.x != 0 && (body->linear_velocity.x > 0) != (ball->last_velocity.x > 0);
        ball->last_velocity = body->linear_velocity;
        if (bounced) KE_TRY(play(ctx, game, node.self, ball->hit_sound, ball->hit_volume));

        bool left_scored = pose->position.x > PONG_FIELD_HALF_WIDTH + PONG_GOAL_LINE_MARGIN;
        if (!left_scored && pose->position.x >= -PONG_FIELD_HALF_WIDTH - PONG_GOAL_LINE_MARGIN) continue;
        pose->position = (ke_vec2){ 0.0f, 0.0f };
        body->linear_velocity = (ke_vec2){ 0.0f, 0.0f };
        ball->last_velocity = (ke_vec2){ 0.0f, 0.0f };
        const pong_goal_scored goal = { .left_scored = left_scored };
        KE_TRY(pong_goal_scored_raise(ctx, game->goal_scored, &goal));
    }
    return KE_OK;
}

static ke_result scoreboard_on_serve_requested(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor node;
    const pong_game *game = user_data;
    while (ctx->next(ctx, &node)) show(ctx, game, node.self, "ScoreHint", "");
    return KE_OK;
}

static ke_result scoreboard_on_score_changed(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor node;
    const pong_game *game = user_data;
    while (ctx->next(ctx, &node))
    {
        const pong_score_changed *score = pong_score_changed_of(&node);
        char digits[16];
        snprintf(digits, sizeof digits, "%d", score->left);
        show(ctx, game, node.self, "ScoreLeft", digits);
        snprintf(digits, sizeof digits, "%d", score->right);
        show(ctx, game, node.self, "ScoreRight", digits);
        show(ctx, game, node.self, "ScoreHint", PONG_LAUNCH_HINT);
    }
    return KE_OK;
}

static ke_result controller_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt; (void)user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        pong_controller *controller = node.fields;
        if (ctx->pressed(ctx, &controller->quit)) return ctx->change_scene(ctx, PONG_MENU_SCENE);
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
        pong_menu *menu = node.fields;
        if (ctx->pressed(ctx, &menu->launch)) return ctx->change_scene(ctx, PONG_MAIN_SCENE);
        if (ctx->pressed(ctx, &menu->quit)) ctx->exit(ctx);
    }
    return KE_OK;
}

static ke_result make_shapes(ke_physics_2d *physics)
{
    const struct
    {
        const char *name;
        ke_vec2 half_extents;
        float friction;
    } shapes[] = {
        { "pong.ball", { 0.18f, 0.18f }, 0.0f },
        { "pong.paddle", { 0.15f, 0.9f }, 0.3f },
        { "pong.wall", { PONG_FIELD_HALF_WIDTH, PONG_WALL_HALF_THICKNESS }, 0.3f },
    };
    for (size_t i = 0; i < sizeof shapes / sizeof shapes[0]; ++i)
    {
        const ke_shape_desc_2d shape = { .kind = KE_SHAPE_KIND_2D_BOX, .half_extents = shapes[i].half_extents, .friction = shapes[i].friction, .bounciness = 1.0f, .density = 1.0f };
        ke_shape_set_2d set;
        ke_result made = physics->create_shape_set(physics, shapes[i].name, &shape, 1, &set);
        if (made != KE_OK) return made;
    }
    return KE_OK;
}

static const ke_node_handler match_handlers[] = {
    KE_HANDLER(pong_goal_scored, match_on_goal_scored),
};
static const ke_node_handler ball_handlers[] = {
    KE_SIGNAL_HANDLER(pong_serve_requested, ball_on_serve_requested),
};
static const ke_node_handler scoreboard_handlers[] = {
    KE_HANDLER(pong_score_changed, scoreboard_on_score_changed),
    KE_SIGNAL_HANDLER(pong_serve_requested, scoreboard_on_serve_requested),
};

ke_result pong_register(pong_game *game)
{
    KE_TRY(make_shapes(game->physics));
    ke_node_types *types = game->types;
    KE_TRY(ke_sdk_find_parts(types, &game->parts));
    KE_TRY(types->find_type(types, KE_COMPONENT_NAME_SOUND, &game->sound_type));
    const struct
    {
        ke_component_desc desc;
        ke_component_id *id;
    } events[] = {
        { KE_EVENT_DESC(pong_goal_scored), &game->goal_scored },
        { KE_SIGNAL_DESC(pong_serve_requested), &game->serve_requested },
        { KE_EVENT_DESC(pong_score_changed), &game->score_changed },
    };
    for (uint32_t i = 0; i < KE_COUNT(events); ++i) KE_TRY(types->register_event(types, &events[i].desc, false, events[i].id));

    const ke_node_type_desc descs[] = {
        { .name = "pong.match", KE_NODE_FIELDS(pong_match, pong_match_fields), KE_NODE_INITIAL(pong_match_initial), .update = match_update, KE_NODE_HANDLERS(match_handlers), .user_data = game },
        { .name = "pong.paddle", KE_NODE_FIELDS(pong_paddle, pong_paddle_fields), KE_NODE_INITIAL(pong_paddle_initial), KE_NODE_WITH(ke_kinematic_body2d_node_with), .fixed_update = paddle_fixed_update, .user_data = game },
        { .name = "pong.ball", KE_NODE_FIELDS(pong_ball, pong_ball_fields), KE_NODE_INITIAL(pong_ball_initial), KE_NODE_WITH(ke_rigidbody2d_node_with), .fixed_update = ball_fixed_update, KE_NODE_HANDLERS(ball_handlers), .user_data = game },
        { .name = "pong.scoreboard", KE_NODE_HANDLERS(scoreboard_handlers), .user_data = game },
        { .name = "pong.controller", KE_NODE_FIELDS(pong_controller, pong_controller_fields), KE_NODE_INITIAL(pong_controller_initial), .update = controller_update, .user_data = game },
        { .name = "pong.menu_controller", KE_NODE_FIELDS(pong_menu, pong_menu_fields), KE_NODE_INITIAL(pong_menu_initial), .update = menu_update, .user_data = game },
    };
    for (uint32_t i = 0; i < KE_COUNT(descs); ++i)
    {
        ke_component_id type = KE_COMPONENT_INVALID;
        KE_TRY(types->register_type(types, &descs[i], &type));
    }
    return KE_OK;
}
