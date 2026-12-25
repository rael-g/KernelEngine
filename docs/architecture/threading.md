# Threading

This is a map: the systems that own threads, who submits to them and where work lands. The contracts
are `ke_job_system` and `ke_async` under `src/c/spi/tasks/`, and `ke_completion` under
`src/c/data/tasks/`; each system has an enkiTS implementation (`src/zig/tasks/job_enki/src/job_system_enki.zig`,
`src/zig/tasks/async_enki/src/async_enki.zig`) and an inline one that runs everything on the creating thread.

## The parts

| part | declared as | receives | hands on |
|---|---|---|---|
| job system | `ke_job_system`, made by `ke_job_system_enki_create` | jobs of the frame, with dependencies | their execution on workers, as completions |
| async system | `ke_async`, made by `ke_async_enki_create` | CPU work that spans frames, which never blocks on I/O | its execution beside the frame, as completions |
| schedule | `ke_schedule` | systems with their component access | system bodies as jobs, ordered by access |
| scheduler | `ke_scheduler_create` | the job and async systems | the frame loop: it drains both and ticks the schedules |
| io | `ke_io_std_create` | reads of files | each request run on a thread of its own pool, as a completion |
| audio device | `ke_audio_device`, made by `ke_audio_device_miniaudio_create` | one source, the mixer | the call for its next samples, on the platform's thread |
| ecs | `ke_ecs_flecs_create` | nothing from either system | single-threaded storage |

**Four parts own the threads, and no thread is named.** The host creates the job system, the async
system, the io and the audio device, and hands each consumer the one it uses. The first three start their
threads from a ceiling their settings fix, the device has at most one, and no other provider starts any. Only the job system is sized to the cores: the async
system defaults to a quarter of them, and the io's threads (`std.Io.Threaded`, two by default) spend
their time blocked in the system. No
contract or provider defines a "sim" or a "render" thread.

**A completion is waited on only where it may be.** `ke_completion.wait` blocks on the thread that
created the system it came from, and inside a job for a completion of that job system; anywhere else
it answers `KE_RESULT_NOT_SUPPORTED` at once, and the completion is passed as a dependency instead.
`poll` answers from any thread.

**Work given to a system always tells its end.** The body of a job or an operation is called exactly once,
with a status that says whether to do the work or only to give back its data; a `parallel_for` calls `after`
once. It holds for work that ran, was cancelled, or still waited when its system was destroyed, and does not
depend on when the completion is released. An instance that gives work using its own state cancels it and
waits for it before it is destroyed.

**A read during a frame does not wait.** A system body runs on a job worker, where an io request
cannot be waited on. The readers a frame reaches (shaders, scene files, fonts, images, sounds) keep
their request in flight with the `pending_reads` package (`src/zig/io/pending_reads/`) and answer
`KE_RESULT_PENDING` until a later call collects it; a read during assembly, on the host, waits.

**The ecs asks for no threads.** `ke_ecs_flecs_create` initializes flecs with `ecs_init` and never
sets a thread count. Structural changes a body makes are recorded into `ke_ecs_commands` and applied
by the schedule after the bodies that could see them.

**Nothing is pinned.** No contract names a worker for a job or a system; an order between two
systems is a component they both access. State that is not a component is named by a component no
entity carries, such as the tag the render frame answers from `frame_cid`.

**The audio is mixed on the device's thread.** A platform's audio output calls for its samples on a thread
of its own, and `ke_audio_device` hands that call to the mixer's fill callback, which never waits. Every
slot of `ke_audio_mixer` is called by the game. The `none` device has no thread: a system pulls the
samples of each frame's `dt`.

**The window is not on a worker.** The host polls the window's events on the thread that created
it, before each tick of the scheduler.

**There is no lock to take.** Providers use no mutex, condition variable or thread of their own;
ordering between producers and consumers is component access and completions.
