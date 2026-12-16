//
//  PostShader.swift
//  whiteout Idle
//
//  Metal source of the post-process chain, compiled at runtime by PostFX.
//  Keeping it out of a .metal file means the app builds with any Xcode, with
//  or without the Metal toolchain component installed.
//
//    1. prefilter   fog by depth + signed circle of confusion
//    2. gather      depth of field / tilt-shift blur
//    3. bloom       dual-filter down/up chain
//    4. composite   bloom add, exposure, soft shoulder, grade, vignette, dither
//
//  All colours are linear HDR. The target is written in the format the view
//  hands us; `misc.y` asks for an sRGB encode when that format is not float.
//

enum PostShader {
    static let source = #"""
    #include <metal_stdlib>
    using namespace metal;

    struct PostParams {
        float4x4 projection;
        float4 texel;      // xy = 1 / full size, zw = full size
        float4 dof;        // x = focus distance (m), y = far range (m), z = max blur (px), w = near range (m)
        float4 tilt;       // x = band centre (uv y), y = band half width, z = falloff, w = strength
        float4 fog;        // x = start, y = end, z = power, w = amount on sky
        float4 fogColor;   // rgb linear
        float4 bloom;      // x = threshold, y = knee, z = strength, w = unused
        float4 grade;      // x = exposure, y = saturation, z = contrast, w = vignette
        float4 misc;       // x = time, y = encode sRGB (0/1), z = debug view, w = unused
    };

    static inline float linearDistance(float depth, float4x4 p) {
        return p[3][2] / (depth + p[2][2]);
    }

    static inline float3 softShoulder(float3 c) {
        // Linear below 0.72, then a smooth roll-off to 1.0: palette colours stay
        // true while fire and windows never clip to flat white.
        const float a = 0.72;
        float3 over = max(c - a, 0.0);
        return min(c, float3(a)) + (1.0 - a) * tanh(over / (1.0 - a));
    }

    static inline float3 encodeSRGB(float3 c) {
        c = saturate(c);
        return select(1.055 * pow(c, float3(1.0 / 2.4)) - 0.055, c * 12.92, c <= 0.0031308);
    }

    // 1. Fog + CoC ---------------------------------------------------------------

    kernel void post_prefilter(texture2d<half, access::read> color [[texture(0)]],
                               depth2d<float, access::read> depth [[texture(1)]],
                               texture2d<half, access::write> out [[texture(2)]],
                               constant PostParams &p [[buffer(0)]],
                               uint2 gid [[thread_position_in_grid]]) {
        if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
        float3 c = float3(color.read(gid).rgb);
        float d = depth.read(gid);
        bool sky = d <= 1e-7 || d >= 1.0 - 1e-7;
        float dist = sky ? 1e5 : linearDistance(d, p.projection);
        // Some hosts hand the post chain a depth texture that cannot be read
        // (the simulator's depth-stencil format). Anything nearer than the
        // camera's near plane is such a value: then skip fog and defocus.
        bool hasDepth = dist > 0.45;

        float fog = hasDepth ? pow(saturate((dist - p.fog.x) / max(p.fog.y - p.fog.x, 1e-3)), p.fog.z) : 0.0;
        fog = sky ? p.fog.w : fog;
        c = mix(c, p.fogColor.rgb, fog);

        float coc = (sky || !hasDepth) ? 0.0 : (dist - p.dof.x) / (dist > p.dof.x ? p.dof.y : p.dof.w);
        float2 uv = (float2(gid) + 0.5) * p.texel.xy;
        float t = (abs(uv.y - p.tilt.x) - p.tilt.y) / max(p.tilt.z, 1e-3);
        float tilt = saturate(t) * p.tilt.w * (uv.y < p.tilt.x ? -1.0 : 1.0);
        coc = clamp(coc + tilt, -1.0, 1.0);

        if (p.misc.z > 0.5 && p.misc.z < 1.5) { c = float3(saturate(dist / 120.0)); coc = 0.0; }
        if (p.misc.z > 1.5 && p.misc.z < 2.5) { c = float3(abs(coc), coc > 0.0 ? 0.2 : 0.0, coc < 0.0 ? 0.2 : 0.0); }
        // Raw depth: 3 as grey, 4 split into three decimal bands.
        if (p.misc.z > 2.5 && p.misc.z < 3.5) { c = float3(d); coc = 0.0; }
        if (p.misc.z > 3.5 && p.misc.z < 4.5) { c = float3(fract(d * 100.0), fract(d * 10000.0), fract(d * 1e6)); coc = 0.0; }
        out.write(half4(half3(c), half(coc)), gid);
    }

    // 2. Depth of field / tilt-shift ---------------------------------------------

    kernel void post_gather(texture2d<half, access::read> src [[texture(0)]],
                            texture2d<half, access::write> out [[texture(1)]],
                            constant PostParams &p [[buffer(0)]],
                            uint2 gid [[thread_position_in_grid]]) {
        if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
        float4 center = float4(src.read(gid));
        float radius = abs(center.a) * p.dof.z;
        float3 acc = center.rgb;
        float wsum = 1.0;
        if (radius > 0.6) {
            const int taps = 20;
            float2 maxSize = float2(src.get_width() - 1, src.get_height() - 1);
            for (int i = 0; i < taps; ++i) {
                float fi = float(i);
                float angle = fi * 2.39996323;
                float rr = sqrt((fi + 0.5) / float(taps)) * radius;
                float2 q = clamp(float2(gid) + float2(cos(angle), sin(angle)) * rr, float2(0.0), maxSize);
                float4 s = float4(src.read(uint2(q)));
                float sr = abs(s.a) * p.dof.z;
                // A sample contributes when its own blur reaches this pixel.
                float w = saturate(sr - rr + 1.0);
                // Farther, sharper samples must not smear over a blurred centre.
                if (s.a > center.a) { w *= saturate(radius - rr + 1.0); }
                acc += s.rgb * w;
                wsum += w;
            }
        }
        out.write(half4(half3(acc / wsum), center.a), gid);
    }

    // 3. Bloom --------------------------------------------------------------------

    kernel void post_down(texture2d<half, access::read> src [[texture(0)]],
                          texture2d<half, access::write> out [[texture(1)]],
                          constant PostParams &p [[buffer(0)]],
                          constant float &first [[buffer(1)]],
                          uint2 gid [[thread_position_in_grid]]) {
        if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
        float2 srcSize = float2(src.get_width(), src.get_height());
        float2 uv = (float2(gid) + 0.5) / float2(out.get_width(), out.get_height());
        float2 t = 1.0 / srcSize;
        float3 c = float3(src.read(uint2(saturate(uv + float2(-1.0, -1.0) * t) * srcSize)).rgb);
        c += float3(src.read(uint2(saturate(uv + float2( 1.0, -1.0) * t) * srcSize)).rgb);
        c += float3(src.read(uint2(saturate(uv + float2(-1.0,  1.0) * t) * srcSize)).rgb);
        c += float3(src.read(uint2(saturate(uv + float2( 1.0,  1.0) * t) * srcSize)).rgb);
        c *= 0.25;
        if (first > 0.5) {
            float br = max(c.r, max(c.g, c.b));
            float soft = clamp(br - p.bloom.x + p.bloom.y, 0.0, 2.0 * p.bloom.y);
            soft = soft * soft / (4.0 * p.bloom.y + 1e-4);
            c *= max(soft, br - p.bloom.x) / max(br, 1e-4);
            c = min(c, float3(24.0));
        }
        out.write(half4(half3(c), 1.0h), gid);
    }

    kernel void post_up(texture2d<half, access::read> low [[texture(0)]],
                        texture2d<half, access::read> high [[texture(1)]],
                        texture2d<half, access::write> out [[texture(2)]],
                        constant PostParams &p [[buffer(0)]],
                        uint2 gid [[thread_position_in_grid]]) {
        if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
        float2 lowSize = float2(low.get_width(), low.get_height());
        float2 uv = (float2(gid) + 0.5) / float2(out.get_width(), out.get_height());
        float2 t = 1.0 / lowSize;
        float3 c = float3(0.0);
        c += float3(low.read(uint2(saturate(uv + float2(-1.0, -1.0) * t) * lowSize)).rgb) * 1.0;
        c += float3(low.read(uint2(saturate(uv + float2( 1.0, -1.0) * t) * lowSize)).rgb) * 1.0;
        c += float3(low.read(uint2(saturate(uv + float2(-1.0,  1.0) * t) * lowSize)).rgb) * 1.0;
        c += float3(low.read(uint2(saturate(uv + float2( 1.0,  1.0) * t) * lowSize)).rgb) * 1.0;
        c += float3(low.read(uint2(saturate(uv + float2(-2.0, 0.0) * t) * lowSize)).rgb) * 2.0;
        c += float3(low.read(uint2(saturate(uv + float2( 2.0, 0.0) * t) * lowSize)).rgb) * 2.0;
        c += float3(low.read(uint2(saturate(uv + float2(0.0, -2.0) * t) * lowSize)).rgb) * 2.0;
        c += float3(low.read(uint2(saturate(uv + float2( 0.0, 2.0) * t) * lowSize)).rgb) * 2.0;
        c /= 12.0;
        c += float3(high.read(gid).rgb);
        out.write(half4(half3(c), 1.0h), gid);
    }

    // 4. Composite ----------------------------------------------------------------

    kernel void post_composite(texture2d<half, access::read> scene [[texture(0)]],
                               texture2d<half, access::read> bloom [[texture(1)]],
                               texture2d<half, access::write> out [[texture(2)]],
                               constant PostParams &p [[buffer(0)]],
                               uint2 gid [[thread_position_in_grid]]) {
        if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
        float3 c = float3(scene.read(gid).rgb);
        // Debug views pass straight through, so their values can be read back.
        if (p.misc.z > 2.5) { out.write(half4(half3(c), 1.0h), gid); return; }
        float2 uv = (float2(gid) + 0.5) * p.texel.xy;
        float2 bsize = float2(bloom.get_width(), bloom.get_height());
        float3 b = float3(bloom.read(uint2(saturate(uv) * bsize)).rgb);
        c += b * p.bloom.z;
        c *= p.grade.x;
        c = softShoulder(c);
        float luma = dot(c, float3(0.2126, 0.7152, 0.0722));
        c = mix(float3(luma), c, p.grade.y);
        c = saturate((c - 0.5) * (1.0 + p.grade.z) + 0.5);
        float2 q = (uv - 0.5) * float2(1.0, 1.15);
        c *= 1.0 - p.grade.w * smoothstep(0.38, 0.95, length(q));
        if (p.misc.y > 0.5) { c = encodeSRGB(c); }
        // Ordered-ish dither against banding in the sky and snow gradients.
        float n = fract(sin(dot(float2(gid) + p.misc.x * 60.0, float2(12.9898, 78.233))) * 43758.5453);
        c += (n - 0.5) / 255.0;
        out.write(half4(half3(c), 1.0h), gid);
    }

    // Fallback when the chain cannot run: straight copy.
    kernel void post_copy(texture2d<half, access::read> src [[texture(0)]],
                          texture2d<half, access::write> out [[texture(1)]],
                          uint2 gid [[thread_position_in_grid]]) {
        if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
        out.write(src.read(gid), gid);
    }
    """#
}
