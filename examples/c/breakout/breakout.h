#ifndef BREAKOUT_BREAKOUT_H_
#define BREAKOUT_BREAKOUT_H_

#include <kernel_engine/framework/node_types.h>
#include <kernel_engine/physics/physics_2d.h>
#include <kernel_engine/sdk/field.h>
#include <kernel_engine/sdk/node.h>

#include <stdbool.h>
#include <stdint.h>

/** Where the match stands: waiting for a serve, playing, out of lives, or past the last level. */
typedef enum breakout_state
{
    BREAKOUT_STATE_SERVING,
    BREAKOUT_STATE_PLAYING,
    BREAKOUT_STATE_GAME_OVER,
    BREAKOUT_STATE_WON,
} breakout_state;

/** The event a match raises whenever its score, lives, level or state change. */
typedef struct breakout_score_changed
{
    int32_t        score;
    int32_t        lives;
    int32_t        level;
    breakout_state state;
} breakout_score_changed;
KE_EVENT(breakout_score_changed, "breakout.score_changed", KE_EVENT_BROADCAST);

/** The fields of a brick node: the points it is worth and whether it was already broken. */
#define BREAKOUT_BRICK(S, F, FA, P, PA) \
    F(S, int32_t, points) \
    P(S, bool, broken)

KE_STRUCT(breakout_brick, BREAKOUT_BRICK);
KE_FIELD_TABLE(breakout_brick, BREAKOUT_BRICK);
static const breakout_brick breakout_brick_initial = { .points = 10 };

/** What Breakout's node types are given: the node types they register into, the physics their shape sets are made in, and the ids of their events. */
typedef struct breakout_game
{
    ke_node_types  *types;
    ke_physics_2d  *physics;
    ke_part_id      node2d;
    ke_part_id      rigidbody2d;
    ke_part_id      kinematic_body2d;
    ke_part_id      label;
    ke_event_id     brick_spawned;
    ke_event_id     brick_broken;
    ke_event_id     ball_lost;
    ke_event_id     level_started;
    ke_event_id     game_won;
    ke_event_id     serve_requested;
    ke_event_id     score_changed;
} breakout_game;

/**
 * Makes Breakout's shape sets, registers its events and node types and keeps the events' ids.
 * @param game The engine parts filled in; the ids are written.
 * @return KE_OK, or the code of the registration or lookup that failed.
 */
ke_result breakout_register(breakout_game *game);

#endif
