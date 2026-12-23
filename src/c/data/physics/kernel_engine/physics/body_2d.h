#ifndef KERNEL_ENGINE_PHYSICS_BODY_2D_H_
#define KERNEL_ENGINE_PHYSICS_BODY_2D_H_

#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /** Opaque rigid-body handle owned by a ke_physics_2d instance. 0 is reserved as "invalid". */
    typedef struct ke_body_2d { uint32_t bits; } ke_body_2d;
#define KE_BODY_2D_INVALID ((ke_body_2d){ 0 })

    typedef enum ke_body_type_2d
    {
        KE_BODY_TYPE_2D_STATIC    = 0, /**< Never moves; infinite mass. Floors, walls. */
        KE_BODY_TYPE_2D_KINEMATIC = 1, /**< Moved by code (set_position/set_velocity), unaffected by forces. */
        KE_BODY_TYPE_2D_DYNAMIC   = 2, /**< Driven by forces, collisions, gravity. */
    } ke_body_type_2d;

    /**
     * Which of the 32 collision layers a fixture occupies, and which it tests
     * against. Two fixtures touch only when each one's layer bit is set in the
     * other's mask, so a mask written on one side alone never produces a contact.
     */
    typedef struct ke_collision_filter_2d
    {
        uint32_t layer;
        uint32_t mask;
    } ke_collision_filter_2d;

#ifdef __cplusplus
}
#endif

#endif
