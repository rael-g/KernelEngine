#ifndef KERNEL_ENGINE_SDK_NODE_H_
#define KERNEL_ENGINE_SDK_NODE_H_

#include <kernel_engine/audio/components.h>
#include <kernel_engine/ecs/transform.h>
#include <kernel_engine/framework/node_types.h>
#include <kernel_engine/sdk/field.h>
#include <kernel_engine/physics/components.h>
#include <kernel_engine/render/components.h>
#include <kernel_engine/render/ui/components.h>

#include <stdarg.h>
#include <stddef.h>
#include <stdio.h>

/**
 * @file
 * What a C behaviour writes most: returning a failed result, counting an array, declaring a node type's
 * initial value, handlers and the engine node it is composed with, reaching the parts of a node by id, and
 * formatting text into a node.
 */

/** Evaluates @p expr, a ke_result, and returns it from the enclosing function when it is not KE_OK. */
#define KE_TRY(expr)                       \
    do                                     \
    {                                      \
        ke_result ke_try_result_ = (expr); \
        if (ke_try_result_ != KE_OK)       \
            return ke_try_result_;         \
    } while (0)

/** The number of elements of the array @p array. */
#define KE_COUNT(array) ((uint32_t)(sizeof(array) / sizeof((array)[0])))

/** Declares, inside a `ke_node_type_desc`, the value @p value of the node's fields struct as what each node is born with. */
#define KE_NODE_INITIAL(value) .initial = &(value), .initial_size = sizeof(value)

/** Declares, inside a `ke_node_type_desc`, the handlers of the array @p list of `ke_node_handler`. */
#define KE_NODE_HANDLERS(list) .handlers = (list), .handler_count = KE_COUNT(list)

/**
 * Declares, inside a `ke_node_type_desc`, that the type is composed with the engine node whose `with` array is
 * @p base_with (`ke_rigidbody2d_node_with`): its nodes carry what that node carries, born as it is born.
 */
#define KE_NODE_WITH(base_with) .with = (base_with), .with_count = KE_COUNT(base_with)

/** The `ke_action_ref` naming the input action @p action_name, for a type's initial value. */
#define KE_ACTION(action_name) { .name = (action_name) }

/** The `ke_component_desc` of an event named @p event_name that carries no data. */
#define KE_EVENT(event_name) { .name = (event_name) }

#define KE_EVENT_RAISE_KE_BROADCAST(type)                                                                 \
    static inline ke_result type##_raise(ke_node_ctx *ctx, ke_component_id id, const type *event)         \
    {                                                                                                     \
        return ctx->raise(ctx, id, event, sizeof(type));                                                  \
    }
#define KE_EVENT_RAISE_KE_ADDRESSED(type)                                                                 \
    static inline ke_result type##_raise_to(ke_node_ctx *ctx, ke_component_id id, ke_entity node, const type *event) \
    {                                                                                                     \
        return ctx->raise_to(ctx, id, node, event, sizeof(type));                                         \
    }

/**
 * Defines, from the struct @p type of an event registered as @p event_name: `<type>_name`, the name it is registered
 * and handled under; `<type>_raise(ctx, id, event)` for a KE_BROADCAST event or `<type>_raise_to(ctx, id, node, event)` for a KE_ADDRESSED one, which raises it; and `<type>_of(cursor)`, which reads it in a handler.
 */
#define KE_EVENT_TYPE(type, event_name, form)                                                             \
    static const char type##_name[] = event_name;                                                         \
    KE_EVENT_RAISE_##form(type)                                                                           \
    static inline const type *type##_of(const ke_node_cursor *cursor)                                     \
    {                                                                                                     \
        return (const type *)cursor->event;                                                               \
    }

/** The `ke_component_desc` of the event whose struct is @p type, named as KE_EVENT_TYPE defined. */
#define KE_EVENT_DESC(type) KE_COMPONENT_UNTABLED(type, type##_name)

/** The `ke_node_handler` of the function @p function for the event whose struct is @p type. */
#define KE_HANDLER(type, function) { type##_name, (function), sizeof(type) }

/**
 * Defines, for the event named @p event_name that carries no data, `<ident>_name` and `<ident>_raise(ctx, id)`.
 */
#define KE_SIGNAL(ident, event_name)                                      \
    static const char ident##_name[] = event_name;                        \
    static inline ke_result ident##_raise(ke_node_ctx *ctx, ke_component_id id) \
    {                                                                     \
        return ctx->raise(ctx, id, NULL, 0);                              \
    }

/** The `ke_component_desc` of the event @p ident defined by KE_SIGNAL. */
#define KE_SIGNAL_DESC(ident) KE_EVENT(ident##_name)

/** The `ke_node_handler` of the function @p function for the event @p ident defined by KE_SIGNAL. */
#define KE_SIGNAL_HANDLER(ident, function) { ident##_name, (function), 0 }

/** The part of @p node registered as the id @p id, as the struct type @p type; NULL for a node without it. */
#define KE_PART(ctx, node, id, type) ((type *)(ctx)->part((ctx), (node), (id), sizeof(type)))

/** The ids of the engine parts a behaviour reaches, found once with ke_sdk_find_parts. */
typedef struct ke_sdk_parts
{
    ke_component_id node2d;
    ke_component_id rigidbody2d;
    ke_component_id kinematic_body2d;
    ke_component_id static_body2d;
    ke_component_id label;
    ke_component_id sprite2d;
    ke_component_id sound;
} ke_sdk_parts;

/**
 * Finds the id of each engine part of @p out_parts through @p types.
 * @param out_parts [out] Receives the ids.
 * @return KE_OK, or the code of the lookup that failed.
 */
static inline ke_result ke_sdk_find_parts(ke_node_types *types, ke_sdk_parts *out_parts)
{
    KE_TRY(types->find_component(types, KE_COMPONENT_NAME_TRANSFORM2D, &out_parts->node2d));
    KE_TRY(types->find_component(types, KE_COMPONENT_NAME_RIGIDBODY2D, &out_parts->rigidbody2d));
    KE_TRY(types->find_component(types, KE_COMPONENT_NAME_KINEMATIC_BODY2D, &out_parts->kinematic_body2d));
    KE_TRY(types->find_component(types, KE_COMPONENT_NAME_STATIC_BODY2D, &out_parts->static_body2d));
    KE_TRY(types->find_component(types, KE_COMPONENT_NAME_LABEL, &out_parts->label));
    KE_TRY(types->find_component(types, KE_COMPONENT_NAME_SPRITE2D, &out_parts->sprite2d));
    return types->find_component(types, KE_COMPONENT_NAME_SOUND, &out_parts->sound);
}

/**
 * Replaces the text of @p field with the text @p format writes of @p args, as the node context's set_text does.
 * @param field  [inout] A `ke_text` field of a part.
 * @param format [utf8] A printf format.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT when the format fails; the code of set_text.
 */
static inline ke_result ke_sdk_vset_textf(ke_node_ctx *ctx, ke_text *field, const char *format, va_list args)
{
    va_list sizing;
    va_copy(sizing, args);
    const int length = vsnprintf(NULL, 0, format, sizing);
    va_end(sizing);
    if (length < 0)
        return KE_RESULT_INVALID_ARGUMENT;
    char text[(size_t)length + 1];
    vsnprintf(text, sizeof text, format, args);
    return ctx->set_text(ctx, field, text);
}

/** As ke_sdk_vset_textf, with the arguments of the format following it. */
static inline ke_result ke_sdk_set_textf(ke_node_ctx *ctx, ke_text *field, const char *format, ...)
{
    va_list args;
    va_start(args, format);
    const ke_result result = ke_sdk_vset_textf(ctx, field, format, args);
    va_end(args);
    return result;
}

/**
 * Replaces the text of the label of @p label with the text @p format writes, as ke_sdk_set_textf does.
 * @param parts [borrowed] The ids found by ke_sdk_find_parts.
 * @param label The node holding the label part.
 * @param format [utf8] A printf format.
 * @return KE_OK; KE_RESULT_NOT_FOUND for a node without a label; the code of ke_sdk_vset_textf.
 */
static inline ke_result ke_sdk_label_textf(ke_node_ctx *ctx, const ke_sdk_parts *parts, ke_entity label, const char *format, ...)
{
    ke_label *part = KE_PART(ctx, label, parts->label, ke_label);
    if (!part)
        return KE_RESULT_NOT_FOUND;
    va_list args;
    va_start(args, format);
    const ke_result result = ke_sdk_vset_textf(ctx, &part->text, format, args);
    va_end(args);
    return result;
}

#endif
