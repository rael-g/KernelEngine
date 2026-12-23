#ifndef KERNEL_ENGINE_IO_INLINE_IO_INLINE_PARTS_H_
#define KERNEL_ENGINE_IO_INLINE_IO_INLINE_PARTS_H_

#include <kernel_engine/assembly/part.h>
#include <kernel_engine/common/export.h>

#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_IO_INLINE_API
#  ifdef KE_IO_INLINE_EXPORT
#    define KE_IO_INLINE_API KE_EXPORT
#  else
#    define KE_IO_INLINE_API KE_IMPORT
#  endif
#endif

/**
 * Gives the parts ke_io_inline contains: `io_inline`, providing ke_io, with the slot `file_system`.
 * @param out_count [out] Receives how many parts the returned array holds.
 * @return [borrowed] The parts, valid while the library is loaded.
 */
KE_IO_INLINE_API const ke_part *ke_io_inline_parts(size_t *out_count);

#ifdef __cplusplus
}
#endif

#endif
