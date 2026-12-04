#ifndef KERNEL_ENGINE_ASSEMBLY_STANDARD_COMPOSITION_STANDARD_HEADLESS_CREATE_H_
#define KERNEL_ENGINE_ASSEMBLY_STANDARD_COMPOSITION_STANDARD_HEADLESS_CREATE_H_

#include <kernel_engine/assembly/composition.h>
#include <kernel_engine/common/export.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_COMPOSITION_STANDARD_API
#  ifdef KE_COMPOSITION_STANDARD_EXPORT
#    define KE_COMPOSITION_STANDARD_API KE_EXPORT
#  else
#    define KE_COMPOSITION_STANDARD_API KE_IMPORT
#  endif
#endif

/**
 * Creates the standard composition without a window: the one of ke_composition_standard_create with no render
 * world, extraction, window, device, renderer, fonts or audio, and the instance `runner` of the part
 * `runner_headless`, reading the section `runner`.
 * @param out_composition [out] Receives the composition; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p out_composition; KE_RESULT_OUT_OF_MEMORY.
 */
KE_COMPOSITION_STANDARD_API ke_result ke_composition_standard_headless_create(ke_composition_handle *out_composition);

#ifdef __cplusplus
}
#endif

#endif
