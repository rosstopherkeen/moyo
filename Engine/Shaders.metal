#include <metal_stdlib>
using namespace metal;

// Moyo's Gray-Scott kernels and the display pass. Field textures are rg32Float:
// R = U (substrate), G = V (reactant). Every kernel clamps U and V to 0...1
// after each step: without it one unstable step poisons the field for good.
// The numbers come from MoyoKit (Chemistry, Recipe) through StepUniforms.

// Mirrored in PatternEngine.swift. Sixteen floats, so the layout is the same on both sides.
struct StepUniforms {
    float delta;
    float time;
    float feed;
    float kill;
    float feed2;
    float kill2;
    float driftFeed;
    float driftKill;
    float hourAngle;
    float minuteAngle;
    float secondAngle;
    float diffusionU;
    float diffusionV;
    float layer;
    float pad0;
    float pad1;
};

// Mirrored in PatternEngine.swift: four stops, .rgb colour and .a threshold.
struct RampUniforms {
    float4 stop[4];
};

static uint2 clampCoord(int x, int y, uint W, uint H) {
    return uint2(uint(clamp(x, 0, int(W) - 1)), uint(clamp(y, 0, int(H) - 1)));
}

// The wide 5×5 stencil (centre -4, edge neighbours 0.5, the ring around 0.25).
// It lengthens the pattern's wavelength, which turns dots into flowing labyrinths.
static float2 laplacianWide(texture2d<float, access::read> tex, uint2 gid, uint W, uint H) {
    int x = int(gid.x), y = int(gid.y);
    float2 s = float2(0);
    s += tex.read(clampCoord(x - 2, y, W, H)).rg * 0.25f;
    s += tex.read(clampCoord(x + 2, y, W, H)).rg * 0.25f;
    s += tex.read(clampCoord(x, y - 2, W, H)).rg * 0.25f;
    s += tex.read(clampCoord(x, y + 2, W, H)).rg * 0.25f;
    s += tex.read(clampCoord(x - 1, y - 1, W, H)).rg * 0.25f;
    s += tex.read(clampCoord(x + 1, y - 1, W, H)).rg * 0.25f;
    s += tex.read(clampCoord(x - 1, y + 1, W, H)).rg * 0.25f;
    s += tex.read(clampCoord(x + 1, y + 1, W, H)).rg * 0.25f;
    s += tex.read(clampCoord(x - 1, y, W, H)).rg * 0.50f;
    s += tex.read(clampCoord(x + 1, y, W, H)).rg * 0.50f;
    s += tex.read(clampCoord(x, y - 1, W, H)).rg * 0.50f;
    s += tex.read(clampCoord(x, y + 1, W, H)).rg * 0.50f;
    s -= tex.read(gid).rg * 4.0f;
    return s;
}

// One Gray-Scott step with the given feed and kill, clamped.
static float2 react(float2 uv, float2 lap, float feed, float kill, constant StepUniforms& u) {
    float uvv = uv.r * uv.g * uv.g;
    float du = u.diffusionU * lap.r - uvv + feed * (1.0f - uv.r);
    float dv = u.diffusionV * lap.g + uvv - (feed + kill) * uv.g;
    return clamp(uv + u.delta * float2(du, dv), 0.0f, 1.0f);
}

// Digital Clock. maskTex R > 0.5 marks a wall (a pixel of the clock digits):
// it is held at U = 1, V = 0 every step, so the pattern flows around it.
kernel void digitalKernel(texture2d<float, access::read>  src  [[texture(0)]],
                          texture2d<float, access::write> dst  [[texture(1)]],
                          texture2d<float, access::read>  mask [[texture(2)]],
                          constant StepUniforms&          u    [[buffer(0)]],
                          uint2                           gid  [[thread_position_in_grid]]) {
    const uint W = src.get_width(), H = src.get_height();
    if (gid.x >= W || gid.y >= H) return;
    if (mask.read(gid).r > 0.5f) {
        dst.write(float4(1, 0, 0, 0), gid);
        return;
    }
    float2 uv = src.read(gid).rg;
    float2 result = react(uv, laplacianWide(src, gid, W, H), u.feed, u.kill, u);
    dst.write(float4(result, 0, 0), gid);
}

// ---------------------------------------------------------------------------
// Display: one oversized triangle covers the screen; V goes through the ramp.
// ---------------------------------------------------------------------------

struct VertexOut {
    float4 position [[position]];
    float2 texCoord;
};

vertex VertexOut vertexShader(uint vid [[vertex_id]]) {
    const float2 positions[3] = { float2(-1, -1), float2(3, -1), float2(-1, 3) };
    VertexOut out;
    out.position = float4(positions[vid], 0, 1);
    out.texCoord = (positions[vid] + 1.0f) * 0.5f;
    out.texCoord.y = 1.0f - out.texCoord.y;   // texture origin is top-left
    return out;
}

// Below the first threshold the first colour, above the last the last, linear between.
static float3 rampColor(float value, float4 c0, float4 c1, float4 c2, float4 c3) {
    if (value <= c0.a) return c0.rgb;
    if (value <= c1.a) return mix(c0.rgb, c1.rgb, (value - c0.a) / (c1.a - c0.a));
    if (value <= c2.a) return mix(c1.rgb, c2.rgb, (value - c1.a) / (c2.a - c1.a));
    if (value <= c3.a) return mix(c2.rgb, c3.rgb, (value - c2.a) / (c3.a - c2.a));
    return c3.rgb;
}

fragment float4 rampFragment(VertexOut in [[stage_in]],
                             texture2d<float> field [[texture(0)]],
                             constant RampUniforms& ramp [[buffer(0)]],
                             sampler smp [[sampler(0)]]) {
    float v = field.sample(smp, in.texCoord).g;
    return float4(rampColor(v, ramp.stop[0], ramp.stop[1], ramp.stop[2], ramp.stop[3]), 1);
}
