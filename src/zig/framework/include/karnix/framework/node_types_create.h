#ifndef KARNIX_FRAMEWORK_NODE_TYPES_CREATE_H_
#define KARNIX_FRAMEWORK_NODE_TYPES_CREATE_H_

#include <karnix/ecs/ke_ecs.h>
#include <karnix/framework/input_action_states.h>
#include <karnix/framework/input_actions.h>
#include <karnix/framework/node_types.h>
#include <karnix/framework/scene_tree.h>
#include <karnix/scheduling/scheduler.h>
#include <karnix/tasks/job_system.h>
#include <karnix/common/export.h>

#ifdef __cplusplus
extern "C"
{
#endif

    #ifndef KE_FRAMEWORK_API
    #  ifdef KE_FRAMEWORK_EXPORT
    #    define KE_FRAMEWORK_API KE_EXPORT
    #  else
    #    define KE_FRAMEWORK_API KE_IMPORT
    #  endif
    #endif

    /// Creates the node types of `ecs`, whose nodes live in `scene_tree` and whose axis and pressed
    /// find an action in `input_actions` and read it in `input_action_states`. Their systems run once the node types systems module is created; a
    /// node's exit request goes to `scheduler`, which runs each schedule a hook of that module names
    /// as an executable whose user is the schedule. A `parallel_for` runs on `job_system`. Every argument given but
    /// `out_types` must outlive the node types.
    /// @param input_actions [borrowed,optional] Without it, axis answers 0 and pressed false.
    /// @param input_action_states [borrowed,optional] The states of @p input_actions; without it, axis
    ///        answers 0 and pressed false.
    /// @param out_types [out] Receives the node types; left zeroed on failure.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p scheduler, @p ecs, @p scene_tree,
    ///         @p job_system or @p out_types; KE_RESULT_OUT_OF_MEMORY, or the code of the ecs that refused.
    KE_FRAMEWORK_API ke_result ke_node_types_create(
        ke_scheduler               *scheduler,
        ke_ecs                     *ecs,
        ke_scene_tree              *scene_tree,
        ke_job_system              *job_system,
        ke_input_actions           *input_actions,
        ke_input_action_states     *input_action_states,
        ke_node_types_handle       *out_types);

#ifdef __cplusplus
}
#endif

#endif
