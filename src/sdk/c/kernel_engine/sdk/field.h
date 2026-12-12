#ifndef KERNEL_ENGINE_SDK_FIELD_H_
#define KERNEL_ENGINE_SDK_FIELD_H_

#include <kernel_engine/ecs/component_field.h>
#include <kernel_engine/framework/node_types.h>
#include <kernel_engine/math/math.h>

#include <stddef.h>
#include <stdint.h>

/**
 * @file
 * Entries of a field table derived from the struct itself: the member's name, offset, size and variant type,
 * with no default, so a scene writes the member by name; and the fields of a node type from its struct type.
 */

/** @cond */
#define KE_FIELD_KIND_bool KE_VARIANT_BOOL
#define KE_FIELD_KIND_int32_t KE_VARIANT_INT
#define KE_FIELD_KIND_uint32_t KE_VARIANT_INT
#define KE_FIELD_KIND_float KE_VARIANT_FLOAT
#define KE_FIELD_KIND_ke_name KE_VARIANT_NAME
#define KE_FIELD_KIND_ke_text KE_VARIANT_TEXT
#define KE_FIELD_KIND_ke_node_ref KE_VARIANT_NODE
#define KE_FIELD_KIND_ke_vec2 KE_VARIANT_VEC2
#define KE_FIELD_KIND_ke_vec3 KE_VARIANT_VEC3
#define KE_FIELD_KIND_ke_vec4 KE_VARIANT_VEC4
#define KE_FIELD_KIND_ke_quat KE_VARIANT_QUAT
#define KE_FIELD_KIND_ke_action_ref KE_VARIANT_NAME
#define KE_FIELD_KIND(type) KE_FIELD_KIND_##type
/** @endcond */

/**
 * The ke_component_field entry of @p member, declared as the type @p type, of the struct type @p struct_type.
 * The type is one of bool, int32_t, uint32_t, float, ke_name, ke_text, ke_node_ref, ke_vec2, ke_vec3,
 * ke_vec4, ke_quat or ke_action_ref (written as the action's name); any other does not compile.
 */
#define KE_FIELD(struct_type, type, member)                                                   \
    { #member, KE_FIELD_KIND(type), (uint32_t)offsetof(struct_type, member),                  \
      (uint32_t)sizeof(((struct_type *)0)->member), { KE_VARIANT_NULL, { 0 } }, NULL, 0 }

/** Inside a ke_node_type_desc, the fields of the node: the size and alignment of the struct @p type and its table `<type>_fields`. */
#define KE_NODE_FIELDS(type) \
    .fields_size = sizeof(type), .fields_alignment = _Alignof(type), .fields = type##_fields

/**
 * Declares a component once. A list is a macro taking the struct and four entry macros,
 * `#define LIST(S, F, FA, P, PA)`, and expanding to one entry per member, each carrying the struct:
 * `F(S, type, member)` a member a scene file may set, `FA(S, type, member, count)` an array of them,
 * `P(S, type, member)` and `PA(S, type, member, count)` state no file sets.
 */

/** Defines the struct @p name with every member of @p list, in order. */
#define KE_STRUCT(name, list)                                                         \
    typedef struct name                                                               \
    {                                                                                 \
        list(name, KE_STRUCT_MEMBER, KE_STRUCT_ARRAY, KE_STRUCT_MEMBER, KE_STRUCT_ARRAY) \
    } name

/**
 * Defines the `ke_component_field` table `<name>_fields` of the struct @p name from the `F` and
 * `FA` entries of @p list, ending with a zeroed entry; the `P` and `PA` entries are not in it.
 */
#define KE_FIELD_TABLE(name, list)                                                    \
    static const ke_component_field name##_fields[] = {                               \
        list(name, KE_TABLE_ENTRY, KE_TABLE_ENTRY_ARRAY, KE_TABLE_SKIP, KE_TABLE_SKIP_ARRAY) \
        { 0 }                                                                         \
    }

/** @cond */
#define KE_STRUCT_MEMBER(S, type, member) type member;
#define KE_STRUCT_ARRAY(S, type, member, count) type member[count];
#define KE_TABLE_ENTRY(S, type, member) KE_FIELD(S, type, member),
#define KE_TABLE_ENTRY_ARRAY(S, type, member, count) KE_FIELD(S, type, member),
#define KE_TABLE_SKIP(S, type, member)
#define KE_TABLE_SKIP_ARRAY(S, type, member, count)
/** @endcond */

#endif
