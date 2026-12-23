#ifndef KERNEL_ENGINE_RENDER_SKYBOX_RENDER_SKYBOX_PARTS_H_
#define KERNEL_ENGINE_RENDER_SKYBOX_RENDER_SKYBOX_PARTS_H_

#include <kernel_engine/assembly/part.h>
#include <kernel_engine/common/export.h>

#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_RENDER_SKYBOX_API
#  ifdef KE_RENDER_SKYBOX_EXPORT
#    define KE_RENDER_SKYBOX_API KE_EXPORT
#  else
#    define KE_RENDER_SKYBOX_API KE_IMPORT
#  endif
#endif

/**
 * Gives the parts ke_render_skybox contains: `render_skybox`, providing nothing, with the slots `service`,
 * `device`, `frame`, `scene`, `camera` and `render_queue`, `render_queue` the ke_schedule_set its systems join.
 * @param out_count [out] Receives how many parts the returned array holds.
 * @return [borrowed] The parts, valid while the library is loaded.
 */
KE_RENDER_SKYBOX_API const ke_part *ke_render_skybox_parts(size_t *out_count);

#ifdef __cplusplus
}
#endif

#endif
