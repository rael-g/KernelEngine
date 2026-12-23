
#ifndef KERNEL_ENGINE_WINDOW_GLFW_GLFW_WINDOW_H_
#define KERNEL_ENGINE_WINDOW_GLFW_GLFW_WINDOW_H_

#include <kernel_engine/configuration/settings.h>
#include <kernel_engine/window/window.h>
#include <kernel_engine/common/export.h>

#ifndef KE_WINDOW_API
#  ifdef KE_WINDOW_EXPORT
#    define KE_WINDOW_API KE_EXPORT
#  else
#    define KE_WINDOW_API KE_IMPORT
#  endif
#endif

#ifdef __cplusplus
extern "C" {
#endif

struct ke_input;

/**
 * Creates a window and starts it.
 * @param input [borrowed,optional] Input sink target.
 * @param settings [borrowed] Read once: the KE_WINDOW_SETTING_* keys, each with this
 *        implementation's default when absent (title "KernelEngine", 1280 by 720, not fullscreen).
 * @param out_window [out] Receives the window; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p settings or @p out_window, or a
 *         setting that is unknown, of another type or outside 1 to 16384 for a size;
 *         KE_RESULT_OUT_OF_MEMORY; KE_RESULT_GENERAL when the OS refuses the window.
 */
KE_WINDOW_API ke_result ke_window_glfw_create(struct ke_input *input, ke_settings *settings, ke_window_handle *out_window);

#ifdef __cplusplus
}
#endif

#endif
