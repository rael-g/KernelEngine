#ifndef KERNEL_ENGINE_VIEW_SPACE_VIEW_SPACE_LH_CREATE_H_
#define KERNEL_ENGINE_VIEW_SPACE_VIEW_SPACE_LH_CREATE_H_

#include <kernel_engine/render/view_space.h>
#include <kernel_engine/result/result.h>
#include <kernel_engine/common/export.h>

#ifdef __cplusplus
extern "C"
{
#endif

    #ifndef KE_VIEW_SPACE_API
    #  ifdef KE_VIEW_SPACE_EXPORT
    #    define KE_VIEW_SPACE_API KE_EXPORT
    #  else
    #    define KE_VIEW_SPACE_API KE_IMPORT
    #  endif
    #endif

    /**
     * Left-handed view space: the camera looks down +z. A visible point has
     * positive view-space z, and the farther of two is the larger.
     * @param out_view_space [out] Receives the view space; left zeroed on failure.
     * @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null @p out_view_space, or
     *         KE_RESULT_OUT_OF_MEMORY.
     */
    KE_VIEW_SPACE_API ke_result
    ke_view_space_lh_create(ke_view_space_handle *out_view_space);

#ifdef __cplusplus
}
#endif

#endif
