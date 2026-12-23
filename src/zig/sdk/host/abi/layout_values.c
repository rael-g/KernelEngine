#include <stddef.h>
#include <kernel_engine/sdk/host.h>
#include <kernel_engine/sdk/paths.h>
#include <kernel_engine/sdk/sdk_log.h>
const unsigned long long layout_values[] = {
    sizeof(ke_sdk_host),
    offsetof(ke_sdk_host, handle),
    offsetof(ke_sdk_host, configuration),
    offsetof(ke_sdk_host, assembly),
    0,
};
