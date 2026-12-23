#ifndef KERNEL_ENGINE_SDK_PATHS_H_
#define KERNEL_ENGINE_SDK_PATHS_H_

#include <kernel_engine/common/export.h>
#include <kernel_engine/result/result.h>
#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_SDK_API
#  ifdef KE_SDK_EXPORT
#    define KE_SDK_API KE_EXPORT
#  else
#    define KE_SDK_API KE_IMPORT
#  endif
#endif

/**
 * Writes the path of @p name inside the directory of the running executable, as the operating system answers it.
 * @param name [utf8] A path relative to that directory.
 * @param buffer [bytes_of:capacity] Receives the path, terminated.
 * @param capacity The bytes @p buffer holds.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null argument or a path that does not fit; KE_RESULT_NOT_FOUND when the
 *         directory is unknown.
 */
KE_SDK_API ke_result ke_sdk_beside_executable(const char *name, char *buffer, size_t capacity);

#ifdef __cplusplus
}
#endif

#endif
