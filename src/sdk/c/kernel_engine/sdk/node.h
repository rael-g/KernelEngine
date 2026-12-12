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
 * What a C behaviour writes most: returning a failed result, counting an array, declaring an event and the
 * handler of one, the engine events a game handles, reaching the engine parts of a node by id, and formatting
 * text into a node.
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

/**
 * Declares the event whose data is the struct @p type, registered under the name @p event_name:
 * `<type>_name`, the name handlers find it by, and `<type>_desc`, the `ke_event_desc` to register, addressed to
 * one node or broadcast as @p is_addressed says.
 */
#define KE_EVENT(type, event_name, is_addressed)                                              \
    static const char type##_name[] = event_name;                                             \
    static const ke_event_desc type##_desc = { event_name, sizeof(type), _Alignof(type), (is_addressed) }

/** The `ke_node_handler` of the function @p function for the event declared with KE_EVENT as @p type. */
#define KE_HANDLER(type, function) { type##_name, (function), sizeof(type) }

/** What a body reads of a contact of its node: the other body, the normal and the relative velocity. */
typedef ke_collision2d ke_collision_enter2d;
/** What a body reads of a contact of its node that ended. */
typedef ke_collision2d ke_collision_exit2d;
KE_EVENT(ke_collision_enter2d, KE_PHYSICS_EVENT_COLLISION_ENTER, true);
KE_EVENT(ke_collision_exit2d, KE_PHYSICS_EVENT_COLLISION_EXIT, true);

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
    ke_label *part = ctx->part(ctx, label, parts->label, sizeof *part);
    if (!part)
        return KE_RESULT_NOT_FOUND;
    va_list args;
    va_start(args, format);
    const ke_result result = ke_sdk_vset_textf(ctx, &part->text, format, args);
    va_end(args);
    return result;
}

#endif
