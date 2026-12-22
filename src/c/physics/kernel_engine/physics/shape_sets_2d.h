#ifndef KERNEL_ENGINE_PHYSICS_SHAPE_SETS_2D_H_
#define KERNEL_ENGINE_PHYSICS_SHAPE_SETS_2D_H_

#include <kernel_engine/physics/shape_2d.h>
#include <kernel_engine/result/result.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /**
     * The shapes the bodies of a 2D world take, made by a program under the names its nodes give. The provider of
     * `ke_physics_2d` provides it over the same world.
     */
    typedef struct ke_shape_sets_2d
    {
        void *handle;

        /**
         * Creates an immutable shape set under a name.
         * @param name [utf8] The set's name, which no other set holds.
         * @param shapes [array_of:count] The shapes of the set, copied.
         * @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null name or shapes, no shape, or a shape with a
         *         size that is not finite and positive, KE_RESULT_ALREADY_EXISTS for a name a set holds, or
         *         KE_RESULT_OUT_OF_MEMORY.
         */
        ke_result (*create)(struct ke_shape_sets_2d *self, const char *name, const ke_shape_desc_2d *shapes, uint32_t count);

        /**
         * Removes the set under a name, which is free at once. A body that was given the set keeps its shapes.
         * @param name [utf8] The set's name.
         * @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null name, or KE_RESULT_NOT_FOUND.
         */
        ke_result (*remove)(struct ke_shape_sets_2d *self, const char *name);
    } ke_shape_sets_2d;

#ifdef __cplusplus
}
#endif

#endif
