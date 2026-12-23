#ifndef KERNEL_ENGINE_FRAMEWORK_ASSET_RESOLVER_CREATE_H_
#define KERNEL_ENGINE_FRAMEWORK_ASSET_RESOLVER_CREATE_H_

#include <kernel_engine/asset/asset_resolver.h>
#include <kernel_engine/asset/image_loader.h>
#include <kernel_engine/io/io.h>
#include <kernel_engine/asset/font.h>
#include <kernel_engine/result/result.h>
#include <kernel_engine/common/export.h>

#ifdef __cplusplus
extern "C"
{
#endif

    #ifndef KE_FRAMEWORK_API
    #  ifdef KE_FRAMEWORK_EXPORT
    #    define KE_FRAMEWORK_API KE_EXPORT
    #  else
    #    define KE_FRAMEWORK_API KE_IMPORT
    #  endif
    #endif

    /// Allocates a new resolver. Both loader pointers may be NULL — the
    /// corresponding resolve_* slot then returns KE_RESULT_INVALID_ARGUMENT.
    /// The resolver does NOT take ownership of either loader.
    /// A path that begins with res:// names what follows the prefix, resolved by @p io against the
    /// root of its file system; any other path is passed on as written.
    /// @param image_loader [borrowed,optional] NULL refuses every texture.
    /// @param font_loader [borrowed,optional] NULL refuses every font.
    /// @param io [borrowed] What every file the resolver opens is read through; must outlive the
    ///        resolver.
    /// @param out_resolver [out] Receives the resolver; left zeroed on failure.
    /// @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null @p io or @p out_resolver, or
    ///         KE_RESULT_OUT_OF_MEMORY.
    KE_FRAMEWORK_API ke_result ke_asset_resolver_create(
        ke_image_loader          *image_loader,
        ke_font_loader           *font_loader,
        ke_io                    *io,
        ke_asset_resolver_handle *out_resolver);

#ifdef __cplusplus
}
#endif

#endif
