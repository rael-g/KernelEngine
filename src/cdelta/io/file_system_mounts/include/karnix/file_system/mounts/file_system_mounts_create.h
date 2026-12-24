#ifndef KARNIX_FILE_SYSTEM_MOUNTS_FILE_SYSTEM_MOUNTS_CREATE_H_
#define KARNIX_FILE_SYSTEM_MOUNTS_FILE_SYSTEM_MOUNTS_CREATE_H_

#include <karnix/common/export.h>
#include <karnix/file_system/mounts/file_system_mount.h>
#include <karnix/io/file_system.h>
#include <karnix/memory/allocator.h>

#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_FILE_SYSTEM_MOUNTS_API
#  ifdef KE_FILE_SYSTEM_MOUNTS_EXPORT
#    define KE_FILE_SYSTEM_MOUNTS_API KE_EXPORT
#  else
#    define KE_FILE_SYSTEM_MOUNTS_API KE_IMPORT
#  endif
#endif

/**
 * Creates one ke_file_system over several, which never change afterwards. A path is asked of the mounts whose
 * prefix it begins with, the last of @p mounts first: one that answers KE_RESULT_NOT_FOUND leaves it to the next, and
 * any other answer, a failure included, is the answer. A write goes to the first of them alone. A path no mount takes
 * is KE_RESULT_NOT_FOUND.
 * @param allocator [borrowed] Where the file system takes its memory; outlives it.
 * @param mounts [borrowed] @p count mounts, copied with their prefixes.
 * @param count How many mounts there are, at least one.
 * @param out_file_system [out] Receives the file system; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p allocator, @p mounts or @p out_file_system, a zero @p count, or a mount
 *         with a null prefix or file system; KE_RESULT_OUT_OF_MEMORY.
 */
KE_FILE_SYSTEM_MOUNTS_API ke_result ke_file_system_mounts_create(ke_allocator *allocator, const ke_file_system_mount *mounts,
                                                                 size_t count,
                                                                 ke_file_system_handle *out_file_system);

#ifdef __cplusplus
}
#endif

#endif
