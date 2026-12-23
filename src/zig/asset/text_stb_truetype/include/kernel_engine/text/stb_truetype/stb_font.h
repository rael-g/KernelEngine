#ifndef KERNEL_ENGINE_TEXT_STB_TRUETYPE_STB_FONT_H_
#define KERNEL_ENGINE_TEXT_STB_TRUETYPE_STB_FONT_H_

#include <kernel_engine/io/io.h>
#include <kernel_engine/asset/font.h>
#include <kernel_engine/common/export.h>

#ifndef KE_TEXT_STB_TRUETYPE_API
#  ifdef KE_TEXT_STB_TRUETYPE_EXPORT
#    define KE_TEXT_STB_TRUETYPE_API KE_EXPORT
#  else
#    define KE_TEXT_STB_TRUETYPE_API KE_IMPORT
#  endif
#endif

#ifdef __cplusplus
extern "C" {
#endif

/**
 * @brief Creates a ke_font_loader that reads font files through @p io. Callable from any
 *        thread (CPU only).
 * @param io [borrowed] The io it reads through; borrowed for the lifetime of the loader.
 * @param out_loader [out] Receives the loader; left zeroed on failure.
 * @return KE_OK, KE_RESULT_INVALID_ARGUMENT for a null @p io or @p out_loader, or
 *         KE_RESULT_OUT_OF_MEMORY.
 */
KE_TEXT_STB_TRUETYPE_API ke_result ke_font_loader_stb_create(ke_io *io, ke_font_loader_handle *out_loader);

#ifdef __cplusplus
}
#endif

#endif
