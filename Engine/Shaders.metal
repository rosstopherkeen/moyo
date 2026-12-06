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
    float showClock;    // 1 shows the Analog Clock's hands, 0 hides them
    float pad1;
};

// Mirrored in PatternEngine.swift: four stops, .rgb colour and .a threshold.
struct RampUniforms {
    float4 stop[4];
    float gain;     // inverted ramp only: V is multiplied by this
    float pad[3];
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
// Analog Clock. The hands and the hub are walls (U = 1, V = 0); feed and kill
// shift from the open-space preset (feed, kill) to the calmer one (feed2,
// kill2) near them. Hand lengths match ClockFace in MoyoKit.
// ---------------------------------------------------------------------------

static float distanceToSegment(float2 a, float2 b, float2 p) {
    float2 pa = p - a, ba = b - a;
    float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0f, 1.0f);
    return length(pa - ba * h);
}

kernel void analogKernel(texture2d<float, access::read>  src [[texture(0)]],
                         texture2d<float, access::write> dst [[texture(1)]],
                         constant StepUniforms&          u   [[buffer(0)]],
                         uint2                           gid [[thread_position_in_grid]]) {
    const uint W = src.get_width(), H = src.get_height();
    if (gid.x >= W || gid.y >= H) return;
    // Centred, measured in the shorter side, y up.
    float minSide = min(float(W), float(H));
    float2 p = float2((float(gid.x) - float(W) * 0.5f) / minSide, (float(H) * 0.5f - float(gid.y)) / minSide);

    float2 c = float2(0);
    float hd = distanceToSegment(c, float2(cos(u.hourAngle), sin(u.hourAngle)) * 0.20f, p);
    float md = distanceToSegment(c, float2(cos(u.minuteAngle), sin(u.minuteAngle)) * 0.30f, p);
    float sd = distanceToSegment(c, float2(cos(u.secondAngle), sin(u.secondAngle)) * 0.38f, p);
    float rd = length(p);

    // 0 inside a hand or the hub, 1 in open space.
    float open = smoothstep(0.040f, 0.042f, hd);
    open = min(smoothstep(0.029f, 0.0292f, md), open);
    open = min(smoothstep(0.020f, 0.022f, sd), open);
    open = min(smoothstep(0.060f, 0.062f, rd), open);
    if (u.showClock > 0.5f && open < 0.5f) {
        dst.write(float4(1, 0, 0, 0), gid);
        return;
    }
    // A softer, wider zone around each element for the chemistry.
    float near = smoothstep(0.03f, 0.05f, hd);
    near = min(smoothstep(0.03f, 0.05f, md), near);
    near = min(smoothstep(0.03f, 0.05f, sd), near);
    near = min(smoothstep(0.03f, 0.05f, rd), near);
    if (u.showClock < 0.5f) near = 1.0f;   // clock hidden: open-space chemistry everywhere
    float feed = mix(u.feed2, u.feed, near);
    float kill = mix(u.kill2, u.kill, near);

    float2 uv = src.read(gid).rg;
    dst.write(float4(react(uv, laplacianWide(src, gid, W, H), feed, kill, u), 0, 0), gid);
}

// ---------------------------------------------------------------------------
// Tiled Waves. Feed and kill sweep radially from the centre preset (feed,
// kill) to the edge preset (feed2, kill2) and drift slowly in time.
// ---------------------------------------------------------------------------

kernel void tiledKernel(texture2d<float, access::read>  src [[texture(0)]],
                        texture2d<float, access::write> dst [[texture(1)]],
                        constant StepUniforms&          u   [[buffer(0)]],
                        uint2                           gid [[thread_position_in_grid]]) {
    const uint W = src.get_width(), H = src.get_height();
    if (gid.x >= W || gid.y >= H) return;
    float2 p = float2(gid) / float2(W, H);
    float edge = clamp(length(p - 0.5f) * 2.0f, 0.0f, 1.0f);
    float feed = mix(u.feed, u.feed2, edge) + cos(u.time * 0.5f) * u.driftFeed;
    float kill = mix(u.kill, u.kill2, edge) + sin(u.time * 0.5f) * u.driftKill;
    float2 uv = src.read(gid).rg;
    dst.write(float4(react(uv, laplacianWide(src, gid, W, H), feed, kill, u), 0, 0), gid);
}

// ---------------------------------------------------------------------------
// Cellular Membrane. Holes, with feed drifting only down and kill only up
// (driftFeed, driftKill), and a phase that varies across the screen so
// neighbouring regions sit at different points of the cycle. Mirrors
// CellularDrift in MoyoKit.
// ---------------------------------------------------------------------------

kernel void cellularKernel(texture2d<float, access::read>  src [[texture(0)]],
                           texture2d<float, access::write> dst [[texture(1)]],
                           constant StepUniforms&          u   [[buffer(0)]],
                           uint2                           gid [[thread_position_in_grid]]) {
    const uint W = src.get_width(), H = src.get_height();
    if (gid.x >= W || gid.y >= H) return;
    float2 p = float2(gid) / float2(W, H);
    float phase = u.time * 0.5f + (p.x + p.y * 0.7f) * 3.0f;
    float feed = u.feed - (0.5f + 0.5f * cos(phase)) * u.driftFeed;
    float kill = u.kill + (0.5f + 0.5f * sin(phase)) * u.driftKill;
    float2 uv = src.read(gid).rg;
    dst.write(float4(react(uv, laplacianWide(src, gid, W, H), feed, kill, u), 0, 0), gid);
}

// ---------------------------------------------------------------------------
// Reaction Waves: two layers on the four-neighbour stencil (the wide one is
// too diffusive for low-feed presets). Layer A (layer 0) runs feed and kill.
// Layer B (layer 1) reads layer A's V from `other` and moves between Chaos
// (feed, kill) and Waves (feed2, kill2). Mirrors ReactionWaves in MoyoKit.
// ---------------------------------------------------------------------------

static float2 laplacian4(texture2d<float, access::read> tex, uint2 gid, uint W, uint H) {
    int x = int(gid.x), y = int(gid.y);
    float2 s = tex.read(clampCoord(x - 1, y, W, H)).rg + tex.read(clampCoord(x + 1, y, W, H)).rg
             + tex.read(clampCoord(x, y - 1, W, H)).rg + tex.read(clampCoord(x, y + 1, W, H)).rg;
    return s - tex.read(gid).rg * 4.0f;
}

kernel void wavesKernel(texture2d<float, access::read>  src   [[texture(0)]],
                        texture2d<float, access::write> dst   [[texture(1)]],
                        texture2d<float, access::read>  other [[texture(2)]],
                        constant StepUniforms&          u     [[buffer(0)]],
                        uint2                           gid   [[thread_position_in_grid]]) {
    const uint W = src.get_width(), H = src.get_height();
    if (gid.x >= W || gid.y >= H) return;
    float feed = u.feed, kill = u.kill;
    if (u.layer > 0.5f) {
        float pull = smoothstep(0.3f, 0.2f, other.read(gid).g);
        feed = mix(u.feed, u.feed2, pull);
        kill = mix(u.kill, u.kill2, pull);
    }
    float2 uv = src.read(gid).rg;
    dst.write(float4(react(uv, laplacian4(src, gid, W, H), feed, kill, u), 0, 0), gid);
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

// The same ramp with its colours swapped end for end and the thresholds left
// in place, so it runs dark to bright: structures bright, background dark.
// V is scaled first, so the structures reach the bright end of any palette.
// A palette keeps its hue (Blue reads black, dark blue, blue, light blue).
fragment float4 invertedRampFragment(VertexOut in [[stage_in]],
                                     texture2d<float> field [[texture(0)]],
                                     constant RampUniforms& ramp [[buffer(0)]],
                                     sampler smp [[sampler(0)]]) {
    // Scaled so the structures' peak (gain = top threshold / peak V) reaches the bright end.
    float v = field.sample(smp, in.texCoord).g * ramp.gain;
    return float4(rampColor(v, float4(ramp.stop[3].rgb, ramp.stop[0].a), float4(ramp.stop[2].rgb, ramp.stop[1].a),
                               float4(ramp.stop[1].rgb, ramp.stop[2].a), float4(ramp.stop[0].rgb, ramp.stop[3].a)), 1);
}

// Reaction Waves: layer B sampled at three scales and stacked, then the ramp.
fragment float4 wavesFragment(VertexOut in [[stage_in]],
                              texture2d<float> layerB [[texture(0)]],
                              constant RampUniforms& ramp [[buffer(0)]],
                              sampler smp [[sampler(0)]]) {
    float2 uv = in.texCoord;
    float s1 = smoothstep(0.05f, 0.25f, layerB.sample(smp, uv * 0.5f).g);
    float s2 = smoothstep(0.05f, 0.25f, layerB.sample(smp, uv * 0.9f).g);
    float s3 = smoothstep(0.05f, 0.25f, layerB.sample(smp, uv * 1.3f).g);
    s1 = s1 * s1 * s1;
    float v = mix(0.0f, mix(0.0f, (1.0f - s3) * 0.2f + 0.8f, 1.0f - s2) * 0.5f + 0.5f, 1.0f - s1);
    return float4(rampColor(v, ramp.stop[0], ramp.stop[1], ramp.stop[2], ramp.stop[3]), 1);
}
