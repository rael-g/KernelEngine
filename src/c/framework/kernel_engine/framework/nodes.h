#ifndef KERNEL_ENGINE_FRAMEWORK_NODES_H_
#define KERNEL_ENGINE_FRAMEWORK_NODES_H_

#include <kernel_engine/result/result.h>
#include <kernel_engine/ecs/ecs.h>
#include <kernel_engine/ecs/commands.h>
#include <kernel_engine/framework/node_ids.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /// The nodes of registered types as a system that is not a behaviour reaches them: a scene loader, a
    /// domain raising its events. The provider of `ke_node_types` provides it over the same types.
    typedef struct ke_nodes
    {
        void *handle;

        /// The queue of the behaviour running now, which its own structural changes are recorded into.
        /// @return [borrowed] The queue, valid until the behaviour returns; NULL while none runs.
        ke_ecs_commands *(*commands)(struct ke_nodes *self);

        /// Records a node of @p type named @p name under @p parent into @p commands, its fields
        /// and the components its type names in `with` holding their initial values. The one
        /// way a node is created: a behaviour's ctx->spawn is this call with its own commands.
        /// @param commands The queue the node is recorded into.
        /// @param name     [utf8]
        /// @param parent   KE_ENTITY_INVALID places it at the root.
        /// @param components [array_of:component_count, default:empty] Components the node starts
        ///                   with in place of its type's initial values.
        /// @param out_node [out] Usable as a reference at once; the node exists once the commands
        ///                 are applied.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for null commands, a component the type
        ///         does not carry or one whose size is not its registered size; KE_RESULT_NOT_FOUND for a type never registered, or the queue's code.
        ke_result (*spawn)(struct ke_nodes *self, ke_ecs_commands *commands, ke_node_type_id type, const char *name,
                           ke_entity parent, const ke_node_component *components, uint32_t component_count, ke_entity *out_node);

        /// The bytes a node of @p type is born with in @p part.
        /// @return [borrowed] The part's registered size of bytes, valid while the node types
        ///         live; NULL when the type was never registered or does not carry the part.
        const void *(*initial)(struct ke_nodes *self, ke_node_type_id type, ke_part_id part);

        /// Whether a node of @p type carries @p part: its fields or one its type names in `with`.
        /// @return false for a type never registered.
        bool (*carries)(struct ke_nodes *self, ke_node_type_id type, ke_part_id part);

        /// Whether the type of @p node has a handler for @p event.
        /// @return false for a node that is not of a registered type or an event never registered.
        bool (*handles)(struct ke_nodes *self, ke_entity node, ke_event_id event);

        /// Records @p data as an event of type @p event into @p commands, for a system that is not
        /// a behaviour; delivered as `ke_node_ctx.raise_to` says.
        /// @param commands The queue the event is recorded into.
        /// @param target The addressee; KE_ENTITY_INVALID addresses every node.
        /// @param data [bytes_of:size] Copied.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for null commands or a size that is not the
        ///         event's; KE_RESULT_NOT_FOUND for an event never registered; or the queue's code.
        ke_result (*raise)(struct ke_nodes *self, ke_ecs_commands *commands, ke_event_id event, ke_entity target, const void *data, size_t size);

        /// Replaces the text a field holds as the node context's `set_text` does, for a system that is
        /// not a behaviour: a scene loader writing the fields of a node it has not attached yet.
        /// @param field [inout] A `ke_text` field.
        /// @param text  [utf8] Copied.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null argument; KE_RESULT_OUT_OF_MEMORY.
        ke_result (*set_text)(struct ke_nodes *self, ke_text *field, const char *text);

        /// The interned name for @p text, as the node context's `name` answers it.
        /// @param text [utf8]
        /// @return [borrowed] The name; NULL for a null @p text or when memory is short.
        ke_name (*name)(struct ke_nodes *self, const char *text);
    } ke_nodes;

#ifdef __cplusplus
}
#endif

#endif
