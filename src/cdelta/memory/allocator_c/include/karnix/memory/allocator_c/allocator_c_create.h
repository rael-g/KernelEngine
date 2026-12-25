#ifndef KARNIX_MEMORY_ALLOCATOR_C_ALLOCATOR_C_CREATE_H_
#define KARNIX_MEMORY_ALLOCATOR_C_ALLOCATOR_C_CREATE_H_

#include <karnix/common/export.h>
#include <karnix/memory/allocator.h>

#ifndef KE_ALLOCATOR_C_API
#  ifdef KE_ALLOCATOR_C_EXPORT
#    define KE_ALLOCATOR_C_API KE_EXPORT
#  else
#    define KE_ALLOCATOR_C_API KE_IMPORT
#  endif
#endif

#ifdef __cplusplus
extern "C" {
#endif

/**
 * Creates an allocator over the C library's malloc. A block holds at most 2147483647 bytes.
 * @param out_allocator [out] Receives the allocator; left zeroed on failure.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p out_allocator; KE_RESULT_OUT_OF_MEMORY.
 */
KE_ALLOCATOR_C_API ke_result ke_allocator_c_create(ke_allocator_handle *out_allocator);

#ifdef __cplusplus
}
#endif

#endif
