#ifndef KERNEL_ENGINE_ASSEMBLY_TEMPLATES_COMPOSITION_TEMPLATE_RUNTIME_CREATE_H_
#define KERNEL_ENGINE_ASSEMBLY_TEMPLATES_COMPOSITION_TEMPLATE_RUNTIME_CREATE_H_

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
 * Creates the template `runtime`: the job and async systems, I/O, input, the world and the schedules of every phase laid out on
 * the scheduler, the scene tree and its hierarchy, input actions, node types with every domain's node pack, assets
 * and scene files, and the default of ke_ecs set to the instance `world`. The world reads the project file's
 * section `ecs`, the schedules the section `schedule`, and every other instance that reads settings the section of
 * its own name.
 * @param out_composition [out] Receives the composition; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p out_composition; KE_RESULT_OUT_OF_MEMORY.
 */
KE_COMPOSITION_TEMPLATES_API ke_result ke_composition_template_runtime_create(ke_composition_handle *out_composition);

#ifdef __cplusplus
}
#endif

#endif
