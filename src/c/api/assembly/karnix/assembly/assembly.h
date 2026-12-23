#ifndef KARNIX_ASSEMBLY_ASSEMBLY_H_
#define KARNIX_ASSEMBLY_ASSEMBLY_H_

#include <karnix/logger/log_callback.h>
#include <karnix/assembly/part.h>
#include <karnix/result/result.h>

#ifdef __cplusplus
extern "C" {
#endif

/// What resolve returns when the composition cannot be assembled.
#define KE_RESULT_ASSEMBLY_UNRESOLVED KE_RESULT_CODE(KE_RESULT_DOMAIN_ASSEMBLY, 1)

/// Why a composition cannot be assembled.
typedef enum ke_assembly_failure {
    /// An instance names a part no one added.
    KE_ASSEMBLY_FAILURE_UNKNOWN_PART = 1,
    /// A binding, an order or a default names an instance or a slot that does not exist.
    KE_ASSEMBLY_FAILURE_UNKNOWN_NAME = 2,
    /// A slot that takes one instance has no candidate.
    KE_ASSEMBLY_FAILURE_UNSATISFIED = 3,
    /// A bound instance does not provide the slot's contract.
    KE_ASSEMBLY_FAILURE_WRONG_CONTRACT = 5,
    /// The instances need each other, or the orders of a slot contradict each other.
    KE_ASSEMBLY_FAILURE_CYCLE = 6,
    /// A part or an external contract is given a name already taken, or an instance of a part the name of one given from outside.
    KE_ASSEMBLY_FAILURE_DUPLICATE = 8,
    /// Instances of different parts are created with the same section, whose keys one of them would refuse.
    KE_ASSEMBLY_FAILURE_SHARED_SECTION = 9,
} ke_assembly_failure;

/// Receives one reason a composition cannot be assembled.
/// @param ctx [context] Forwarded from resolve.
/// @param failure The reason.
/// @param instance [borrowed,utf8,optional] The instance it concerns; valid only during the call.
/// @param name [borrowed,utf8,optional] The slot, part or instance name it concerns; valid only during the call.
/// @param detail [borrowed,utf8] A line naming what was found: for a name nothing declares, the names of that kind
///        that exist; for a slot with no candidate, the instances that provide its contract. Valid only during
///        the call.
typedef void (*ke_assembly_report_fn)(void *ctx, ke_assembly_failure failure, const char *instance, const char *name,
                                      const char *detail);

struct ke_composition_handle;

/// Creates a composition, as the factory of a template does.
/// @param out_composition [out] Receives the composition; left zeroed on failure.
/// @return KE_OK, or why the composition could not be created.
typedef ke_result (*ke_composition_template_fn)(struct ke_composition_handle *out_composition);

/// [interface] Assembles instances of parts from a composition: which instances exist, of which part, with which
/// section of settings, and which instance each slot is bound to. Nothing is created before the whole
/// composition resolves. Every name is copied. Gathering records what it is given and checks nothing: every
/// mistake in it, as a part or external name taken twice or a name nothing declares, is reported by resolve, with
/// the others. What the composition says twice is not a mistake: the last said wins, and resolve logs each
/// replacement.
typedef struct ke_assembly {
    void *handle;

    /// Sends every line the parts' libraries log to @p log: resolve calls each distinct log setter of the parts once,
    /// before anything is created. Without it they log to stderr.
    /// @param log [callback] Receives each line, on whichever thread logged; must outlive the assembly.
    /// @param log_ctx [context] Handed to @p log unchanged.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p log; KE_RESULT_NOT_SUPPORTED after resolve.
    ke_result (*route_log)(struct ke_assembly *self, ke_log_callback log, void *log_ctx);

    /// Makes @p part available to instances.
    /// @param part [borrowed] Must outlive the assembly.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p part; KE_RESULT_NOT_SUPPORTED after resolve;
    ///         KE_RESULT_OUT_OF_MEMORY.
    ke_result (*add_part)(struct ke_assembly *self, const ke_part *part);

    /// Writes the composition @p composition_template creates into the assembly, then destroys it. The parts it names are the
    /// host's to add, and what is declared after it replaces what it said.
    /// @param composition_template Called once, during the call.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p composition_template; KE_RESULT_NOT_SUPPORTED after resolve;
    ///         or the code the template or the composition failed with, what was written before a failure staying.
    ke_result (*add_template)(struct ke_assembly *self, ke_composition_template_fn composition_template);

    /// Declares the instance @p name of the part @p part, created with the section @p section of the configuration.
    /// @param name [utf8] An instance already declared by a part is replaced by this declaration: its part and
    ///        section are replaced; what it was bound and ordered on its slots, and the binds of other instances to
    ///        its name, stay and apply to the replacement, resolve reporting a bind to a slot its new part lacks.
    ///        It counts as added now. A name given from outside, by add_external, cannot be declared again.
    /// @param part [utf8] A part's name.
    /// @param section [utf8,optional] A section of the configuration; NULL creates the instance with empty settings.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p name or @p part; KE_RESULT_NOT_SUPPORTED after
    ///         resolve; KE_RESULT_OUT_OF_MEMORY.
    ke_result (*add_instance)(struct ke_assembly *self, const char *name, const char *part, const char *section);

    /// Declares that the instance @p name, made by someone else, provides @p contract as @p instance; called once per
    /// contract it provides. Never destroyed by the assembly.
    /// @param name [utf8] No instance of a part has it.
    /// @param contract [utf8] The contract @p instance is the vtable of.
    /// @param instance [borrowed] Must outlive the assembly.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null argument; KE_RESULT_NOT_SUPPORTED after resolve;
    ///         KE_RESULT_OUT_OF_MEMORY.
    ke_result (*add_external)(struct ke_assembly *self, const char *name, const char *contract, void *instance);

    /// Binds the slot @p slot of @p instance to @p target; a slot that takes many is bound once per target, a bind
    /// repeated counting once, and a slot that takes one takes the target bound last.
    /// @param instance [utf8]
    /// @param slot [utf8]
    /// @param target [utf8] An instance's name.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null argument; KE_RESULT_NOT_SUPPORTED after resolve;
    ///         KE_RESULT_OUT_OF_MEMORY.
    ke_result (*bind)(struct ke_assembly *self, const char *instance, const char *slot, const char *target);

    /// Orders two instances bound to the slot @p slot of @p instance: @p first comes before @p then. Instances of a
    /// slot with no order between them come in no guaranteed order. With no @p slot, orders two instances bound to
    /// slots of @p instance, the same or different ones, by the positions the part receives.
    /// @param instance [utf8]
    /// @param slot [utf8,optional] NULL orders across the slots of @p instance.
    /// @param first [utf8]
    /// @param then [utf8]
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null argument other than @p slot; KE_RESULT_NOT_SUPPORTED
    ///         after resolve;
    ///         KE_RESULT_OUT_OF_MEMORY.
    ke_result (*order)(struct ke_assembly *self, const char *instance, const char *slot, const char *first,
                       const char *then);

    /// Names the instance every slot of @p contract the composition binds nothing to takes; the last call for a
    /// contract wins.
    /// @param contract [utf8]
    /// @param instance [utf8]
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null argument; KE_RESULT_NOT_SUPPORTED after resolve;
    ///         KE_RESULT_OUT_OF_MEMORY.
    ke_result (*set_default)(struct ke_assembly *self, const char *contract, const char *instance);

    /// Resolves the whole composition, creating nothing. A slot that takes one instance, or none, takes the one bound
    /// to it last, else the default of its contract, else the instance that provides it and was added last; a slot that
    /// takes many takes exactly the instances bound to it, none when nothing is. An instance that was a candidate
    /// for slots, lost every one and is taken by no instance that stays is not created, and neither is one of a part
    /// on demand that no instance that stays takes; an empty slot of an instance not created is no mistake. Every
    /// reason it cannot be assembled is reported.
    /// @param report [closure:ctx,optional] Receives each reason; NULL reports none.
    /// @param ctx [context] Handed to @p report unchanged.
    /// @return KE_OK; KE_RESULT_ASSEMBLY_UNRESOLVED when any reason was found; KE_RESULT_NOT_SUPPORTED when already
    ///         resolved.
    ke_result (*resolve)(struct ke_assembly *self, ke_assembly_report_fn report, void *ctx);

    /// Creates the instances whose slots are ready, each after every instance it is bound to became usable,
    /// pumping the instances already made while one is not. An instance whose creation answers
    /// KE_RESULT_NOT_SUPPORTED is left out with a warning, the slots that would have taken it going without; when a
    /// slot that takes exactly one had taken it, that is a failure.
    /// @return KE_OK once every instance is made and usable; KE_RESULT_PENDING while one is becoming usable;
    ///         KE_RESULT_NOT_SUPPORTED before resolve; the code an instance failed to be created or to become usable
    ///         with, every instance made so far destroyed in reverse.
    ke_result (*advance)(struct ke_assembly *self);

    /// Gives the instance @p name as the vtable of @p contract.
    /// @param name [utf8]
    /// @param contract [utf8] One of the contracts the instance provides.
    /// @param out_instance [out] Receives the vtable.
    /// @return KE_OK; KE_RESULT_NOT_FOUND when no instance has that name, it does not provide @p contract or it is
    ///         not made yet; KE_RESULT_INVALID_ARGUMENT for a null argument.
    ke_result (*get)(struct ke_assembly *self, const char *name, const char *contract, void **out_instance);
} ke_assembly;

/// [owner] Destroying it destroys every instance it made, in the reverse of the order it made them.
typedef struct ke_assembly_handle {
    ke_assembly *ref;
    void (*destroy)(ke_assembly *self);
} ke_assembly_handle;

#ifdef __cplusplus
}
#endif

#endif
