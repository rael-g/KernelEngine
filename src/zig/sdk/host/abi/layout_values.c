#include <stddef.h>
#include <karnix/sdk/host.h>
#include <karnix/sdk/paths.h>
#include <karnix/sdk/sdk_log.h>
const unsigned long long layout_values[] = {
    sizeof(ke_sdk_host),
    offsetof(ke_sdk_host, handle),
    offsetof(ke_sdk_host, configuration),
    offsetof(ke_sdk_host, assembly),
    0,
};
