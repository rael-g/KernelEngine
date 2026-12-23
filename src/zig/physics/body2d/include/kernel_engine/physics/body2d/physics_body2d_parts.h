#ifndef KERNEL_ENGINE_PHYSICS_BODY2D_PHYSICS_BODY2D_PARTS_H_
#define KERNEL_ENGINE_PHYSICS_BODY2D_PHYSICS_BODY2D_PARTS_H_

#include <kernel_engine/assembly/part.h>
#include <kernel_engine/common/export.h>

#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_PHYSICS_BODY2D_API
#  ifdef KE_PHYSICS_BODY2D_EXPORT
#    define KE_PHYSICS_BODY2D_API KE_EXPORT
#  else
#    define KE_PHYSICS_BODY2D_API KE_IMPORT
#  endif
#endif

/**
 * Gives the parts ke_physics_body2d contains: `physics_body2d`, providing nothing, with the slots `ecs`, `physics`, `types` and `fixed_post_update`, the ke_schedule_set its system joins.
 * @param out_count [out] Receives how many parts the returned array holds.
 * @return [borrowed] The parts, valid while the library is loaded.
 */
KE_PHYSICS_BODY2D_API const ke_part *ke_physics_body2d_parts(size_t *out_count);

#ifdef __cplusplus
}
#endif

#endif
