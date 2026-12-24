#ifndef KARNIX_MEMORY_ALLOCATOR_C_ALLOCATOR_C_PARTS_H_
#define KARNIX_MEMORY_ALLOCATOR_C_ALLOCATOR_C_PARTS_H_

#include <karnix/assembly/part.h>
#include <karnix/common/export.h>

#include <stddef.h>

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
 * Gives the parts ke_allocator_c contains: `allocator_c`, providing ke_allocator.
 * @param out_count [out] Receives how many parts the returned array holds.
 * @return [borrowed] The parts, valid while the library is loaded.
 */
KE_ALLOCATOR_C_API const ke_part *ke_allocator_c_parts(size_t *out_count);

#ifdef __cplusplus
}
#endif

#endif
