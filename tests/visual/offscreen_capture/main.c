#include <kernel_engine/result/result.h>
#include <kernel_engine/render/gpu/gpu_device.h>
#include <kernel_engine/render/gpu/gpu_commands.h>
#include <kernel_engine/render/gpu/gpu_enums.h>
#include <kernel_engine/render/gpu/gpu_render_target.h>
#include <kernel_engine/render/webgpu/gpu_device_webgpu_create.h>
#include <kernel_engine/render/texture_target/gpu_render_target_texture_create.h>

static const char triangle_vs_wgsl[] = {
#embed "triangle_vs.wgsl"
    , 0};
static const char triangle_fs_wgsl[] = {
#embed "triangle_fs.wgsl"
    , 0};

#include <stb_image_write.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { WIDTH = 256, HEIGHT = 256, BYTES_PER_TEXEL = 4 };

static void die_result(const char *what, ke_result result)
{
    fprintf(stderr, "%s failed with result code 0x%08x\n", what, (unsigned)result);
    exit(1);
}

static void die(const char *what)
{
    fprintf(stderr, "%s\n", what);
    exit(1);
}

static void check(const char *what, ke_result result)
{
    if (result != KE_OK) die_result(what, result);
}

static void render_frame(ke_gpu_device *gpu, ke_gpu_render_target *target, ke_gpu_pipeline pipeline, uint8_t *out_pixels)
{
    size_t bytes = 0;
    ke_result asked = target->read(target, out_pixels, (size_t)WIDTH * HEIGHT * BYTES_PER_TEXEL, &bytes);
    if (asked != KE_RESULT_PENDING) die_result("read request", asked);

    ke_gpu_queue q = gpu->get_default_queue(gpu);

    ke_gpu_texture_view view = { 0 };
    check("acquire", target->acquire(target, &view));

    ke_gpu_color_attachment ca = {
        .view        = view,
        .load_op     = KE_GPU_LOAD_OP_CLEAR,
        .store_op    = KE_GPU_STORE_OP_STORE,
        .clear_value = { .color = { 0.1f, 0.1f, 0.1f, 1.0f } },
    };
    ke_gpu_render_pass_desc rpp = { .color_attachments = &ca, .color_attachment_count = 1 };

    ke_gpu_command_encoder_handle enc_handle = { 0 };
    check("create_command_encoder", gpu->create_command_encoder(gpu, NULL, &enc_handle));

    ke_gpu_command_encoder *enc = enc_handle.ref;
    ke_gpu_render_pass *rp = enc->begin_render_pass(enc, &rpp);
    rp->set_pipeline(rp, pipeline);
    rp->draw(rp, 3, 1, 0, 0);
    rp->end(rp);
    ke_gpu_command_buffer_handle cmd = { 0 };
    check("command encoder finish", enc->finish(enc, &cmd));
    enc_handle.destroy(enc);
    ke_gpu_command_buffer *cmds[] = { cmd.ref };
    gpu->queue_submit(gpu, q, cmds, 1);
    cmd.destroy(cmd.ref);
    check("present", target->present(target));

    ke_result read;
    while ((read = target->read(target, out_pixels, (size_t)WIDTH * HEIGHT * BYTES_PER_TEXEL, &bytes)) == KE_RESULT_PENDING)
        gpu->queue_wait_idle(gpu, q);
    check("read", read);
}

static ke_result validation_bool(ke_settings *self, const char *key, bool *out)
{
    (void)self;
    if (strcmp(key, KE_GPU_DEVICE_SETTING_ENABLE_VALIDATION) != 0) return KE_RESULT_NOT_FOUND;
    *out = true;
    return KE_OK;
}
static ke_result validation_int(ke_settings *self, const char *key, int64_t *out) { (void)self; (void)key; (void)out; return KE_RESULT_NOT_FOUND; }
static ke_result validation_double(ke_settings *self, const char *key, double *out) { (void)self; (void)key; (void)out; return KE_RESULT_NOT_FOUND; }
static ke_result validation_string(ke_settings *self, const char *key, const char **out) { (void)self; (void)key; (void)out; return KE_RESULT_NOT_FOUND; }
static ke_result validation_keys(ke_settings *self, ke_settings_key_func each, void *ctx)
{
    (void)self;
    each(KE_GPU_DEVICE_SETTING_ENABLE_VALIDATION, ctx);
    return KE_OK;
}
static ke_result nothing_bool(ke_settings *self, const char *key, bool *out) { (void)self; (void)key; (void)out; return KE_RESULT_NOT_FOUND; }
static ke_result nothing_listed(ke_settings *self, ke_settings_key_func each, void *ctx) { (void)self; (void)each; (void)ctx; return KE_OK; }
static ke_result nothing_child(ke_settings *self, const char *name, ke_settings **out);
static ke_settings nothing = { NULL, nothing_bool, validation_int, validation_double, validation_string, nothing_listed, nothing_child, nothing_listed };
static ke_result nothing_child(ke_settings *self, const char *name, ke_settings **out) { (void)self; (void)name; *out = &nothing; return KE_OK; }
static ke_result target_int(ke_settings *self, const char *key, int64_t *out)
{
    (void)self;
    if (strcmp(key, KE_GPU_RENDER_TARGET_TEXTURE_SETTING_WIDTH) == 0) { *out = WIDTH; return KE_OK; }
    if (strcmp(key, KE_GPU_RENDER_TARGET_TEXTURE_SETTING_HEIGHT) == 0) { *out = HEIGHT; return KE_OK; }
    return KE_RESULT_NOT_FOUND;
}
static ke_result target_string(ke_settings *self, const char *key, const char **out)
{
    (void)self;
    if (strcmp(key, KE_GPU_RENDER_TARGET_TEXTURE_SETTING_FORMAT) != 0) return KE_RESULT_NOT_FOUND;
    *out = "rgba8_unorm";
    return KE_OK;
}
static ke_result target_keys(ke_settings *self, ke_settings_key_func each, void *ctx)
{
    (void)self;
    each(KE_GPU_RENDER_TARGET_TEXTURE_SETTING_WIDTH, ctx);
    each(KE_GPU_RENDER_TARGET_TEXTURE_SETTING_HEIGHT, ctx);
    each(KE_GPU_RENDER_TARGET_TEXTURE_SETTING_FORMAT, ctx);
    return KE_OK;
}
static ke_settings target_settings = { NULL, nothing_bool, target_int, validation_double, target_string, target_keys, nothing_child, nothing_listed };
static ke_settings validated = { NULL, validation_bool, validation_int, validation_double, validation_string, validation_keys, nothing_child, nothing_listed };

int main(int argc, char **argv)
{
    printf("--- c_demo_15: offscreen capture ---\n");

    ke_gpu_device_handle gpu = { 0 };
    ke_completion *gpu_ready = NULL;
    check("gpu device create", ke_gpu_device_webgpu_create(NULL, &validated, &gpu_ready, &gpu));

    ke_gpu_render_target_handle target = { 0 };
    check("render target create", ke_gpu_render_target_texture_create(gpu.ref, &target_settings, &target));

    ke_gpu_shader_module vs = { 0 };
    check("vertex shader creation", gpu.ref->create_shader_module(gpu.ref, &(ke_gpu_shader_module_desc){
        .code = triangle_vs_wgsl, .byte_size = strlen(triangle_vs_wgsl), .label = "vs_main" }, &vs));
    ke_gpu_shader_module fs = { 0 };
    check("fragment shader creation", gpu.ref->create_shader_module(gpu.ref, &(ke_gpu_shader_module_desc){
        .code = triangle_fs_wgsl, .byte_size = strlen(triangle_fs_wgsl), .label = "fs_main" }, &fs));

    ke_gpu_render_pipeline_desc pp = {
        .color_target_formats = { target.ref->format(target.ref) },
        .color_target_count = 1,
        .vertex_module = vs, .fragment_module = fs,
        .vertex_entry = "vs_main", .fragment_entry = "fs_main",
        .primitive_topology = KE_GPU_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
        .cull_mode = KE_GPU_CULL_MODE_NONE, .front_face = KE_GPU_FRONT_FACE_CCW,
        .blend_state = { .blend_enabled = 0, .src_color = KE_GPU_BLEND_FACTOR_ONE,
                         .dst_color = KE_GPU_BLEND_FACTOR_ZERO, .color_op = KE_GPU_BLEND_OP_ADD,
                         .src_alpha = KE_GPU_BLEND_FACTOR_ONE, .dst_alpha = KE_GPU_BLEND_FACTOR_ZERO,
                         .alpha_op = KE_GPU_BLEND_OP_ADD, .write_mask = 0x0F },
        .depth_stencil = { .depth_test_enabled = 0 },
    };
    ke_gpu_pipeline pipeline = { 0 };
    check("pipeline creation", gpu.ref->create_render_pipeline(gpu.ref, &pp, &pipeline));
    gpu.ref->destroy_shader_module(gpu.ref, vs);
    gpu.ref->destroy_shader_module(gpu.ref, fs);

    size_t image_bytes = (size_t)WIDTH * HEIGHT * BYTES_PER_TEXEL;
    uint8_t *first = malloc(image_bytes);
    uint8_t *second = malloc(image_bytes);
    if (!first || !second) die("out of memory");

    render_frame(gpu.ref, target.ref, pipeline, first);
    render_frame(gpu.ref, target.ref, pipeline, second);

    size_t differing = 0;
    size_t lit = 0;
    for (size_t i = 0; i < image_bytes; i += BYTES_PER_TEXEL)
    {
        if (memcmp(first + i, second + i, BYTES_PER_TEXEL) != 0) ++differing;
        if (memcmp(first + i, first, BYTES_PER_TEXEL) != 0) ++lit;
    }
    const uint8_t *center = first + ((size_t)(HEIGHT / 2) * WIDTH + WIDTH / 2) * BYTES_PER_TEXEL;
    printf("corner rgba %u %u %u %u, center rgba %u %u %u %u\n",
           first[0], first[1], first[2], first[3], center[0], center[1], center[2], center[3]);
    printf("%zu of %d texels differ from the corner (the triangle), %zu differ between the two frames\n",
           lit, WIDTH * HEIGHT, differing);

    bool written = true;
    if (argc > 1)
    {
        written = stbi_write_png(argv[1], WIDTH, HEIGHT, BYTES_PER_TEXEL, first, WIDTH * BYTES_PER_TEXEL) != 0;
        printf("%s %s\n", written ? "wrote" : "failed to write", argv[1]);
    }

    free(first);
    free(second);
    gpu.ref->destroy_pipeline(gpu.ref, pipeline);
    target.destroy(target.ref);
    gpu.destroy(gpu.ref);

    printf("--- Done ---\n");
    return differing == 0 && lit > 0 && written ? 0 : 1;
}
