#ifndef KERNEL_ENGINE_SDK_DEFAULTS_H_
#define KERNEL_ENGINE_SDK_DEFAULTS_H_

#include <kernel_engine/assembly/assembly.h>
#include <kernel_engine/common/export.h>
#include <kernel_engine/result/result.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_SDK_DEFAULTS_API
#  ifdef KE_SDK_DEFAULTS_EXPORT
#    define KE_SDK_DEFAULTS_API KE_EXPORT
#  else
#    define KE_SDK_DEFAULTS_API KE_IMPORT
#  endif
#endif

/**
 * Adds the parts of every library of the default desktop engine to @p assembly: window, GPU, sound and runner
 * included.
 * @param assembly [borrowed] The assembly that receives them.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p assembly; or the code the assembly refused a part with, the
 *         parts before it staying.
 */
KE_SDK_DEFAULTS_API ke_result ke_sdk_default_parts(ke_assembly *assembly);

#ifdef __cplusplus
}
#endif

#endif
