#ifndef KARNIX_FRAMEWORK_NODE_TYPES_H_
#define KARNIX_FRAMEWORK_NODE_TYPES_H_

#include <karnix/result/result.h>
#include <karnix/ecs/ecs.h>
#include <karnix/framework/node_ids.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /// [bag] A component every node of a type carries beside its fields, and how it is born. A table of
    /// them ends with an entry whose `component` is NULL.
    typedef struct ke_node_with
    {
        const ke_component_desc *component; ///< [borrowed] How the component is registered: its name, size, alignment and field table.
        const void              *initial;   ///< [typed] The component's registered size of bytes each node starts with; NULL starts it zeroed.
    } ke_node_with;

    /// How an event reaches the nodes whose types handle it.
    typedef enum ke_event_form
    {
        /// Raised to one node with `raise_to`, which alone reads it.
        KE_EVENT_ADDRESSED,
        /// Raised to no node with `raise`, and read by every node whose type handles it.
        KE_EVENT_BROADCAST,
    } ke_event_form;

    /// [bag] What an event type is registered with: its name, the size and alignment of the data it
    /// carries, and its form.
    typedef struct ke_event_desc
    {
        /// [utf8] The name handlers find the event by.
        const char *name;
        /// The size of the data the event carries; 0 for an event without data.
        size_t size;
        /// A power of two when `size` is not 0.
        size_t alignment;
        /// Whether the event is addressed to one node or broadcast.
        ke_event_form form;
    } ke_event_desc;

    typedef struct ke_node_ctx ke_node_ctx;

    /// An input action named by a field of a node. The type's `initial` gives the default name and a scene
    /// may rename it; a name no map holds reads 0 or false and is logged once.
    typedef struct ke_action_ref
    {
        /// The action's name in the input action maps.
        ke_name name;
    } ke_action_ref;

    /// One call of the update or fixed_update of a type over its nodes. The body walks them with
    /// next, which fills a cursor with each node in turn.
    /// @param ctx       What the body works with for the duration of the call.
    /// @param user_data [context] The desc's user_data.
    /// @param dt        Seconds since the previous tick, or the fixed timestep in fixed_update.
    /// @return KE_OK, or the code of the work it could not finish; the tick fails with it.
    typedef ke_result (*ke_node_update_fn)(ke_node_ctx *ctx, void *user_data, float dt);

    /// One call of the ready or exit of a type over its nodes, walked as `ke_node_update_fn`'s.
    /// @param ctx       What the body works with for the duration of the call.
    /// @param user_data [context] The desc's user_data.
    /// @return KE_OK, or the code of the work it could not finish; the tick fails with it.
    typedef ke_result (*ke_node_ready_fn)(ke_node_ctx *ctx, void *user_data);

    /// One call of the handler of an event over every pair of a node of its type and an event
    /// raised for it; the cursor's `event` points at the event, NULL for an event without data.
    /// @param ctx       What the body works with for the duration of the call.
    /// @param user_data [context] The desc's user_data.
    /// @return KE_OK, or the code of the work it could not finish; the tick fails with it.
    typedef ke_result (*ke_node_on_fn)(ke_node_ctx *ctx, void *user_data);

    /// [borrowed] A function a type runs for the event registered under a name. A table of them ends with
    /// an entry whose `event` is NULL.
    typedef struct ke_node_handler
    {
        /// [utf8] The name the event was registered under, found when the type is registered.
        const char   *event;
        /// [closure:user_data] Runs in PostUpdate for each node of the type and each event of the name raised for it.
        ke_node_on_fn on;
        /// The size of the event the function reads; registration refuses a size that is not the event's, 0 for an event without data.
        size_t        size;
    } ke_node_handler;

    /// Where a walk stands: the node it moved to and, for an on handler, the event it is
    /// delivering. The caller owns it and `next` fills it.
    typedef struct ke_node_cursor
    {
        /// The node next moved to; KE_ENTITY_INVALID before the first call of next.
        ke_entity self;

        /// [typed] The node's own fields, the struct its type was registered with; NULL for a type
        /// without fields.
        void *fields;

        /// [typed] The event an on handler is delivering; NULL in every other behaviour.
        const void *event;

        /// The type of `event`; KE_COMPONENT_INVALID in every other behaviour.
        ke_event_id event_type;
    } ke_node_cursor;

    /// What the function of a `parallel_for` is given: the one node it is called for, and nothing else.
    typedef struct ke_node_each_ctx
    {
        void *handle;

        /// A part of the node, among those the behaviour declares: its type's fields and the parts of its
        /// `with`, or the parts of a behaviour registered by parts.
        /// @param part The part's id, found once with the node types' find_part.
        /// @param size The size of the part's struct.
        /// @return [typed] The part's memory; NULL for a part the behaviour does not declare, or a
        ///         @p size that is not the part's (logged).
        void *(*part)(struct ke_node_each_ctx *self, ke_part_id part, size_t size);
    } ke_node_each_ctx;

    /// One node of a `parallel_for`, on any worker, at the same time as others: it writes that node only.
    /// @param node   The node, for the duration of the call.
    /// @param fields [typed,nullable] The node's own fields; NULL for a type without fields and in a
    ///               behaviour registered by parts.
    /// @param shared [typed,nullable] What the `parallel_for` was given; read only.
    /// @param dt     The behaviour's.
    typedef void (*ke_node_each_fn)(ke_node_each_ctx *node, void *fields, const void *shared, float dt);

    /// What a behaviour is given. Behaviours run one at a time, never two at once, so a body
    /// may read any node; what it changes in the structure (a node, an event) is applied after
    /// the body returns. The order between two behaviours of a phase is not promised: what depends on
    /// it is one behaviour, or an event.
    struct ke_node_ctx
    {
        void *handle;

        /// Moves to the next node, or the next pair of a node and an event.
        /// @param out_cursor [out] Receives where the walk stands; its node is KE_ENTITY_INVALID
        ///                   once there is none left.
        /// @return false when there is none left.
        bool (*next)(ke_node_ctx *self, ke_node_cursor *out_cursor);

        /// A part of any node, the current node's or another's: its fields or one its type names in `with`.
        /// @param node The node; KE_ENTITY_INVALID answers NULL.
        /// @param part The part's id, found once with the node types' find_part.
        /// @param size The size of the part's struct.
        /// @return [typed] The part's memory on @p node; NULL for a node without the part, or a
        ///         @p size that is not the part's (logged).
        void *(*part)(ke_node_ctx *self, ke_entity node, ke_part_id part, size_t size);

        /// Replaces the text a field holds with a copy of @p text, which the node owns and the
        /// framework frees with the node or at the next replacement.
        /// @param field [inout] A `ke_text` field of a part of the current node or of another.
        /// @param text  [utf8] Copied.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null argument; KE_RESULT_OUT_OF_MEMORY.
        ke_result (*set_text)(ke_node_ctx *self, ke_text *field, const char *text);

        /// The interned name for @p text: the same pointer for every call with the same characters,
        /// valid as long as the node types live.
        /// @param text [utf8]
        /// @return [borrowed] The name; NULL for a null @p text or when memory is short.
        ke_name (*name)(ke_node_ctx *self, const char *text);

        /// The node's parent, KE_ENTITY_INVALID for a node at the root.
        ke_entity (*parent)(ke_node_ctx *self, ke_entity node);

        /// The child of @p node named @p name, KE_ENTITY_INVALID when it has none.
        /// @param name [utf8]
        ke_entity (*child)(ke_node_ctx *self, ke_entity node, const char *name);

        /// The first child of @p node, KE_ENTITY_INVALID when it has none.
        ke_entity (*first_child)(ke_node_ctx *self, ke_entity node);

        /// The child after @p node under the same parent, KE_ENTITY_INVALID after the last.
        ke_entity (*next_sibling)(ke_node_ctx *self, ke_entity node);

        /// The value of an axis action, 0 without input actions or for a name no map holds.
        float (*axis)(ke_node_ctx *self, const ke_action_ref *action);

        /// Whether a button action was pressed this tick, false without input actions or for a
        /// name no map holds.
        bool (*pressed)(ke_node_ctx *self, const ke_action_ref *action);

        /// Records a node of @p type named @p name under @p parent, its fields and the
        /// parts its type names in `with` holding their initial values.
        /// @param name   [utf8]
        /// @param parent KE_ENTITY_INVALID places it at the root.
        /// @param parts [array_of:part_count, default:empty] Parts the node starts
        ///                   with in place of its type's initial values.
        /// @param out_node [out] Usable as a reference at once; the node exists once the body
        ///                 returned.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a part the type does not carry or
        ///         one whose size is not its registered size;
        ///         KE_RESULT_NOT_FOUND for a type never registered, or the queue's code.
        ke_result (*spawn)(ke_node_ctx *self, ke_node_type_id type, const char *name, ke_entity parent,
                           const ke_node_part *parts, uint32_t part_count, ke_entity *out_node);

        /// Marks @p node and its descendants as leaving the tree: no behaviour but `exit`
        /// visits them again, and they are removed once each has run its exit.
        /// @return KE_OK, or the queue's code for a node not spawned as a node of a type, which is
        ///         removed when the commands are applied.
        ke_result (*destroy)(ke_node_ctx *self, ke_entity node);

        /// Points the scene slot nearest above the current node at the scene file @p path; the
        /// slot replaces its children on its next update.
        /// @param path [utf8] As a scene slot's path.
        /// @return KE_OK; KE_RESULT_NOT_FOUND when no scene slot holds the node;
        ///         KE_RESULT_INVALID_ARGUMENT for a null @p path.
        ke_result (*change_scene)(ke_node_ctx *self, const char *path);

        /// Records @p data as an event of type @p event. Every handler of a type listing it
        /// receives it exactly once, in the first PostUpdate after the run that raised it,
        /// whichever behaviour raised it and whatever the order of the handlers inside a run; an
        /// event raised by a handler reaches every handler in the next PostUpdate. It is gone
        /// once every handler has read it.
        /// @param data [bytes_of:size] Copied; NULL with size 0 for an event registered without data.
        /// @return KE_OK; KE_RESULT_NOT_FOUND for an event never registered,
        ///         KE_RESULT_INVALID_ARGUMENT for a size that is not the event's, or the queue's code.
        ke_result (*raise)(ke_node_ctx *self, ke_event_id event, const void *data, size_t size);

        /// Asks the runtime for the program to end; the host stops once it reads the request.
        void (*exit)(ke_node_ctx *self);

        /// The id of the node type registered under @p name, as the node types' find_type answers it.
        /// @param name [utf8]
        /// @param out_type [out] Receives the id; KE_COMPONENT_INVALID when none has the name.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p name; KE_RESULT_NOT_FOUND for a
        ///         name no type was registered under.
        ke_result (*find_type)(ke_node_ctx *self, const char *name, ke_node_type_id *out_type);

        /// Records @p data as an event of type @p event addressed to @p node: only that node is
        /// paired with it by a handler. Delivered and gone as `raise` says.
        /// @param node The addressee; KE_ENTITY_INVALID addresses every node, as `raise` does.
        /// @param data [bytes_of:size] Copied.
        /// @return As `raise`.
        ke_result (*raise_to)(ke_node_ctx *self, ke_event_id event, ke_entity node, const void *data, size_t size);

        /// Calls @p fn once for each node `next` would move to, on the workers of the job system, and returns once
        /// every call did. For work on a node that depends on no other; `next` walks the nodes
        /// from the first afterwards.
        /// @param fn        The work on one node.
        /// @param shared    [typed,nullable] Forwarded to @p fn, which only reads it.
        /// @param min_range The fewest nodes worth handing to a worker; a hint.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p fn, or once the body called `next`;
        ///         KE_RESULT_NOT_SUPPORTED in a behaviour that is neither `update` nor `fixed_update`; or the
        ///         job system's code, with no node visited.
        ke_result (*parallel_for)(ke_node_ctx *self, ke_node_each_fn fn, const void *shared, uint32_t min_range);
    };

    /// [bag] A node type: its name, its own fields, the components its nodes also carry, and its
    /// behaviours.
    typedef struct ke_node_type_desc
    {
        /// [utf8] The type's name; its nodes carry a tag registered as `node.<name>`.
        const char *name;

        /// [default:0] The bytes of the type's own fields, registered as a component under the type's name;
        /// 0 for a type made only of the components it names in `with`.
        size_t fields_size;

        /// [default:0] The alignment of the fields, a power of two when `fields_size` is not 0.
        size_t fields_alignment;

        /// [default:none] The fields' table, ending with a zeroed entry, copied by the ecs.
        const ke_component_field *fields;

        /// [typed, default:none] The `fields_size` bytes copied into the fields of each node
        /// spawned; none starts them zeroed.
        const void *initial;

        /// [default:none] Components every node of the type carries beside its fields, each
        /// with the value it is born with, ending with a zeroed entry; registering the type registers each.
        const ke_node_with *with;

        /// [closure:user_data, retained:return, default:none] Runs once per node, in the PreUpdate after the
        /// node is created, before its first update.
        ke_node_ready_fn ready;

        /// [closure:user_data, retained:return, default:none] Runs every tick, in Update.
        ke_node_update_fn update;

        /// [closure:user_data, retained:return, default:none] Runs every fixed step, in FixedUpdate.
        ke_node_update_fn fixed_update;

        /// [closure:user_data, retained:return, default:none] Runs once per node destroyed, in the
        /// PreUpdate after its destruction was recorded; the node and its descendants are removed
        /// in the PostUpdate after every one of them has run its exit.
        ke_node_ready_fn exit;

        /// [default:none] The events the type handles and the function that handles each, ending with a zeroed entry.
        const ke_node_handler *handlers;

        /// [context] Forwarded to every behaviour.
        void *user_data;
    } ke_node_type_desc;

    /// [bag] Behaviours over every node that carries a set of parts, whatever its type.
    typedef struct ke_node_behaviour_desc
    {
        /// [utf8] Names the behaviour's systems.
        const char *name;

        /// [borrowed] The names of the parts a node carries all of to be visited, ending with NULL; at least one,
        /// none twice.
        const char *const *parts;

        /// [closure:user_data, retained:return, default:none] Runs every tick, in Update; the cursor's `fields` is NULL.
        ke_node_update_fn update;

        /// [closure:user_data, retained:return, default:none] Runs every fixed step, in FixedUpdate; the cursor's
        /// `fields` is NULL.
        ke_node_update_fn fixed_update;

        /// [default:none] The events handled and the function that handles each, ending with a zeroed entry.
        const ke_node_handler *handlers;

        /// [context] Forwarded to every function.
        void *user_data;
    } ke_node_behaviour_desc;

    /// Node types and the events between them: each behaviour of a registered type runs as a
    /// system of its schedule over the nodes of the type, one behaviour at a time. A type named
    /// `node`, with no fields and no components, is registered from the start.
    typedef struct ke_node_types
    {
        void *handle;

        /// Registers a node type and the systems of its behaviours, and each component of `with` as the ecs's
        /// component_register does: one already registered with the same name and layout keeps its id.
        /// @param desc [borrowed] Read during the call; `initial` and the field table are copied.
        /// @param out_type [out] Receives the id of the type's tag.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null or nameless desc, a table or initial bytes
        ///         without `fields_size`, `initial` without fields, a handler without a function, or one whose size is not its event's; KE_RESULT_NOT_FOUND for an event never
        ///         registered; the ecs's or the runtime's code when it refuses.
        ke_result (*register_type)(struct ke_node_types *self, const ke_node_type_desc *desc, ke_node_type_id *out_type);

        /// Registers behaviours over every node carrying the parts @p desc names, of any type, registered
        /// before or after.
        /// @param desc [borrowed] Read during the call.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null or nameless desc, no part, a part named twice,
        ///         no function at all, a handler without a function, or one whose size is not its event's;
        ///         KE_RESULT_NOT_FOUND for a part or an event never registered; the ecs's or the runtime's
        ///         code when it refuses.
        ke_result (*register_behaviour)(struct ke_node_types *self, const ke_node_behaviour_desc *desc);

        /// Registers an event type, addressed or broadcast as the form of its desc says. An addressed event is raised to one
        /// node, and only that node reads it; a broadcast event is raised to no node, and every node whose type
        /// handles it reads it. `raise` refuses an addressed event, `raise_to` a broadcast one.
        /// @param event [borrowed] Its name, size, alignment and form.
        /// @param out_event [out] Receives the event's id.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null or nameless event or a form that is neither, or the ecs's code.
        ke_result (*register_event)(struct ke_node_types *self, const ke_event_desc *event, ke_event_id *out_event);

        /// The id of the type registered under @p name.
        /// @param name [utf8] The name its desc gave, `node` for the base type.
        /// @param out_type [out] Receives the id; KE_COMPONENT_INVALID when none has the name.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p name or @p out_type;
        ///         KE_RESULT_NOT_FOUND for a name no type was registered under.
        ke_result (*find_type)(struct ke_node_types *self, const char *name, ke_node_type_id *out_type);

        /// The id of the part registered under @p name, an engine part named by its `KE_PART_NAME_*`
        /// constant or one the game registered.
        /// @param name [utf8]
        /// @param out_part [out] Receives the id; KE_COMPONENT_INVALID when none has the name.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p name or @p out_part;
        ///         KE_RESULT_NOT_FOUND for a name no part was registered under.
        ke_result (*find_part)(struct ke_node_types *self, const char *name, ke_part_id *out_part);

        /// Makes a node of @p type at the root in code, before the program's first tick: it exists when that
        /// tick starts, and its `ready` runs in it.
        /// @param name   [utf8]
        /// @param fields [bytes_of:size] The node's fields in place of its type's initial value, copied with
        ///               the texts and names they hold; NULL with size 0 keeps the initial value.
        /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p name or a size that is not the fields' size;
        ///         KE_RESULT_NOT_FOUND for a type never registered; KE_RESULT_NOT_SUPPORTED once the first
        ///         tick started; KE_RESULT_OUT_OF_MEMORY; or the code the node was refused with.
        ke_result (*add_root)(struct ke_node_types *self, ke_node_type_id type, const char *name, const void *fields, size_t size);
    } ke_node_types;

    /// [owner]
    typedef struct ke_node_types_handle
    {
        ke_node_types *ref;
        void (*destroy)(ke_node_types *self);
    } ke_node_types_handle;

#ifdef __cplusplus
}
#endif

#endif
