#ifndef KERNEL_ENGINE_CONFIGURATION_CONFIGURATION_H_
#define KERNEL_ENGINE_CONFIGURATION_CONFIGURATION_H_

#include <kernel_engine/result/result.h>
#include <kernel_engine/configuration/settings.h>
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C"
{
#endif

    /** Receives one child section of the section being listed.
     * @param name [borrowed,utf8] The child's own name, without its parent's; valid only during the call.
     * @param ctx [context] Opaque context forwarded from the call that listed. */
    typedef void (*ke_configuration_child_func)(const char *name, void *ctx);

    /** [interface] A typed (section, key) to value store, holding what a part is created with. */
    typedef struct ke_configuration
    {
        void *handle;

        /// The integer stored under @p section and @p key.
        /// @param section [utf8] The section.
        /// @param key [utf8] The key in it.
        /// @param fallback What is returned when the key holds no integer.
        int64_t (*get_int)(struct ke_configuration *self, const char *section, const char *key, int64_t fallback);
        /// As get_int, for a double.
        /// @param section [utf8] The section.
        /// @param key [utf8] The key in it.
        /// @param fallback What is returned when the key holds no double.
        double (*get_double)(struct ke_configuration *self, const char *section, const char *key, double fallback);
        /// As get_int, for a boolean.
        /// @param section [utf8] The section.
        /// @param key [utf8] The key in it.
        /// @param fallback What is returned when the key holds no boolean.
        bool (*get_bool)(struct ke_configuration *self, const char *section, const char *key, bool fallback);
        /// Returned pointer is owned by the store and valid until the same key is
        /// overwritten or the store is destroyed. Copy it if you need to retain.
        /// @param section [utf8] The section.
        /// @param key [utf8] The key in it.
        /// @param fallback [utf8,optional] What is returned when the key holds no string.
        /// @return [utf8,borrowed] The stored string, or @p fallback.
        const char *(*get_string)(struct ke_configuration *self, const char *section, const char *key, const char *fallback);

        /// Stores @p value under @p section and @p key, replacing what the key held. Returns KE_RESULT_INVALID_ARGUMENT for a null section or key and
        /// KE_RESULT_OUT_OF_MEMORY when the entry cannot be stored; the store is then unchanged.
        /// @param section [utf8] The section.
        /// @param key [utf8] The key in it.
        ke_result (*set_int)(struct ke_configuration *self, const char *section, const char *key, int64_t value);
        /// As set_int, for a double.
        /// @param section [utf8] The section.
        /// @param key [utf8] The key in it.
        ke_result (*set_double)(struct ke_configuration *self, const char *section, const char *key, double value);
        /// As set_int, for a boolean.
        /// @param section [utf8] The section.
        /// @param key [utf8] The key in it.
        ke_result (*set_bool)(struct ke_configuration *self, const char *section, const char *key, bool value);
        /// As set_int, for a string, copied; a null value is also an invalid argument.
        /// @param section [utf8] The section.
        /// @param key [utf8] The key in it.
        /// @param value [utf8] The string to store.
        ke_result (*set_string)(struct ke_configuration *self, const char *section, const char *key, const char *value);

        /// The keys directly in @p section as the settings a part is created with. Each read looks
        /// the store up at the time it is made; keys of sections under @p section are not included.
        /// @param section [borrowed,utf8] The section; one that holds nothing gives empty settings.
        /// @param out_settings [out] Receives the settings, borrowed for the lifetime of the store.
        /// @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null argument, or KE_RESULT_OUT_OF_MEMORY.
        ke_result (*section)(struct ke_configuration *self, const char *section, ke_settings **out_settings);

        /// Lists the sections directly under @p section, once each, in the order their first key
        /// was stored. A section is under another when its name is the other's followed by a dot
        /// and one more name; it is listed when it or any section under it holds a key.
        /// @param section [borrowed,utf8] The parent; "" lists the top-level sections.
        /// @param each [closure:ctx] Called once per child section.
        /// @return KE_OK, or KE_RESULT_INVALID_ARGUMENT for a null section or callback.
        ke_result (*for_each_child)(struct ke_configuration *self, const char *section,
                                    ke_configuration_child_func each, void *ctx);

    } ke_configuration;

    /// [owner]
    typedef struct ke_configuration_handle
    {
        ke_configuration *ref;
        void (*destroy)(ke_configuration *self);
    } ke_configuration_handle;

#ifdef __cplusplus
}
#endif

#endif
