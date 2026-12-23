# Pipeline cache

This is a map: the parts that take part in a pipeline request and what each hands on. How the
cache works inside is on the generated page of its file.

## The parts

| part | declared as | receives | hands on |
|---|---|---|---|
| pass | a render system | its own `ke_gpu_render_pipeline_desc` | the pipeline it was answered with, to `set_pipeline` |
| service | `get_or_create_pipeline` of `ke_render_service` | the descriptor of the pass | the current pipeline of that request |
| cache | `PipelineCache` in `pipeline_cache.zig` of the service provider | the descriptor, reduced to a `PsoKey` | the fallback, then the real pipeline |
| device | `create_render_pipeline_async` and `flush_pipeline_compiles` of `ke_gpu_device` | the descriptor and a completion callback | the compiled pipeline, to the callback |
| async system | `ke_async`, handed to the device at creation | the compile operation | the worker the operation runs on |

## What ties the parts together

**A request never waits.** The first request for a descriptor returns a fallback pipeline
at once; the same request answered later returns the compiled one. A compile that fails leaves
the fallback in place.

**The cache is the policy, the device is the primitive.** The device compiles and reports
through a callback; the cache decides what is returned meanwhile, and shares one entry between
equal requests.

**Requests may come from several workers at once.** The cache is asked without a lock, and
equal requests that race end on one entry.

**Teardown follows the callback.** A completion callback writes into a cache entry, so the
service flushes the device's compiles (`flush_pipeline_compiles`) before it destroys the cache.

**Where the compile runs depends on the device.** The webgpu device compiles on the async system
it was created with, and on the calling thread when it has none or has too many compiles
outstanding; the callback has then already run when the request returns.

## What the parts agree on without a contract

- The vertex layout is part of the key by what its array holds, not by where it lives, so two
  requests with equal layouts share an entry wherever each keeps its array.
- The fallback replaces the fragment stage with a generated shader whose entry point is
  "fs_main" and which writes magenta to every colour target of the request.
