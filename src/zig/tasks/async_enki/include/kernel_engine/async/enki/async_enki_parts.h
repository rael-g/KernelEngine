#ifndef KERNEL_ENGINE_ASYNC_ENKI_ASYNC_ENKI_PARTS_H_
#define KERNEL_ENGINE_ASYNC_ENKI_ASYNC_ENKI_PARTS_H_

#include <kernel_engine/assembly/part.h>
#include <kernel_engine/common/export.h>

#include <stddef.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_ASYNC_ENKI_CREATE_API
#  ifdef KE_ASYNC_ENKI_CREATE_EXPORT
#    define KE_ASYNC_ENKI_CREATE_API KE_EXPORT
#  else
#    define KE_ASYNC_ENKI_CREATE_API KE_IMPORT
#  endif
#endif

/**
 * Gives the parts ke_async_enki contains: `async_enki`, providing ke_async.
 * @param out_count [out] Receives how many parts the returned array holds.
 * @return [borrowed] The parts, valid while the library is loaded.
 */
KE_ASYNC_ENKI_CREATE_API const ke_part *ke_async_enki_parts(size_t *out_count);

#ifdef __cplusplus
}
#endif

#endif
