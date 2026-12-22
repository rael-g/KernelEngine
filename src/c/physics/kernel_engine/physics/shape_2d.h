#ifndef KERNEL_ENGINE_PHYSICS_SHAPE_2D_H_
#define KERNEL_ENGINE_PHYSICS_SHAPE_2D_H_

#include <kernel_engine/math/math.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /** The shapes a set holds. */
    typedef enum ke_shape_kind_2d
    {
        KE_SHAPE_KIND_2D_BOX    = 0, /**< Box, sized by half_extents. */
        KE_SHAPE_KIND_2D_CIRCLE = 1, /**< Circle, sized by radius. */
    } ke_shape_kind_2d;

    /** Opaque handle to an immutable shape set owned by a ke_physics_2d instance. 0 is reserved as "invalid". */
    typedef struct ke_shape_set_2d { uint32_t bits; } ke_shape_set_2d;
#define KE_SHAPE_SET_2D_INVALID ((ke_shape_set_2d){ 0 })

    /**
     * One shape of a set: its kind and size, where it sits against the body origin, and its
     * surface and mass.
     */
    typedef struct ke_shape_desc_2d
    {
        ke_shape_kind_2d kind;
        /** Half-width and half-height. Read for a box. */
        ke_vec2          half_extents;
        /** Read for a circle. */
        float            radius;
        /** Where the shape's center sits from the body origin. */
        ke_vec2          offset;
        /** Radians, CCW positive, about the offset center. */
        float            angle;
        /** Coulomb friction against other shapes. 0 is frictionless. */
        float            friction;
        /** Bounciness. 0 absorbs the impact, 1 returns all of it. */
        float            bounciness;
        /** Mass per unit area. Drives the body's mass and inertia. */
        float            density;
    } ke_shape_desc_2d;

#ifdef __cplusplus
}
#endif

#endif
