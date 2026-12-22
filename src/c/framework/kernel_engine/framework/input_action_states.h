#ifndef KERNEL_ENGINE_FRAMEWORK_INPUT_ACTION_STATES_H_
#define KERNEL_ENGINE_FRAMEWORK_INPUT_ACTION_STATES_H_

#include <kernel_engine/input/snapshot.h>
#include <kernel_engine/result/result.h>
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /** What the actions of a `ke_input_actions` read as, evaluated once per frame against an input
     * snapshot and polled by the id the actions gave. The provider of `ke_input_actions` provides it
     * over the same maps. */
    typedef struct ke_input_action_states
    {
        void *handle;

        /** Runs one frame of evaluation against @p snapshot, making each action's held state,
         * edges and axes current.
         * @return KE_OK, or KE_RESULT_INVALID_ARGUMENT for a null @p snapshot, which changes
         *         nothing. */
        ke_result (*evaluate)(struct ke_input_action_states *self, const ke_input_snapshot *snapshot);

        /** Whether the action is active as of the last evaluation; false for an id no action has. */
        bool (*is_action_down)(struct ke_input_action_states *self, int32_t action_id);
        /** Whether the last evaluation made the action active; false for an id no action has. */
        bool (*was_action_pressed)(struct ke_input_action_states *self, int32_t action_id);
        /** Whether the last evaluation made the action inactive; false for an id no action has. */
        bool (*was_action_released)(struct ke_input_action_states *self, int32_t action_id);
        /** The value of a one-axis action; 0 for an id no action has. */
        float (*get_axis1d)(struct ke_input_action_states *self, int32_t action_id);
        /** @param out_x [out] @param out_y [out] */
        void  (*get_axis2d)(struct ke_input_action_states *self, int32_t action_id,
                             float *out_x, float *out_y);
        /** @param out_x [out] @param out_y [out] @param out_z [out] */
        void  (*get_axis3d)(struct ke_input_action_states *self, int32_t action_id,
                             float *out_x, float *out_y, float *out_z);
    } ke_input_action_states;

#ifdef __cplusplus
}
#endif

#endif
