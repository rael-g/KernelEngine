#include <stddef.h>
#include <kernel_engine/framework/input_actions.h>
const unsigned long long layout_values[] = {
    sizeof(ke_input_actions),
    offsetof(ke_input_actions, handle),
    offsetof(ke_input_actions, add_map),
    offsetof(ke_input_actions, get_map_id),
    offsetof(ke_input_actions, set_map_enabled),
    offsetof(ke_input_actions, is_map_enabled),
    offsetof(ke_input_actions, get_action_id),
    offsetof(ke_input_actions, add_action),
    offsetof(ke_input_actions, bind_key),
    offsetof(ke_input_actions, bind_mouse_button),
    offsetof(ke_input_actions, bind_key_pair),
    offsetof(ke_input_actions, bind_key_quad),
    sizeof(ke_input_actions_handle),
    offsetof(ke_input_actions_handle, ref),
    offsetof(ke_input_actions_handle, destroy),
    0,
};
