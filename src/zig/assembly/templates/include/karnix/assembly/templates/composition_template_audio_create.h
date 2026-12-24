#ifndef KARNIX_ASSEMBLY_TEMPLATES_COMPOSITION_TEMPLATE_AUDIO_CREATE_H_
#define KARNIX_ASSEMBLY_TEMPLATES_COMPOSITION_TEMPLATE_AUDIO_CREATE_H_

#include <karnix/assembly/composition.h>
#include <karnix/common/export.h>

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
 * Creates the template `audio`, meant to be added after `runtime`: the audio device, the mixer that plays into it and
 * the system of the audio sources.
 * @param out_composition [out] Receives the composition; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p out_composition; KE_RESULT_OUT_OF_MEMORY.
 */
KE_COMPOSITION_TEMPLATES_API ke_result ke_composition_template_audio_create(ke_composition_handle *out_composition);

#ifdef __cplusplus
}
#endif

#endif
