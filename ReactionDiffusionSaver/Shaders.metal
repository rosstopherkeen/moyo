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

    // --- Clamped-edge neighbour fetch (replicates ClampToEdge) ---------------
    uint2 L = uint2(gid.x == 0u   ? 0u   : gid.x - 1u, gid.y);
    uint2 R = uint2(gid.x == W-1u ? W-1u : gid.x + 1u, gid.y);
    uint2 D = uint2(gid.x, gid.y == 0u   ? 0u   : gid.y - 1u);
    uint2 Up = uint2(gid.x, gid.y == H-1u ? H-1u : gid.y + 1u);

    float2 uv  = src.read(gid).rg;
    float2 uv0 = src.read(L).rg;
    float2 uv1 = src.read(R).rg;
    float2 uv2 = src.read(D).rg;
    float2 uv3 = src.read(Up).rg;

    // --- Laplacian (5-point stencil, exact match to GLSL) --------------------
    float2 lapl = uv0 + uv1 + uv2 + uv3 - 4.0f * uv;

    // --- Gray-Scott reaction equations (constants from reference) ------------
    float du = 0.2097f * lapl.r - uv.r * uv.g * uv.g + u.feed * (1.0f - uv.r);
    float dv = 0.105f  * lapl.g + uv.r * uv.g * uv.g - (u.feed + u.kill) * uv.g;

    float2 result = uv + u.delta * float2(du, dv);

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

fragment float4 fragmentShader(
    VertexOut                in         [[stage_in]],
    texture2d<float>         tSource    [[texture(0)]],
    constant DisplayUniforms& du        [[buffer(0)]],
    sampler                  texSampler [[sampler(0)]])
{
    float value = tSource.sample(texSampler, in.texCoord).g;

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

    return float4(col, 1.0f);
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

    // --- Spatially varying GS parameters (from gist) ------------------------
    // Inside clock elements → different chemistry that creates distinguishable zones
    float feed = 0.035867f;
    float kill = 0.059995f;
    float dA   = 0.222685f * 0.8f;
    float dB   = 0.079951f * 0.8f;

    feed = mix(0.013499f, feed, clockField);
    kill = mix(0.059995f, kill, clockField);
    dA   = mix(0.308685f * 0.5f, dA, clockField);
    dB   = mix(0.125205f * 0.5f, dB, clockField);

    // --- 5×5 Laplacian -------------------------------------------------------
    float2 lap  = laplacian5(src, gid, W, H);
    float2 rdv  = src.read(gid).rg;

    float du = dA * lap.r - rdv.r * rdv.g * rdv.g + feed * (1.0f - rdv.r);
    float dv = dB * lap.g + rdv.r * rdv.g * rdv.g - (feed + kill) * rdv.g;

    float2 result = rdv + u.delta * float2(du, dv);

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
