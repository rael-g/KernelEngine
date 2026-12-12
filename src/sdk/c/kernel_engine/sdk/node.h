#ifndef KERNEL_ENGINE_SDK_NODE_H_
#define KERNEL_ENGINE_SDK_NODE_H_

#include <kernel_engine/framework/node_types.h>
#include <kernel_engine/render/ui/components.h>
#include <kernel_engine/sdk/field.h>

#include <stdarg.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>

/**
 * @file
 * What a C behaviour writes most: returning a failed result, counting an array, declaring an event and the
 * handler of one, and formatting text into a node.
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
 * `<type>_name`, the name handlers find it by, and `<type>_desc`, the `ke_event_desc` to register, of the
 * ke_event_form @p form.
 */
#define KE_EVENT(type, event_name, form)                                                      \
    static const char type##_name[] = event_name;                                             \
    static const ke_event_desc type##_desc = { event_name, sizeof(type), _Alignof(type), (form) }

/** The `ke_node_handler` of the function @p function for the event declared with KE_EVENT as @p type. */
#define KE_HANDLER(type, function) { type##_name, (function), sizeof(type) }

/** The bytes of stack ke_sdk_vset_textf formats into; a longer text takes a block of the heap for the call. */
#define KE_SDK_TEXT_STACK_SIZE 256

/**
 * Replaces the text of @p field with the text @p format writes of @p args, as the node context's set_text does.
 * @param field  [inout] A `ke_text` field of a part.
 * @param format [utf8] A printf format.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT when the format fails; KE_RESULT_OUT_OF_MEMORY when a long text
 *         finds no memory; the code of set_text.
 */
static inline ke_result ke_sdk_vset_textf(ke_node_ctx *ctx, ke_text *field, const char *format, va_list args)
{
    char stack[KE_SDK_TEXT_STACK_SIZE];
    va_list sizing;
    va_copy(sizing, args);
    const int length = vsnprintf(stack, sizeof stack, format, sizing);
    va_end(sizing);
    if (length < 0)
        return KE_RESULT_INVALID_ARGUMENT;
    if ((size_t)length < sizeof stack)
        return ctx->set_text(ctx, field, stack);
    char *text = malloc((size_t)length + 1);
    if (!text)
        return KE_RESULT_OUT_OF_MEMORY;
    vsnprintf(text, (size_t)length + 1, format, args);
    const ke_result result = ctx->set_text(ctx, field, text);
    free(text);
    return result;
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
 * @param label_part The id of the label part, found with the node types' find_part.
 * @param label The node holding the label part.
 * @param format [utf8] A printf format.
 * @return KE_OK; KE_RESULT_NOT_FOUND for a node without a label; the code of ke_sdk_vset_textf.
 */
static inline ke_result ke_sdk_label_textf(ke_node_ctx *ctx, ke_part_id label_part, ke_entity label, const char *format, ...)
{
    ke_label *part = ctx->part(ctx, label, label_part, sizeof *part);
    if (!part)
        return KE_RESULT_NOT_FOUND;
    va_list args;
    va_start(args, format);
    const ke_result result = ke_sdk_vset_textf(ctx, &part->text, format, args);
    va_end(args);
    return result;
}

#endif
