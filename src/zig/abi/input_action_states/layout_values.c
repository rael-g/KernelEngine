#include <stddef.h>
#include <kernel_engine/framework/input_action_states.h>
const unsigned long long layout_values[] = {
    sizeof(ke_input_action_states),
    offsetof(ke_input_action_states, handle),
    offsetof(ke_input_action_states, evaluate),
    offsetof(ke_input_action_states, is_action_down),
    offsetof(ke_input_action_states, was_action_pressed),
    offsetof(ke_input_action_states, was_action_released),
    offsetof(ke_input_action_states, get_axis1d),
    offsetof(ke_input_action_states, get_axis2d),
    offsetof(ke_input_action_states, get_axis3d),
    0,
};
