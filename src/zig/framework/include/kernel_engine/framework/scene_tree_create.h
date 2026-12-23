#ifndef KERNEL_ENGINE_FRAMEWORK_SCENE_TREE_CREATE_H_
#define KERNEL_ENGINE_FRAMEWORK_SCENE_TREE_CREATE_H_

#include <kernel_engine/framework/scene_tree.h>
#include <kernel_engine/ecs/ke_ecs.h>
#include <kernel_engine/common/export.h>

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

    /// Creates a scene_tree backed by the supplied ecs. Registers the transform, hierarchy and name
    /// components by name; when a previous scene_tree on the same ecs already registered them, the
    /// existing cids are reused. World transforms are kept current by the scene hierarchy module, or
    /// by the caller through propagate_transforms.
    /// @param out_tree [out] Receives the tree; left zeroed on failure.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p ecs or @p out_tree;
    ///         KE_RESULT_OUT_OF_MEMORY, or the code of the ecs that refused.
    KE_FRAMEWORK_API ke_result ke_scene_tree_create(
        ke_ecs               *ecs,
        ke_scene_tree_handle *out_tree);

#ifdef __cplusplus
}
#endif

#endif
