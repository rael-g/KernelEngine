#ifndef KARNIX_RENDER_DEBUG_DRAW_RENDER_DEBUG_DRAW_PARTS_H_
#define KARNIX_RENDER_DEBUG_DRAW_RENDER_DEBUG_DRAW_PARTS_H_

#include <karnix/assembly/part.h>
#include <karnix/common/export.h>

#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_RENDER_DEBUG_DRAW_API
#  ifdef KE_RENDER_DEBUG_DRAW_EXPORT
#    define KE_RENDER_DEBUG_DRAW_API KE_EXPORT
#  else
#    define KE_RENDER_DEBUG_DRAW_API KE_IMPORT
#  endif
#endif

/**
 * Gives the parts ke_render_debug_draw contains: `render_debug_draw`, providing ke_debug_draw, with the slots `service`,
 * `device`, `frame`, `scene`, `camera` and `job`, and the hook `render_queue`, the ke_schedule_set its system joins.
 * @param out_count [out] Receives how many parts the returned array holds.
 * @return [borrowed] The parts, valid while the library is loaded.
 */
KE_RENDER_DEBUG_DRAW_API const ke_part *ke_render_debug_draw_parts(size_t *out_count);

#ifdef __cplusplus
}
#endif

#endif
