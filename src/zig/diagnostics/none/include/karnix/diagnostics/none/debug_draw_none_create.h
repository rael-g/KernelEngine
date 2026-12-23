#ifndef KARNIX_DIAGNOSTICS_NONE_DEBUG_DRAW_NONE_CREATE_H_
#define KARNIX_DIAGNOSTICS_NONE_DEBUG_DRAW_NONE_CREATE_H_

#include <karnix/configuration/settings.h>
#include <karnix/common/export.h>
#include <karnix/diagnostics/debug_draw.h>

#ifdef __cplusplus
extern "C" {
#endif


#ifndef KE_DIAGNOSTICS_NONE_CREATE_API
#  ifdef KE_DIAGNOSTICS_NONE_CREATE_EXPORT
#    define KE_DIAGNOSTICS_NONE_CREATE_API KE_EXPORT
#  else
#    define KE_DIAGNOSTICS_NONE_CREATE_API KE_IMPORT
#  endif
#endif

/**
 * Creates a debug draw that accepts every call and draws nothing, for a build that ships without diagnostics.
 * @param settings [borrowed] Read once; it has no keys.
 * @param out_debug_draw [out] Receives the debug draw; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p settings or @p out_debug_draw, or a key it refuses;
 *         KE_RESULT_OUT_OF_MEMORY.
 */
KE_DIAGNOSTICS_NONE_CREATE_API ke_result ke_debug_draw_none_create(ke_settings *settings, ke_debug_draw_handle *out_debug_draw);

#ifdef __cplusplus
}
#endif

#endif
