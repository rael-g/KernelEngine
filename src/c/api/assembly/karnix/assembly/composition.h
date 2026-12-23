#ifndef KARNIX_ASSEMBLY_COMPOSITION_H_
#define KARNIX_ASSEMBLY_COMPOSITION_H_

#include <karnix/assembly/assembly.h>
#include <karnix/result/result.h>

#ifdef __cplusplus
extern "C"
{
#endif

/**
 * A composition written in code: which instances exist, with which section, bound to which, written into an assembly
 * through its composition slots (add_instance, bind, order, set_default). It adds no part, since which parts exist is
 * what the host linked; a host adds the parts the composition names before it composes.
 */
typedef struct ke_composition
{
    void *handle;

    /**
     * Writes the composition into @p assembly. Calls made before a failure stay; resolve reports any mistake in what
     * was written.
     * @param assembly [borrowed] The assembly written to.
     * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null argument; or the code of the call to @p assembly that
     *         failed.
     */
    ke_result (*compose)(struct ke_composition *self, ke_assembly *assembly);
} ke_composition;

/** [owner] */
typedef struct ke_composition_handle
{
    ke_composition *ref;
    void (*destroy)(ke_composition *self);
} ke_composition_handle;

#ifdef __cplusplus
}
#endif

#endif
