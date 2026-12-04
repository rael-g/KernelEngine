#ifndef KERNEL_ENGINE_ASSEMBLY_STANDARD_COMPOSITION_STANDARD_CREATE_H_
#define KERNEL_ENGINE_ASSEMBLY_STANDARD_COMPOSITION_STANDARD_CREATE_H_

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
 * Creates the standard composition with a window: the job and async systems, I/O and input, the main and the render
 * world, one schedule per phase laid out on the scheduler, the extraction, the scene tree, physics, input actions,
 * node types and every domain's nodes, fonts, assets and scene files, a GLFW window with a WebGPU device, the deferred
 * renderer with the UI and labels, audio, and the instance `runner` over the window. The worlds read the project
 * file's section `ecs`, the schedules the section `schedule`, and every other instance that reads settings the
 * section of its own name.
 * @param out_composition [out] Receives the composition; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p out_composition; KE_RESULT_OUT_OF_MEMORY.
 */
KE_COMPOSITION_STANDARD_API ke_result ke_composition_standard_create(ke_composition_handle *out_composition);

#ifdef __cplusplus
}
#endif

#endif
