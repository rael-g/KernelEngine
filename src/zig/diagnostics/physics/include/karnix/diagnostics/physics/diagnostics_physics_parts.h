#ifndef KARNIX_DIAGNOSTICS_PHYSICS_DIAGNOSTICS_PHYSICS_PARTS_H_
#define KARNIX_DIAGNOSTICS_PHYSICS_DIAGNOSTICS_PHYSICS_PARTS_H_

#include <karnix/assembly/part.h>
#include <karnix/common/export.h>

#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_DIAGNOSTICS_PHYSICS_CREATE_API
#  ifdef KE_DIAGNOSTICS_PHYSICS_CREATE_EXPORT
#    define KE_DIAGNOSTICS_PHYSICS_CREATE_API KE_EXPORT
#  else
#    define KE_DIAGNOSTICS_PHYSICS_CREATE_API KE_IMPORT
#  endif
#endif

/**
 * Gives the parts ke_diagnostics_physics contains: `debug_physics_2d`, providing nothing, with the slots `physics` and `debug_draw` and the hook `render_prepare`.
 * @param out_count [out] Receives how many parts the returned array holds.
 * @return [borrowed] The parts, valid while the library is loaded.
 */
KE_DIAGNOSTICS_PHYSICS_CREATE_API const ke_part *ke_diagnostics_physics_parts(size_t *out_count);

#ifdef __cplusplus
}
#endif

#endif
