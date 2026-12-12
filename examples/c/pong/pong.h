#ifndef PONG_PONG_H_
#define PONG_PONG_H_

#include <kernel_engine/audio/node_types.h>
#include <kernel_engine/framework/node_types.h>
#include <kernel_engine/physics/physics_2d.h>
#include <kernel_engine/sdk/field.h>
#include <kernel_engine/sdk/node.h>

#include <stdbool.h>
#include <stdint.h>

/** The event a match raises when a side scores: the score after the goal. */
typedef struct pong_score_changed
{
    int32_t left;
    int32_t right;
} pong_score_changed;
KE_EVENT(pong_score_changed, "pong.score_changed", KE_EVENT_BROADCAST);

/** The fields of a match node: the sound and volume of a goal, the score of each side and whether a serve is awaited. */
#define PONG_MATCH(S, F, FA, P, PA) \
    F(S, ke_name, score_sound) \
    F(S, float, score_volume) \
    F(S, ke_action_ref, launch) \
    P(S, int32_t, left) \
    P(S, int32_t, right) \
    P(S, bool, serving)

KE_STRUCT(pong_match, PONG_MATCH);
KE_FIELD_TABLE(pong_match, PONG_MATCH);
static const pong_match pong_match_initial = { .score_volume = 1.0f, .launch = { .name = "Launch" }, .serving = true };

/** What Pong's node types are given: the node types they register into, the physics their shape sets are made in, and the ids of their events. */
typedef struct pong_game
{
    ke_node_types  *types;
    ke_physics_2d  *physics;
    ke_part_id      node2d;
    ke_part_id      rigidbody2d;
    ke_part_id      kinematic_body2d;
    ke_part_id      label;
    ke_part_id      sound;
    ke_node_type_id sound_type;
    ke_event_id     goal_scored;
    ke_event_id     serve_requested;
    ke_event_id     score_changed;
} pong_game;

/**
 * Registers Pong's events and node types and keeps the events' ids.
 * @param game The engine parts filled in; the ids are written.
 * @return KE_OK, or the code of the registration or lookup that failed.
 */
ke_result pong_register(pong_game *game);

#endif
