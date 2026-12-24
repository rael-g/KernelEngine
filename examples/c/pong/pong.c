#include "pong.h"

#include <karnix/audio/node_types.h>
#include <karnix/physics/node_types.h>
#include <karnix/render/ui/component_fields.h>
#include <karnix/sdk/field.h>
#include <karnix/sdk/node.h>
#include <karnix/ecs/component_fields.h>

#include <math.h>
#include <stddef.h>
#include <stdlib.h>

#define PONG_FIELD_HALF_WIDTH 8.0f
#define PONG_FIELD_HALF_HEIGHT 4.5f
#define PONG_WALL_HALF_THICKNESS 0.25f
#define PONG_GOAL_LINE_MARGIN 0.5f
#define PONG_SERVE_SPREAD 0.6f
#define PONG_MENU_SCENE "res://scenes/Menu.scene.toml"
#define PONG_MAIN_SCENE "res://scenes/Main.scene.toml"
#define PONG_LAUNCH_HINT "Press Space to launch"

#define PONG_CONTROLLER(S, F, P) \
    F(S, ke_action_ref, quit)

KE_STRUCT(pong_controller, PONG_CONTROLLER);
KE_FIELD_TABLE(pong_controller, PONG_CONTROLLER);

static const pong_controller pong_controller_initial = { .quit = { .name = "Quit" } };

#define PONG_MENU(S, F, P) \
    F(S, ke_action_ref, launch) \
    F(S, ke_action_ref, quit)

KE_STRUCT(pong_menu, PONG_MENU);
KE_FIELD_TABLE(pong_menu, PONG_MENU);

static const pong_menu pong_menu_initial = { .launch = { .name = "Launch" }, .quit = { .name = "Quit" } };

#define PONG_PADDLE(S, F, P) \
    F(S, ke_action_ref, move_action) \
    F(S, float, speed) \
    F(S, float, half_height)

KE_STRUCT(pong_paddle, PONG_PADDLE);

static const pong_paddle pong_paddle_initial = { .speed = 7.0f, .half_height = 0.9f };

KE_FIELD_TABLE(pong_paddle, PONG_PADDLE);

#define PONG_BALL(S, F, P) \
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
#define PONG_GOAL_SCORED "pong.goal_scored"

#define PONG_SERVE_REQUESTED "pong.serve_requested"

static ke_result play(ke_node_ctx *ctx, const pong_game *game, ke_entity parent, ke_name clip, float volume)
{
    ke_audio_source source = ke_audio_source_node_initial;
    source.clip = clip;
    source.volume = volume;
    source.playing = true;
    source.release = KE_AUDIO_RELEASE_WHEN_DONE;
    const ke_node_part given[] = { { game->audio_source, &source, sizeof source } };
    ke_entity node = KE_ENTITY_INVALID;
    return ctx->spawn(ctx, game->audio_source_type, "Sound", parent, given, KE_COUNT(given), &node);
}

static ke_result show(ke_node_ctx *ctx, const pong_game *game, ke_entity parent, const char *child, const char *text)
{
    return ke_sdk_label_textf(ctx, game->label, ctx->child(ctx, parent, child), "%s", text);
}

static ke_result match_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt;
    ke_node_cursor node;
    const pong_game *game = user_data;
    while (ctx->next(ctx, &node))
    {
        pong_match *match = node.fields;
        if (match->serving && ctx->pressed(ctx, &match->launch))
        {
            match->serving = false;
            KE_TRY(ctx->raise(ctx, game->serve_requested, NULL, 0));
        }
    }
    return KE_OK;
}

static ke_result match_on_goal_scored(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor node;
    const pong_game *game = user_data;
    while (ctx->next(ctx, &node))
    {
        pong_match *match = node.fields;
        const pong_goal_scored *goal = node.event;
        if (goal->left_scored) match->left++;
        else match->right++;
        match->serving = true;
        const pong_score_changed score = { .left = match->left, .right = match->right };
        KE_TRY(ctx->raise(ctx, game->score_changed, &score, sizeof score));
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
        ke_kinematic_body2d *body = ctx->part(ctx, node.self, game->kinematic_body2d, sizeof *body);
        const ke_node2d *pose = ctx->part(ctx, node.self, game->node2d, sizeof *pose);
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
        ke_rigidbody2d *body = ctx->part(ctx, node.self, game->rigidbody2d, sizeof *body);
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
    const pong_game *game = user_data;
    while (ctx->next(ctx, &node))
    {
        pong_ball *ball = node.fields;
        ke_rigidbody2d *body = ctx->part(ctx, node.self, game->rigidbody2d, sizeof *body);
        ke_node2d *pose = ctx->part(ctx, node.self, game->node2d, sizeof *pose);
        bool bounced = ball->last_velocity.x != 0 && (body->linear_velocity.x > 0) != (ball->last_velocity.x > 0);
        ball->last_velocity = body->linear_velocity;
        if (bounced) KE_TRY(play(ctx, game, node.self, ball->hit_sound, ball->hit_volume));

        bool left_scored = pose->position.x > PONG_FIELD_HALF_WIDTH + PONG_GOAL_LINE_MARGIN;
        if (!left_scored && pose->position.x >= -PONG_FIELD_HALF_WIDTH - PONG_GOAL_LINE_MARGIN) continue;
        pose->position = (ke_vec2){ 0.0f, 0.0f };
        body->linear_velocity = (ke_vec2){ 0.0f, 0.0f };
        ball->last_velocity = (ke_vec2){ 0.0f, 0.0f };
        const pong_goal_scored goal = { .left_scored = left_scored };
        KE_TRY(ctx->raise(ctx, game->goal_scored, &goal, sizeof goal));
    }
    return KE_OK;
}

static ke_result scoreboard_on_serve_requested(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor node;
    const pong_game *game = user_data;
    while (ctx->next(ctx, &node)) KE_TRY(show(ctx, game, node.self, "ScoreHint", ""));
    return KE_OK;
}

static ke_result scoreboard_on_score_changed(ke_node_ctx *ctx, void *user_data)
{
    ke_node_cursor node;
    const pong_game *game = user_data;
    while (ctx->next(ctx, &node))
    {
        const pong_score_changed *score = node.event;
        KE_TRY(ke_sdk_label_textf(ctx, game->label, ctx->child(ctx, node.self, "ScoreLeft"), "%d", score->left));
        KE_TRY(ke_sdk_label_textf(ctx, game->label, ctx->child(ctx, node.self, "ScoreRight"), "%d", score->right));
        KE_TRY(show(ctx, game, node.self, "ScoreHint", PONG_LAUNCH_HINT));
    }
    return KE_OK;
}

static ke_result controller_update(ke_node_ctx *ctx, void *user_data, float dt)
{
    (void)dt; (void)user_data;
    ke_node_cursor node;
    while (ctx->next(ctx, &node))
    {
        const pong_controller *controller = node.fields;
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
        const pong_menu *menu = node.fields;
        if (ctx->pressed(ctx, &menu->launch)) return ctx->change_scene(ctx, PONG_MAIN_SCENE);
        if (ctx->pressed(ctx, &menu->quit)) ctx->exit(ctx);
    }
    return KE_OK;
}

static ke_result make_shapes(ke_shape_sets_2d *shape_sets)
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
        ke_result made = shape_sets->create(shape_sets, shapes[i].name, &shape, 1);
        if (made != KE_OK) return made;
    }
    return KE_OK;
}

static const ke_node_handler match_handlers[] = {
    { PONG_GOAL_SCORED, match_on_goal_scored, sizeof(pong_goal_scored) },
    { 0 },
};
static const ke_node_handler ball_handlers[] = {
    { PONG_SERVE_REQUESTED, ball_on_serve_requested, 0 },
    { 0 },
};
static const ke_node_handler scoreboard_handlers[] = {
    { PONG_SCORE_CHANGED, scoreboard_on_score_changed, sizeof(pong_score_changed) },
    { PONG_SERVE_REQUESTED, scoreboard_on_serve_requested, 0 },
    { 0 },
};

static ke_result make_clips(ke_audio_clips *audio_clips)
{
    const struct
    {
        const char *name;
        const char *file;
    } clips[] = {
        { "pong.hit", "assets/sounds/hit.wav" },
        { "pong.score", "assets/sounds/score.wav" },
    };
    for (size_t i = 0; i < KE_COUNT(clips); ++i)
    {
        const ke_audio_clip_desc clip = { .files = &clips[i].file, .file_count = 1, .volume_min = 1.0f, .volume_max = 1.0f, .pitch_min = 1.0f, .pitch_max = 1.0f };
        KE_TRY(audio_clips->create(audio_clips, clips[i].name, &clip));
    }
    return KE_OK;
}

ke_result pong_register(pong_game *game)
{
    KE_TRY(make_shapes(game->shape_sets));
    if (game->audio_clips) KE_TRY(make_clips(game->audio_clips));
    ke_node_types *types = game->types;
    KE_TRY(types->find_part(types, KE_PART_NAME_TRANSFORM2D, &game->node2d));
    KE_TRY(types->find_part(types, KE_PART_NAME_RIGIDBODY2D, &game->rigidbody2d));
    KE_TRY(types->find_part(types, KE_PART_NAME_KINEMATIC_BODY2D, &game->kinematic_body2d));
    KE_TRY(types->find_part(types, KE_PART_NAME_LABEL, &game->label));
    KE_TRY(types->find_part(types, KE_PART_NAME_AUDIO_SOURCE, &game->audio_source));
    KE_TRY(types->find_type(types, KE_PART_NAME_AUDIO_SOURCE, &game->audio_source_type));
    KE_TRY(types->register_event(types, &(const ke_event_desc){ .name = PONG_GOAL_SCORED, KE_EVENT_DATA(pong_goal_scored), .form = KE_EVENT_BROADCAST }, &game->goal_scored));
    KE_TRY(types->register_event(types, &(const ke_event_desc){ .name = PONG_SERVE_REQUESTED, .form = KE_EVENT_BROADCAST }, &game->serve_requested));
    KE_TRY(types->register_event(types, &(const ke_event_desc){ .name = PONG_SCORE_CHANGED, KE_EVENT_DATA(pong_score_changed), .form = KE_EVENT_BROADCAST }, &game->score_changed));

    const ke_node_type_desc descs[] = {
        { .name = "pong.match", KE_NODE_FIELDS(pong_match), .initial = &pong_match_initial, .update = match_update, .handlers = match_handlers, .user_data = game },
        { .name = "pong.paddle", KE_NODE_FIELDS(pong_paddle), .initial = &pong_paddle_initial, .with = ke_kinematic_body2d_node_with, .fixed_update = paddle_fixed_update, .user_data = game },
        { .name = "pong.ball", KE_NODE_FIELDS(pong_ball), .initial = &pong_ball_initial, .with = ke_rigidbody2d_node_with, .fixed_update = ball_fixed_update, .handlers = ball_handlers, .user_data = game },
        { .name = "pong.scoreboard", .handlers = scoreboard_handlers, .user_data = game },
        { .name = "pong.controller", KE_NODE_FIELDS(pong_controller), .initial = &pong_controller_initial, .update = controller_update, .user_data = game },
        { .name = "pong.menu_controller", KE_NODE_FIELDS(pong_menu), .initial = &pong_menu_initial, .update = menu_update, .user_data = game },
    };
    for (uint32_t i = 0; i < KE_COUNT(descs); ++i)
    {
        ke_node_type_id type = KE_COMPONENT_INVALID;
        KE_TRY(types->register_type(types, &descs[i], &type));
    }
    return KE_OK;
}
