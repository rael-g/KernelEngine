#ifndef KERNEL_ENGINE_SDK_HOST_H_
#define KERNEL_ENGINE_SDK_HOST_H_

#include <kernel_engine/assembly/assembly.h>
#include <kernel_engine/common/export.h>
#include <kernel_engine/configuration/configuration.h>
#include <kernel_engine/result/result.h>

#ifdef __cplusplus
extern "C"
{
#endif

#ifndef KE_SDK_API
#  ifdef KE_SDK_EXPORT
#    define KE_SDK_API KE_EXPORT
#  else
#    define KE_SDK_API KE_IMPORT
#  endif
#endif

/** A project opened to be assembled and run. A program sets the configuration and fills the assembly between
 * ke_sdk_host_open and the call that makes the instances. */
typedef struct ke_sdk_host
{
    void             *handle;
    /** [borrowed] The values of the project file; valid until ke_sdk_host_close. */
    ke_configuration *configuration;
    /** [borrowed] The assembly the program composes; valid until ke_sdk_host_close. */
    ke_assembly      *assembly;
} ke_sdk_host;

/**
 * Opens the project directory @p project beside the executable: a file system rooted there, its `Project` loaded
 * into a configuration, the shader directory beside the executable and the project's default font set where the
 * binder, the service and the labels read them, and an assembly with the file system as the external
 * `file_system`.
 * @param project [utf8] The project directory's path relative to the executable's directory.
 * @param out_host [out] Receives the host; left zeroed on failure, with nothing left made.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null argument; KE_RESULT_NOT_FOUND when the executable's
 *         directory is unknown; KE_RESULT_OUT_OF_MEMORY; or the code of the step that failed.
 */
KE_SDK_API ke_result ke_sdk_host_open(const char *project, ke_sdk_host *out_host);

/**
 * Adds the table `[composition]` of the project file of @p host to its assembly, when there is a file. It is the
 * program's last composition, after the templates and the instances it added in code, so what it names wins.
 * @param host [borrowed] The host ke_sdk_host_open filled.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null or closed @p host; or the code the file was refused with.
 */
KE_SDK_API ke_result ke_sdk_project_compose(const ke_sdk_host *host);

/**
 * Resolves the composition of @p host and creates every instance, each once those it waits on are ready. The
 * assembly logs each reason the composition cannot be assembled.
 * @param host [borrowed] The host ke_sdk_host_open filled.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null or closed @p host; or the code of the step that failed.
 */
KE_SDK_API ke_result ke_sdk_host_start(const ke_sdk_host *host);

/**
 * Runs the instance `runner` of @p host until it ends, after ke_sdk_host_start.
 * @param host [borrowed] The host ke_sdk_host_start started.
 * @return KE_OK; KE_RESULT_INVALID_ARGUMENT for a null or closed @p host; KE_RESULT_NOT_FOUND when no `runner` is
 *         made; or the code the runner ended with.
 */
KE_SDK_API ke_result ke_sdk_host_run(const ke_sdk_host *host);

/**
 * Destroys what ke_sdk_host_open made, the last made first, and zeroes @p host. A null or zeroed host is left as it is.
 * @param host [inout] The host ke_sdk_host_open filled.
 */
KE_SDK_API void ke_sdk_host_close(ke_sdk_host *host);

#ifdef __cplusplus
}
#endif

#endif
