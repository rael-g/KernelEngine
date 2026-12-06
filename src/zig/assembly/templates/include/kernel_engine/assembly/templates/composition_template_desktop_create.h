#ifndef KERNEL_ENGINE_ASSEMBLY_TEMPLATES_COMPOSITION_TEMPLATE_DESKTOP_CREATE_H_
#define KERNEL_ENGINE_ASSEMBLY_TEMPLATES_COMPOSITION_TEMPLATE_DESKTOP_CREATE_H_

#include <kernel_engine/assembly/composition.h>
#include <kernel_engine/common/export.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_COMPOSITION_TEMPLATES_API
#  ifdef KE_COMPOSITION_TEMPLATES_EXPORT
#    define KE_COMPOSITION_TEMPLATES_API KE_EXPORT
#  else
#    define KE_COMPOSITION_TEMPLATES_API KE_IMPORT
#  endif
#endif

/**
 * Creates the template `desktop`, meant to be added after `runtime`: input, the second world and the render
 * schedules with their binds and orders on the instance `layout`, the extraction, a GLFW window with a WebGPU
 * device and window target, the renderer with its passes, fonts, the UI and labels, audio, sound, and the instance
 * `runner` over the window.
 * @param out_composition [out] Receives the composition; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p out_composition; KE_RESULT_OUT_OF_MEMORY.
 */
KE_COMPOSITION_TEMPLATES_API ke_result ke_composition_template_desktop_create(ke_composition_handle *out_composition);

#ifdef __cplusplus
}
#endif

#endif
