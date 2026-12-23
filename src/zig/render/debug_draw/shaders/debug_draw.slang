import ke;

struct VsIn {
    float3 anchor : POSITION;
    float3 offset : TEXCOORD0;
    float4 color  : COLOR0;
};

struct VsOut {
    float4 clip : SV_Position;
    [[vk::location(0)]] float4 color : COLOR0;
};

struct DebugFrame {
    float4x4 view_proj;
    float2   viewport;
    float    y_sign;
    float    pad;
};

ConstantBuffer<DebugFrame> frame;

[shader("vertex")]
VsOut vs_main(VsIn input)
{
    float4 clip;
    if (input.offset.z > 0.5) {
        float2 ndc = float2(input.anchor.x / frame.viewport.x * 2.0 - 1.0, 1.0 - input.anchor.y / frame.viewport.y * 2.0);
        clip = float4(ndc, 0.0, 1.0);
    } else {
        clip = mul(frame.view_proj, float4(input.anchor, 1.0));
    }
    clip.xy += float2(input.offset.x * 2.0 / frame.viewport.x, -input.offset.y * 2.0 / frame.viewport.y) * clip.w;
    clip.y *= frame.y_sign;
    VsOut o;
    o.clip = clip;
    o.color = input.color;
    return o;
}

[shader("fragment")]
float4 fs_main(VsOut i) : SV_Target0
{
    return float4(i.color.rgb * i.color.a, i.color.a);
}
