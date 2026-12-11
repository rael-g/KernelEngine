#ifndef BREAKOUT_BREAKOUT_H_
#define BREAKOUT_BREAKOUT_H_

#include <kernel_engine/framework/node_types.h>
#include <kernel_engine/physics/physics_2d.h>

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

/** What Breakout's node types are given: the node types they register into, the physics their shape sets are made in, and the ids of their events. */
typedef struct breakout_game
{
    ke_node_types  *types;
    ke_physics_2d  *physics;
    ke_component_id collision_enter;
    ke_component_id brick_spawned;
    ke_component_id brick_broken;
    ke_component_id ball_lost;
    ke_component_id level_started;
    ke_component_id game_won;
    ke_component_id serve_requested;
    ke_component_id score_changed;
} breakout_game;

/**
 * Makes Breakout's shape sets, registers its events and node types and keeps the events' ids.
 * @param game The engine parts filled in; the ids are written.
 * @return KE_OK, or the code of the registration or lookup that failed.
 */
ke_result breakout_register(breakout_game *game);

#endif
