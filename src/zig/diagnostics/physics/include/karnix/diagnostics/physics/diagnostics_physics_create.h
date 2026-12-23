#ifndef KARNIX_DIAGNOSTICS_PHYSICS_DIAGNOSTICS_PHYSICS_CREATE_H_
#define KARNIX_DIAGNOSTICS_PHYSICS_DIAGNOSTICS_PHYSICS_CREATE_H_

#include <karnix/assembly/part.h>
#include <karnix/common/export.h>
#include <karnix/configuration/settings.h>
#include <karnix/diagnostics/debug_draw.h>
#include <karnix/physics/physics_2d.h>
#include <karnix/scheduling/schedule.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifndef KE_DIAGNOSTICS_PHYSICS_CREATE_API
#  ifdef KE_DIAGNOSTICS_PHYSICS_CREATE_EXPORT
#    define KE_DIAGNOSTICS_PHYSICS_CREATE_API KE_EXPORT
#  else
#    define KE_DIAGNOSTICS_PHYSICS_CREATE_API KE_IMPORT
#  endif
#endif

/**
 * Bridges the debug sink of a 2D physics world to a debug draw: when enabled, a system in @p set of @p schedule asks
 * the world to draw itself every frame, and each polygon, circle, segment and point is added to @p debug_draw in the
 * world's plane, for one frame. Disabled, it registers nothing. @p physics, @p debug_draw and @p schedule must outlive it.
 * @param settings [borrowed] Read once: `enabled`, a boolean, whether the world is drawn, default false;
 *        `circle_segments`, an integer from 3 to 1024, how many segments a circle has, default 24.
 * @param out_bridge [out] Receives the bridge, whose destroy unregisters its system; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a NULL pointer or a setting refused; the code of the schedule that
 *         refused the system; KE_RESULT_OUT_OF_MEMORY.
 */
KE_DIAGNOSTICS_PHYSICS_CREATE_API ke_result ke_physics_2d_debug_bridge_create(
    ke_physics_2d *physics, ke_debug_draw *debug_draw, ke_schedule *schedule, ke_schedule_set_id set,
    ke_settings *settings, ke_owner *out_bridge);

#ifdef __cplusplus
}
#endif

#endif
