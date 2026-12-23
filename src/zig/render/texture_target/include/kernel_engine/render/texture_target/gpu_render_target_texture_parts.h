#ifndef KERNEL_ENGINE_RENDER_TEXTURE_TARGET_GPU_RENDER_TARGET_TEXTURE_PARTS_H_
#define KERNEL_ENGINE_RENDER_TEXTURE_TARGET_GPU_RENDER_TARGET_TEXTURE_PARTS_H_

#include <kernel_engine/assembly/part.h>
#include <kernel_engine/common/export.h>

#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_GPU_RENDER_TARGET_TEXTURE_API
#  ifdef KE_GPU_RENDER_TARGET_TEXTURE_EXPORT
#    define KE_GPU_RENDER_TARGET_TEXTURE_API KE_EXPORT
#  else
#    define KE_GPU_RENDER_TARGET_TEXTURE_API KE_IMPORT
#  endif
#endif

/**
 * Gives the parts ke_gpu_render_target_texture contains, each named after its factory and with its slots named after the
 * factory's parameters: `gpu_render_target_texture` (ke_gpu_render_target; `device`).
 * @param out_count [out] Receives how many parts the returned array holds.
 * @return [borrowed] The parts, valid while the library is loaded.
 */
KE_GPU_RENDER_TARGET_TEXTURE_API const ke_part *ke_gpu_render_target_texture_parts(size_t *out_count);

#ifdef __cplusplus
}
#endif

#endif
