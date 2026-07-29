#include <metal_stdlib>
using namespace metal;

// ---------------------------------------------------------------------------
// Shared uniform structs (mirrored in Swift)
// ---------------------------------------------------------------------------

struct AnalogUniforms {
    float screenWidth;
    float screenHeight;
    float delta;
    float hoursAngle;    // -h/12 * 2π + π/2
    float minutesAngle;  // -m/60 * 2π + π/2
    float secondsAngle;  // -s/60 * 2π + π/2 (continuous sub-second)
    float2 brush;
};

struct GsUniforms {
    float screenWidth;
    float screenHeight;
    float delta;
    float feed;
    float kill;
    float2 brush;       // UV [0,1]; x < -5 = full reset; x > 0 = seed; else no-op
};

// Tiled / cellular / waves themes share a simpler uniform
struct ThemeUniforms {
    float time;         // seconds since launch
    float delta;        // timestep
    float frame;        // frame counter (for init detection)
    float seed;         // per-run random, decorrelates the initial pattern
};

// Cheap 2D hash for per-cell jitter in the seeding patterns.
static float hash21(float2 p)
{
    p  = fract(p * float2(123.34f, 456.21f));
    p += dot(p, p + 45.32f);
    return fract(p.x * p.y);
}

// Shared initial condition for the theme kernels: a lattice of blobs whose
// phase, per-cell radius and per-cell presence all depend on the run seed, so
// no two launches start from the same field.
static float seededLattice(uint2 gid, uint W, uint H, float scale, float seed)
{
    float2 uv   = float2(gid) / float2(W, H) * scale + seed * 7.13f;
    float2 cell = floor(uv);
    float  h    = hash21(cell + seed);
    // Only a few gaps, and never a small blob. V = 0 is an absorbing state, so a
    // sparsely seeded region simply dies and can never restart — with 22% of
    // cells dropped and radii from 0.16, the centre of the tiled theme (whose
    // feed/kill sit near the edge of viability) burned out into a permanent hole.
    if (h < 0.08f) return 0.0f;
    float  r    = mix(0.22f, 0.32f, hash21(cell * 1.7f + seed));
    float2 p    = fract(uv);
    return smoothstep(r, r - 0.10f, length(p - 0.5f));
}

struct DisplayUniforms {
    float4 color1;      // .rgb = colour, .a = threshold
    float4 color2;
    float4 color3;
    float4 color4;
};

// ---------------------------------------------------------------------------
// Vertex / fragment output
// ---------------------------------------------------------------------------

struct VertexOut {
    float4 position [[position]];
    float2 texCoord;
};
// Clamp helper (Metal doesn't support lambdas)
static uint2 clampCoord(int x, int y, uint W, uint H) {
    return uint2(uint(clamp(x, 0, int(W)-1)), uint(clamp(y, 0, int(H)-1)));
}

// 5×5 anisotropic Laplacian from gist (wider stencil than simple 4-neighbour)
static float2 laplacian5(texture2d<float, access::read> tex,
                          uint2 gid, uint W, uint H)
{
    int x = int(gid.x), y = int(gid.y);

    float2 sum = float2(0);
    // Row y-2
    sum += tex.read(clampCoord(x,   y-2, W, H)).rg * 0.25f;
    // Row y-1
    sum += tex.read(clampCoord(x-1, y-1, W, H)).rg * 0.25f;
    sum += tex.read(clampCoord(x,   y-1, W, H)).rg * 0.50f;
    sum += tex.read(clampCoord(x+1, y-1, W, H)).rg * 0.25f;
    // Row y (excluding centre)
    sum += tex.read(clampCoord(x-2, y,   W, H)).rg * 0.25f;
    sum += tex.read(clampCoord(x-1, y,   W, H)).rg * 0.50f;
    sum += tex.read(clampCoord(x+1, y,   W, H)).rg * 0.50f;
    sum += tex.read(clampCoord(x+2, y,   W, H)).rg * 0.25f;
    // Row y+1
    sum += tex.read(clampCoord(x-1, y+1, W, H)).rg * 0.25f;
    sum += tex.read(clampCoord(x,   y+1, W, H)).rg * 0.50f;
    sum += tex.read(clampCoord(x+1, y+1, W, H)).rg * 0.25f;
    // Row y+2
    sum += tex.read(clampCoord(x,   y+2, W, H)).rg * 0.25f;
    // Centre weight = -4
    sum -= tex.read(gid).rg * 4.0f;
    return sum;
}


// ---------------------------------------------------------------------------
// Gray-Scott compute kernel
// ---------------------------------------------------------------------------
// Faithful port of gsFragmentShader from _codepen_reference/index.html.
// Texture R = u (activator), G = v (inhibitor).
// maskTex R channel: 1 = clock-letter wall, 0 = free.

kernel void gsKernel(
    texture2d<float, access::read>  src      [[texture(0)]],
    texture2d<float, access::write> dst      [[texture(1)]],
    texture2d<float, access::read>  maskTex  [[texture(2)]],
    constant GsUniforms&            u        [[buffer(0)]],
    uint2                           gid      [[thread_position_in_grid]])
{
    const uint W = src.get_width();
    const uint H = src.get_height();
    if (gid.x >= W || gid.y >= H) return;

    // --- Clock-letter wall ---------------------------------------------------
    if (maskTex.read(gid).r > 0.5f) {
        dst.write(float4(1.0f, 0.0f, 0.0f, 1.0f), gid);
        return;
    }

    // --- Initialisation / reset trigger (brush.x < -5) ----------------------
    if (u.brush.x < -5.0f) {
        dst.write(float4(1.0f, 0.0f, 0.0f, 1.0f), gid);
        return;
    }

    float2 uv = src.read(gid).rg;

    // --- Laplacian -----------------------------------------------------------
    // The wide 5x5 stencil the analog clock uses, rather than the reference's
    // 4-neighbour one. It lengthens the pattern wavelength, which turns the
    // dots-and-holes field into the flowing labyrinth the analog template has.
    float2 lapl = laplacian5(src, gid, W, H);

    // --- Gray-Scott reaction equations (constants from reference) ------------
    // Same chemistry as the analog clock's open space — the "Default" preset
    // (f 0.037, k 0.060), which forms the clean flowing labyrinth. The stored
    // feed/kill are "Chaos and holes" (0.034 / 0.056) and give a scattered
    // dots-and-blobs field instead; they are not exposed in the UI anyway.
    const float feed = 0.037f;
    const float kill = 0.060f;

    float du = 0.2097f * lapl.r - uv.r * uv.g * uv.g + feed * (1.0f - uv.r);
    float dv = 0.105f  * lapl.g + uv.r * uv.g * uv.g - (feed + kill) * uv.g;

    float2 result = clamp(uv + u.delta * float2(du, dv), 0.0f, 1.0f);

    // --- Brush / mouse seed (brush.x > 0) ------------------------------------
    // vUv in [0,1] with Y flipped so gid.y=0 → vUv.y=1 (matches GLSL bottom-left UV)
    if (u.brush.x > 0.0f) {
        float2 vUv   = float2(float(gid.x) / float(W), 1.0f - float(gid.y) / float(H));
        float2 texel = float2(1.0f / u.screenWidth, 1.0f / u.screenHeight);
        float2 diff  = (vUv - u.brush) / texel;
        if (dot(diff, diff) < 5.0f) {
            result.g = 0.9f;
        }
    }

    dst.write(float4(result.r, result.g, 0.0f, 1.0f), gid);
}

// ---------------------------------------------------------------------------
// Display vertex shader — fullscreen triangle
// ---------------------------------------------------------------------------

vertex VertexOut vertexShader(uint vertexID [[vertex_id]])
{
    // One oversized triangle covers the entire NDC clip space.
    const float2 positions[3] = {
        float2(-1.0f, -1.0f),
        float2( 3.0f, -1.0f),
        float2(-1.0f,  3.0f)
    };

    VertexOut out;
    out.position = float4(positions[vertexID], 0.0f, 1.0f);
    // UV: map NDC [-1,1] → [0,1], flip Y for Metal texture top-left origin
    out.texCoord = (positions[vertexID] + 1.0f) * 0.5f;
    out.texCoord.y = 1.0f - out.texCoord.y;
    return out;
}

// ---------------------------------------------------------------------------
// Display fragment shader — 4-stop colour gradient on G channel
// ---------------------------------------------------------------------------
// Port of screenFragmentShader. Uses sequential (non-exclusive) if-statements
// so later matching conditions overwrite earlier ones — exact GLSL semantics.

static float3 rampColor(float value, float4 c1, float4 c2, float4 c3, float4 c4)
{
    // Local alias so the ramp body below reads the same as the original port.
    DisplayUniforms du; du.color1 = c1; du.color2 = c2; du.color3 = c3; du.color4 = c4;

    float a;
    float3 col = du.color1.rgb; // fallback

    if (value <= du.color1.a)
        col = du.color1.rgb;

    if (value > du.color1.a && value <= du.color2.a) {
        a   = (value - du.color1.a) / (du.color2.a - du.color1.a);
        col = mix(du.color1.rgb, du.color2.rgb, a);
    }

    if (value > du.color2.a && value <= du.color3.a) {
        a   = (value - du.color2.a) / (du.color3.a - du.color2.a);
        col = mix(du.color2.rgb, du.color3.rgb, a);
    }

    if (value > du.color3.a && value <= du.color4.a) {
        a   = (value - du.color3.a) / (du.color4.a - du.color3.a);
        col = mix(du.color3.rgb, du.color4.rgb, a);
    }

    if (value > du.color4.a)
        col = du.color4.rgb;

    return col;
}

fragment float4 fragmentShader(
    VertexOut                in         [[stage_in]],
    texture2d<float>         tSource    [[texture(0)]],
    constant DisplayUniforms& du        [[buffer(0)]],
    sampler                  texSampler [[sampler(0)]])
{
    float value = tSource.sample(texSampler, in.texCoord).g;
    return float4(rampColor(value, du.color1, du.color2, du.color3, du.color4), 1.0f);
}

// ---------------------------------------------------------------------------
// Inverted display — same ramp, mirrored field
// ---------------------------------------------------------------------------
// Reversing the stop colours instead would look right only for a palette of four
// distinct colours. With the default palette (white plus three blacks) it
// collapses to a single hard step at the last threshold, and since the field's V
// lives almost entirely inside the first stop's range the whole frame lands on
// one side of it. Mirroring the value about the ramp's span keeps every stop in
// play: background V≈0 maps to the top of the ramp, structures to the bottom.

fragment float4 invertedFragmentShader(
    VertexOut                in         [[stage_in]],
    texture2d<float>         tSource    [[texture(0)]],
    constant DisplayUniforms& du        [[buffer(0)]],
    sampler                  texSampler [[sampler(0)]])
{
    // Stop colours swapped end-for-end, thresholds left where they are, so the
    // ramp runs dark→bright instead of bright→dark. The palette is otherwise
    // untouched, so a Macintosh preset keeps its hue: Macintosh Blue reads as
    // black → dark blue → blue → light blue.
    float value = tSource.sample(texSampler, in.texCoord).g;
    return float4(rampColor(value,
                            float4(du.color4.rgb, du.color1.a),
                            float4(du.color3.rgb, du.color2.a),
                            float4(du.color2.rgb, du.color3.a),
                            float4(du.color1.rgb, du.color4.a)), 1.0f);
}

// ---------------------------------------------------------------------------
// Analog clock helpers — port of the clock() / df_line() functions from gist
// ---------------------------------------------------------------------------

static float df_line(float2 a, float2 b, float2 p)
{
    float2 pa = p - a;
    float2 ba = b - a;
    float  h  = clamp(dot(pa, ba) / dot(ba, ba), 0.0f, 1.0f);
    return length(pa - ba * h);
}

// Returns float2(clockField, feedField)
// clockField: 0 = inside clock geometry, 1 = outside (same semantics as gist)
// feedField:  smooth proximity gradient used to vary feed/kill rates
static float2 analogClockFields(float2 uv,
                                 float  hoursAngle,
                                 float  minutesAngle,
                                 float  secondsAngle)
{
    float2 c = float2(0.0f, 0.0f);
    float2 h = float2(cos(hoursAngle)   * 0.20f, sin(hoursAngle)   * 0.20f);
    float2 m = float2(cos(minutesAngle) * 0.30f, sin(minutesAngle) * 0.30f);
    float2 s = float2(cos(secondsAngle) * 0.38f, sin(secondsAngle) * 0.38f);

    float h_df = df_line(c, h, uv);
    float m_df = df_line(c, m, uv);
    float s_df = df_line(c, s, uv);
    float r_df = length(uv);             // distance from clock centre

    // Hard field: smooth edge of each hand + outer circle
    float field = smoothstep(0.040f, 0.042f, h_df);
    field = min(smoothstep(0.029f, 0.0292f, m_df), field);
    field = min(smoothstep(0.020f, 0.022f,  s_df), field);
    field = min(smoothstep(0.060f, 0.062f,  r_df), field);

    // Soft feed-rate field: wider gradient around each element
    float feedField = smoothstep(0.03f, 0.05f, h_df);
    feedField = min(smoothstep(0.03f, 0.05f, m_df), feedField);
    feedField = min(smoothstep(0.03f, 0.05f, s_df), feedField);
    feedField = min(smoothstep(0.03f, 0.05f, r_df), feedField);

    return float2(field, feedField);
}


// ---------------------------------------------------------------------------
// Analog clock Gray-Scott compute kernel
// ---------------------------------------------------------------------------
// Single centred analog clock whose elements modulate feed/kill spatially.
// Port of mainImage() from the gist (rosstopherkeen/52e3253e2b4f2492c8430ce30540b340).

kernel void gsAnalogKernel(
    texture2d<float, access::read>  src  [[texture(0)]],
    texture2d<float, access::write> dst  [[texture(1)]],
    constant AnalogUniforms&        u    [[buffer(0)]],
    uint2                           gid  [[thread_position_in_grid]])
{
    const uint W = src.get_width();
    const uint H = src.get_height();
    if (gid.x >= W || gid.y >= H) return;

    // --- Reset / init trigger ------------------------------------------------
    if (u.brush.x < -5.0f) {
        dst.write(float4(1.0f, 0.0f, 0.0f, 1.0f), gid);
        return;
    }

    // --- Centred UV (same normalisation as gist) -----------------------------
    // gid.y=0 is top in Metal; flip Y so maths matches GLSL bottom-left origin.
    float minDim = min(float(W), float(H));
    float2 uv = float2(
        (float(gid.x) - float(W) * 0.5f) / minDim,
        (float(H) * 0.5f - float(gid.y)) / minDim   // flip Y
    );

    // --- Analog clock fields -------------------------------------------------
    float2 fields    = analogClockFields(uv, u.hoursAngle, u.minutesAngle, u.secondsAngle);
    float  clockField = fields.x;   // 0 = clock body, 1 = open space
    float  feedField  = fields.y;   // smooth proximity gradient

    // Hard wall: reset clock-body pixels to background state every iteration
    if (clockField < 0.5f) {
        dst.write(float4(1.0f, 0.0f, 0.0f, 1.0f), gid);
        return;
    }

    // --- Spatially varying GS parameters ------------------------------------
    // Canonical Gray-Scott presets (pmneila.github.io/jsexp/grayscott):
    // open space uses "Default" (f 0.037, k 0.06); close to the hands the
    // chemistry shifts towards "Moving spots" (f 0.014, k 0.054) so the clock
    // reads as a distinct zone.
    //
    // Diffusion is the reference pair 0.2097 / 0.105. The previous values
    // (up to 0.178 for A, combined with delta * 1.875) violated the explicit
    // Euler stability bound delta * d * 4 < 1 and the field diverged to NaN.
    const float2 D = float2(0.2097f, 0.105f);

    float feed = mix(0.014f, 0.037f, clockField);
    float kill = mix(0.054f, 0.060f, clockField);

    // --- 5×5 Laplacian -------------------------------------------------------
    float2 lap  = laplacian5(src, gid, W, H);
    float2 rdv  = src.read(gid).rg;

    float du = D.x * lap.r - rdv.r * rdv.g * rdv.g + feed * (1.0f - rdv.r);
    float dv = D.y * lap.g + rdv.r * rdv.g * rdv.g - (feed + kill) * rdv.g;

    // Clamp like every other kernel here — without it a single unstable frame
    // poisons the whole field permanently.
    float2 result = clamp(rdv + u.delta * float2(du, dv), 0.0f, 1.0f);

    // --- Brush seed ----------------------------------------------------------
    if (u.brush.x > 0.0f) {
        // brush is [0,1] AppKit UV (origin bottom-left); convert to centred UV
        float2 brushC = float2(
            (u.brush.x - 0.5f) * float(W) / minDim,
             (u.brush.y - 0.5f) * float(H) / minDim
        );
        float2 texel = float2(1.0f / float(W), 1.0f / float(H));
        float2 diff  = (uv - brushC) / texel;
        if (dot(diff, diff) < 5.0f) result.g = 0.9f;
    }

    dst.write(float4(result.r, result.g, 0.0f, 1.0f), gid);
}

// ---------------------------------------------------------------------------
// 25-tap Laplacian — shared by the three theme kernels below
// Kernel from gists 0b28d652 / 79c15609 / 3638e09d / 7e4984f6:
//   0    0   .25   0    0
//   0   .25  .50  .25   0
//  .25  .50 -4.0  .50  .25
//   0   .25  .50  .25   0
//   0    0   .25   0    0
// ---------------------------------------------------------------------------

static uint2 clamp2(int x, int y, uint W, uint H) {
    return uint2(uint(clamp(x, 0, int(W)-1)), uint(clamp(y, 0, int(H)-1)));
}

static float2 laplacian25(texture2d<float, access::read> tex, uint2 gid, uint W, uint H)
{
    int x = int(gid.x), y = int(gid.y);
    float2 s = float2(0.0f);
    // weight 0.25
    s += tex.read(clamp2(x-2, y,   W,H)).rg * 0.25f;
    s += tex.read(clamp2(x+2, y,   W,H)).rg * 0.25f;
    s += tex.read(clamp2(x,   y-2, W,H)).rg * 0.25f;
    s += tex.read(clamp2(x,   y+2, W,H)).rg * 0.25f;
    s += tex.read(clamp2(x-1, y-1, W,H)).rg * 0.25f;
    s += tex.read(clamp2(x+1, y-1, W,H)).rg * 0.25f;
    s += tex.read(clamp2(x-1, y+1, W,H)).rg * 0.25f;
    s += tex.read(clamp2(x+1, y+1, W,H)).rg * 0.25f;
    // weight 0.50
    s += tex.read(clamp2(x-1, y,   W,H)).rg * 0.50f;
    s += tex.read(clamp2(x+1, y,   W,H)).rg * 0.50f;
    s += tex.read(clamp2(x,   y-1, W,H)).rg * 0.50f;
    s += tex.read(clamp2(x,   y+1, W,H)).rg * 0.50f;
    // centre
    s -= tex.read(gid).rg * 4.0f;
    return s;
}

// ---------------------------------------------------------------------------
// Theme — Tiled Waves  (gists 0b28d652 / 79c15609)
// Spatially + temporally modulated feed/kill. Tiled circular-gradient init.
// ---------------------------------------------------------------------------

kernel void gsTiledKernel(
    texture2d<float, access::read>  src [[texture(0)]],
    texture2d<float, access::write> dst [[texture(1)]],
    constant ThemeUniforms&         u   [[buffer(0)]],
    uint2                           gid [[thread_position_in_grid]])
{
    const uint W = src.get_width();
    const uint H = src.get_height();
    if (gid.x >= W || gid.y >= H) return;

    if (u.frame < 3.0f) {
        float shade = seededLattice(gid, W, H, 5.0f, u.seed);
        dst.write(float4(1.0f - shade, shade, 0.0f, 1.0f), gid);
        return;
    }

    float2 p   = float2(gid) / float2(W, H);
    float2 rdv = src.read(gid).rg;
    float2 lap = laplacian25(src, gid, W, H);

    // Sweep radially between two canonical presets (pmneila): "Holes"
    // (f 0.039, k 0.058) at the centre out to "Mazes" (f 0.029, k 0.057) at the
    // edge, drifting slowly in time so the lattice keeps reorganising.
    float mix1 = clamp(length(p - 0.5f) * 2.0f, 0.0f, 1.0f);
    float feed = mix(0.039f, 0.029f, mix1) + cos(u.time * 0.5f) * 0.003f;
    float kill = mix(0.058f, 0.057f, mix1) + sin(u.time * 0.5f) * 0.002f;
    const float2 D = float2(0.2097f, 0.105f);

    float xyy = rdv.x * rdv.y * rdv.y;
    float2 result = clamp(rdv + u.delta * float2(
        D.x * lap.x - xyy + feed * (1.0f - rdv.x),
        D.y * lap.y + xyy - (feed + kill) * rdv.y), 0.0f, 1.0f);
    dst.write(float4(result.r, result.g, 0.0f, 1.0f), gid);
}

// ---------------------------------------------------------------------------
// Theme — Cellular Membrane  (gist 3638e09d)
// f=0.0545  k=0.062  dAB=(0.15, 0.040)
// ---------------------------------------------------------------------------

kernel void gsCellularKernel(
    texture2d<float, access::read>  src [[texture(0)]],
    texture2d<float, access::write> dst [[texture(1)]],
    constant ThemeUniforms&         u   [[buffer(0)]],
    uint2                           gid [[thread_position_in_grid]])
{
    const uint W = src.get_width();
    const uint H = src.get_height();
    if (gid.x >= W || gid.y >= H) return;

    if (u.frame < 3.0f) {
        // Grown from the centre rather than tiled: one blob, slightly off-centre
        // and slightly resized per run, that the reaction expands outwards from.
        float2 c   = float2(0.5f) + (float2(hash21(float2(u.seed, 1.0f)),
                                            hash21(float2(2.0f, u.seed))) - 0.5f) * 0.10f;
        float2 p   = float2(gid) / float2(W, H) - c;
        p.x *= float(W) / float(H);                 // keep the seed circular
        float  rad = mix(0.035f, 0.055f, hash21(float2(u.seed, u.seed)));
        float shade = smoothstep(rad, rad * 0.6f, length(p));
        dst.write(float4(1.0f - shade, shade, 0.0f, 1.0f), gid);
        return;
    }

    // "Holes" preset (pmneila) — closed cell-like domains, with the reference
    // diffusion pair rather than the ad-hoc 0.15 / 0.040.
    //
    // feed/kill drift slowly so the lattice never settles. Unlike Tiled Waves,
    // this theme's parameters are spatially uniform, so a global drift moves the
    // entire field out of the viable band together and it floods to solid. The
    // phase therefore varies across the frame as well as in time: neighbouring
    // regions sit at different points in the cycle, cells keep splitting and
    // merging, and the field as a whole stays stable. Amplitude is a third of
    // the tiled theme's for the same reason.
    float2 pn    = float2(gid) / float2(W, H);
    float  phase = u.time * 0.5f + (pn.x + pn.y * 0.7f) * 3.0f;
    // One-sided: feed only ever moves down from the preset and kill only up.
    // A symmetric swing floods the field — raising feed or lowering kill pushes
    // it past the point where V fills everywhere, and that state is stable, so it
    // never comes back. Drifting only towards the sparser side keeps it churning.
    float f = 0.039f - (0.5f + 0.5f * cos(phase)) * 0.0020f;
    float k = 0.058f + (0.5f + 0.5f * sin(phase)) * 0.0015f;
    const float2 D = float2(0.2097f, 0.105f);

    float2 rdv = src.read(gid).rg;
    float2 lap = laplacian25(src, gid, W, H);

    float xyy = rdv.x * rdv.y * rdv.y;
    float2 result = clamp(rdv + u.delta * float2(
        D.x * lap.x - xyy + f * (1.0f - rdv.x),
        D.y * lap.y + xyy - (f + k) * rdv.y), 0.0f, 1.0f);
    dst.write(float4(result.r, result.g, 0.0f, 1.0f), gid);
}

// ---------------------------------------------------------------------------
// 4-neighbour Laplacian — the exact stencil pmneila's reference uses:
//     (uv0 + uv1 + uv2 + uv3 - 4.0*uv)
// The 25-tap stencil above has a much wider support and is correspondingly more
// diffusive, which narrows the viable (feed, kill) region. Low-feed presets such
// as "Waves" (f 0.014) do not survive it, so kernels running those use this.
// ---------------------------------------------------------------------------
static float2 laplacian4(texture2d<float, access::read> tex,
                          uint2 gid, uint W, uint H)
{
    int x = int(gid.x), y = int(gid.y);
    float2 sum = tex.read(clampCoord(x-1, y,   W, H)).rg
               + tex.read(clampCoord(x+1, y,   W, H)).rg
               + tex.read(clampCoord(x,   y-1, W, H)).rg
               + tex.read(clampCoord(x,   y+1, W, H)).rg;
    return sum - tex.read(gid).rg * 4.0f;
}

// ---------------------------------------------------------------------------
// Theme — Reaction Waves  (gist 7e4984f6) — two-layer kernel
// step=1: layer A  step=2: layer B (reads layer A's output via texture 2)
// ---------------------------------------------------------------------------

struct WavesUniforms {
    float time;
    float delta;
    float frame;
    float seed;
    int   step;
};

kernel void gsWavesKernel(
    texture2d<float, access::read>  src   [[texture(0)]],
    texture2d<float, access::write> dst   [[texture(1)]],
    texture2d<float, access::read>  other [[texture(2)]],
    constant WavesUniforms&         u     [[buffer(0)]],
    uint2                           gid   [[thread_position_in_grid]])
{
    const uint W = src.get_width();
    const uint H = src.get_height();
    if (gid.x >= W || gid.y >= H) return;

    int initFrames = (u.step == 1) ? 100 : 10;
    if (u.frame < float(initFrames)) {
        // Rotate the lattice by a per-run angle before tiling. Offsetting alone
        // only shifts a periodic pattern's phase — the rows stayed horizontal and
        // in the same place every launch. Rotating changes the actual geometry,
        // and a varying scale changes the band spacing too.
        float  ang = hash21(float2(u.seed, 11.0f)) * 6.2831853f;
        float  cs  = cos(ang), sn = sin(ang);
        float2 q   = float2(gid) / float2(W, H) - 0.5f;
        q.x *= float(W) / float(H);
        q   = float2(q.x * cs - q.y * sn, q.x * sn + q.y * cs);

        float  scale = mix(2.4f, 3.6f, hash21(float2(19.0f, u.seed)));
        float2 uv2 = q * scale + u.seed * 5.31f;
        float2 ids = floor(uv2);
        uv2.x += 0.5f * ids.y;
        // Layer B's feed/kill are modulated by layer A's V: inside one of A's
        // cells kill rises to 0.0819, which no reaction survives. Both layers
        // otherwise use the identical tiling, so B's seed lands entirely in its
        // own lethal zone and the layer dies for good. Stagger B half a cell so
        // its seed sits in A's gaps instead.
        if (u.step == 2) uv2 += 0.5f;
        float2 cell = floor(uv2);
        uv2 = fract(uv2);
        // Jitter each cell's radius off the run seed so the two layers still
        // interleave but the field differs from launch to launch.
        float r = mix(0.17f, 0.28f, hash21(cell + u.seed + float(u.step)));
        float shade = smoothstep(r, r - 0.10f, length(uv2 - 0.5f));
        dst.write(float4(1.0f - shade, shade, 0.0f, 1.0f), gid);
        return;
    }

    float2 rdv = src.read(gid).rg;
    float2 lap = laplacian4(src, gid, W, H);

    float feed, kill;
    float2 dAB;

    if (u.step == 1) {
        // Layer A is the modulator, so it has to persist. "Mazes" (f 0.029,
        // k 0.057) sustains structure indefinitely from this tiled seed;
        // "Waves" (f 0.014) does not — that preset expects the reference's
        // small centre brush, not V over a fifth of the field, and collapses.
        feed = 0.029f;  kill = 0.057f;
        dAB  = float2(0.2097f, 0.105f);
    } else {
        // Modulate by layer A's V channel
        uint2 sc = uint2(clamp(int(gid.x), 0, int(W)-1),
                         clamp(int(gid.y), 0, int(H)-1));
        // Layer A modulates layer B between "Chaos" (f 0.026, k 0.051) and
        // "Waves" (f 0.014, k 0.045). Both are viable presets — the previous
        // kill of 0.0819 was outside the region where any reaction survives,
        // so wherever A was strong, B was simply extinguished.
        float shade1 = smoothstep(0.3f, 0.2f, other.read(sc).g);
        feed = mix(0.026f, 0.014f, shade1);
        kill = mix(0.051f, 0.045f, shade1);
        dAB  = float2(0.2097f, 0.105f);
    }

    float xyy = rdv.x * rdv.y * rdv.y;
    float2 result = clamp(rdv + u.delta * float2(
        dAB.x * lap.x - xyy + feed * (1.0f - rdv.x),
        dAB.y * lap.y + xyy - (feed + kill) * rdv.y), 0.0f, 1.0f);
    dst.write(float4(result.r, result.g, 0.0f, 1.0f), gid);
}

// ---------------------------------------------------------------------------
// Reaction Waves display — blends both layers with triple smoothstep
// ---------------------------------------------------------------------------

fragment float4 wavesFragmentShader(
    VertexOut                 in         [[stage_in]],
    texture2d<float>          tA         [[texture(0)]],
    texture2d<float>          tB         [[texture(1)]],
    constant DisplayUniforms& du         [[buffer(0)]],
    sampler                   texSampler [[sampler(0)]])
{
    float2 uv = in.texCoord;
    float s1 = smoothstep(0.05f, 0.25f, tB.sample(texSampler, uv * 0.5f).g);
    float s2 = smoothstep(0.05f, 0.25f, tB.sample(texSampler, uv * 0.9f).g);
    float s3 = smoothstep(0.05f, 0.25f, tB.sample(texSampler, uv * 1.3f).g);
    s1 = s1 * s1 * s1;
    float value = mix(0.0f,
                   mix(0.0f,
                     mix(0.0f, 1.0f, 1.0f - s3) * 0.2f + 0.8f,
                   1.0f - s2) * 0.5f + 0.5f,
                 1.0f - s1);

    float a;
    float3 col = du.color1.rgb;
    if (value <= du.color1.a) col = du.color1.rgb;
    if (value > du.color1.a && value <= du.color2.a) {
        a = (value - du.color1.a) / (du.color2.a - du.color1.a);
        col = mix(du.color1.rgb, du.color2.rgb, a);
    }
    if (value > du.color2.a && value <= du.color3.a) {
        a = (value - du.color2.a) / (du.color3.a - du.color2.a);
        col = mix(du.color2.rgb, du.color3.rgb, a);
    }
    if (value > du.color3.a && value <= du.color4.a) {
        a = (value - du.color3.a) / (du.color4.a - du.color3.a);
        col = mix(du.color3.rgb, du.color4.rgb, a);
    }
    if (value > du.color4.a) col = du.color4.rgb;
    return float4(col, 1.0f);
}
