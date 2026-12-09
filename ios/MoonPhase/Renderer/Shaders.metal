#include <metal_stdlib>
using namespace metal;

// MARK: - Shared

float hash21(float2 p) {
    float3 p3 = fract(float3(p.x, p.y, p.x) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float noise2(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float hash31(float3 p) {
    p = fract(p * 0.1031);
    p += dot(p, p.zyx + 33.33);
    return fract((p.x + p.y) * p.z);
}

float noise3(float3 p) {
    float3 i = floor(p);
    float3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float n000 = hash31(i);
    float n100 = hash31(i + float3(1.0, 0.0, 0.0));
    float n010 = hash31(i + float3(0.0, 1.0, 0.0));
    float n110 = hash31(i + float3(1.0, 1.0, 0.0));
    float n001 = hash31(i + float3(0.0, 0.0, 1.0));
    float n101 = hash31(i + float3(1.0, 0.0, 1.0));
    float n011 = hash31(i + float3(0.0, 1.0, 1.0));
    float n111 = hash31(i + float3(1.0, 1.0, 1.0));
    return mix(
        mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
        mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
        f.z
    );
}

// MARK: - Sky

struct SkyUniforms {
    float4x4 worldToSky;
    float4 bandDir;
    float4 params; // fade, time, aspect, tanHalf
};

struct SkyOut {
    float4 position [[position]];
};

vertex SkyOut sky_vertex(uint vertexID [[vertex_id]]) {
    float2 positions[3] = {
        float2(-1.0, -1.0),
        float2(3.0, -1.0),
        float2(-1.0, 3.0),
    };
    SkyOut out;
    out.position = float4(positions[vertexID], 0.0, 1.0);
    return out;
}

fragment float4 sky_fragment(
    SkyOut in [[stage_in]],
    constant SkyUniforms &uniforms [[buffer(0)]],
    constant float2 &viewport [[buffer(1)]]
) {
    float2 uv = in.position.xy / viewport;
    float2 ndc = float2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
    float3 ray = normalize(float3(
        ndc.x * uniforms.params.z * uniforms.params.w,
        ndc.y * uniforms.params.w,
        -1.0
    ));
    float3 dir = normalize((uniforms.worldToSky * float4(ray, 0.0)).xyz);

    float3 band = normalize(uniforms.bandDir.xyz);
    float lat = dot(dir, band);
    float ribbon = exp(-lat * lat * 42.0);
    float shoulder = exp(-lat * lat * 11.0);
    float clumps = noise3(dir * 3.2);
    float fine = noise3(dir * 8.2 + 3.0);
    float grain = noise3(dir * 15.0 + 1.7);
    float clouds = smoothstep(0.18, 0.8, clumps);
    float dust = smoothstep(0.7, 0.24, fine);
    float knots = smoothstep(0.58, 0.9, grain);
    float bandAmount = ribbon * 0.85 + shoulder * 0.32;
    float alpha = bandAmount * clouds * (0.2 + 0.8 * dust) * (0.05 + 0.04 * knots) * uniforms.params.x;

    float up = smoothstep(-0.2, 0.15, dir.y);
    float horizon = up * (1.0 - smoothstep(0.0, 0.5, dir.y));
    alpha += horizon * 0.025 * uniforms.params.x;

    float3 cool = float3(0.42, 0.52, 0.76);
    float3 warm = float3(0.78, 0.66, 0.5);
    float3 horizonColor = float3(0.55, 0.45, 0.3);
    float3 color = mix(cool, warm, clamp(ribbon * (0.3 + 0.7 * dust), 0.0, 1.0));
    color = mix(color, horizonColor, horizon);

    return float4(color * alpha, 1.0);
}

// MARK: - Stars

struct StarVertex {
    float4 position;
    float4 color;
    float size;
    float halo;
    float phase;
    float twinkle;
    float depth;
};

struct StarUniforms {
    float4x4 skyToWorld;
    float4x4 viewProjection;
    float4 params; // time, fade, pixelScale, twinkle
    float4 camera; // x, y, z, unused
};

struct StarOut {
    float4 position [[position]];
    float3 color;
    float halo;
    float flicker;
    float pointSize [[point_size]];
};

vertex StarOut star_vertex(
    uint vertexID [[vertex_id]],
    const device StarVertex *stars [[buffer(0)]],
    constant StarUniforms &uniforms [[buffer(1)]]
) {
    StarVertex star = stars[vertexID];
    // Near and far shells take different shares of the date angle, so the
    // close stars slip against the far dust as the sky turns.
    float parallax = 1.35 - 0.63 * clamp(star.depth, 0.0, 1.0);
    float shellAngle = uniforms.camera.w * (parallax - 1.0);
    float shellCos = cos(shellAngle);
    float shellSin = sin(shellAngle);
    float3 p = star.position.xyz;
    float3 turned = float3(
        p.x * shellCos + p.z * shellSin,
        p.y,
        -p.x * shellSin + p.z * shellCos
    );
    float4 world = uniforms.skyToWorld * float4(turned, 1.0);
    StarOut out;
    out.position = uniforms.viewProjection * world;

    float distance = max(24.0, uniforms.camera.z - world.z);
    float falloff = clamp(pow(210.0 / distance, 0.4), 0.82, 1.08);
    float altitude = normalize(turned).y;
    float extinction = smoothstep(-0.15, 0.45, altitude);
    float3 color = star.color.xyz * uniforms.params.y * falloff;
    color *= mix(0.35, 1.0, extinction);
    color *= mix(float3(1.0, 0.85, 0.7), float3(1.0), extinction);
    out.color = color;

    float flicker = 1.0 + uniforms.params.w * star.twinkle
        * sin(uniforms.params.x * (0.17 + star.phase * 0.11) + star.phase * 6.2831853);
    out.flicker = flicker;
    out.halo = star.halo;

    float attenuation = clamp(pow(200.0 / distance, 0.5), 0.84, 2.2);
    float layer = mix(1.12, 0.96, clamp(star.depth, 0.0, 1.0));
    float size = star.size * attenuation * layer * flicker * uniforms.params.z;
    out.pointSize = clamp(size, 1.0, 52.0);
    return out;
}

fragment float4 star_fragment(
    StarOut in [[stage_in]],
    float2 pointCoord [[point_coord]]
) {
    float2 p = pointCoord - float2(0.5, 0.5);
    float r2 = dot(p, p);
    if (r2 > 0.25) {
        discard_fragment();
    }
    float r = sqrt(r2) * 2.0;
    float halo = clamp(in.halo, 0.0, 1.0);

    float core = exp(-r * r * mix(22.0, 9.0, halo));
    float wing = exp(-r * r * 4.5) * smoothstep(0.3, 0.8, halo);
    float veil = exp(-r * r * 1.8) * smoothstep(0.55, 1.0, halo);

    float u = abs(p.x);
    float v = abs(p.y);
    float crossSpike = exp(-v * 110.0) * exp(-u * 4.5)
        + exp(-u * 110.0) * exp(-v * 4.5);
    float2 diagonal = float2((p.x + p.y) * 0.7071, (p.x - p.y) * 0.7071);
    float du = abs(diagonal.x);
    float dv = abs(diagonal.y);
    float diagonalSpike = exp(-dv * 140.0) * exp(-du * 6.5)
        + exp(-du * 140.0) * exp(-dv * 6.5);
    float spikeGate = smoothstep(0.05, 0.6, halo);
    float spikes = crossSpike * spikeGate * 0.6
        + diagonalSpike * spikeGate * spikeGate * 0.22;

    float body = core + wing * 0.25 + veil * 0.08 + spikes;
    float alpha = clamp(body * in.flicker, 0.0, 1.0);
    if (alpha < 0.02) {
        discard_fragment();
    }

    float3 color = in.color * (1.0 + veil * 0.12);
    color = mix(color, color * float3(0.84, 0.92, 1.10), veil * 0.55);
    return float4(color, alpha);
}

// MARK: - Moon

struct MoonVertex {
    float4 position;
    float4 normal;
    float2 uv;
};

struct MoonUniforms {
    float4x4 model;
    float4x4 viewProjection;
    float4 lightDir; // xyz, reveal
    float4 params;   // bump
    float4 camera;   // xyz
};

struct MoonOut {
    float4 position [[position]];
    float3 worldPos;
    float3 worldNormal;
    float3 tangent;
    float3 bitangent;
    float2 uv;
};

vertex MoonOut moon_vertex(
    uint vertexID [[vertex_id]],
    const device MoonVertex *vertices [[buffer(0)]],
    constant MoonUniforms &uniforms [[buffer(1)]]
) {
    MoonVertex vertex = vertices[vertexID];
    float lon = (vertex.uv.x - 0.5) * 6.2831853;
    float lat = (0.5 - vertex.uv.y) * 3.14159265;
    float3 tangent = normalize(float3(
        cos(lat) * cos(lon),
        0.0,
        -cos(lat) * sin(lon) + 0.00001
    ));
    float3 bitangent = normalize(cross(tangent, vertex.normal.xyz));

    float4 world = uniforms.model * float4(vertex.position.xyz, 1.0);

    MoonOut out;
    out.position = uniforms.viewProjection * world;
    out.worldPos = world.xyz;
    out.worldNormal = normalize((uniforms.model * float4(vertex.normal.xyz, 0.0)).xyz);
    out.tangent = normalize((uniforms.model * float4(tangent, 0.0)).xyz);
    out.bitangent = normalize((uniforms.model * float4(bitangent, 0.0)).xyz);
    out.uv = vertex.uv;
    return out;
}

fragment float4 moon_fragment(
    MoonOut in [[stage_in]],
    constant MoonUniforms &uniforms [[buffer(0)]],
    texture2d<float> colorMap [[texture(0)]],
    texture2d<float> bumpMap [[texture(1)]],
    sampler samp [[sampler(0)]]
) {
    float3 ng = normalize(in.worldNormal);
    float3 viewDir = normalize(uniforms.camera.xyz - in.worldPos);
    float limbMask = smoothstep(0.0, 0.2, clamp(dot(ng, viewDir), 0.0, 1.0));

    float3 tangent = normalize(in.tangent);
    float3 bitangent = normalize(in.bitangent);
    float2 texel = float2(1.0 / 2048.0, 1.0 / 1024.0);
    float2 colorTexel = float2(1.0 / 4096.0, 1.0 / 2048.0);

    float heightCenter = bumpMap.sample(samp, in.uv).r;
    float heightRight = bumpMap.sample(samp, in.uv + float2(texel.x, 0.0)).r;
    float heightUp = bumpMap.sample(samp, in.uv + float2(0.0, texel.y)).r;
    float3 normal = normalize(ng
        - tangent * (heightRight - heightCenter) * uniforms.params.x
        - bitangent * (heightUp - heightCenter) * uniforms.params.x);

    float3 photo = colorMap.sample(samp, in.uv).rgb;
    float luminanceC = dot(photo, float3(0.2126, 0.7152, 0.0722));
    float3 rightSample = colorMap.sample(samp, in.uv + float2(colorTexel.x * 2.0, 0.0)).rgb;
    float3 upSample = colorMap.sample(samp, in.uv + float2(0.0, colorTexel.y * 2.0)).rgb;
    float luminanceR = dot(rightSample, float3(0.2126, 0.7152, 0.0722));
    float luminanceU = dot(upSample, float3(0.2126, 0.7152, 0.0722));
    normal = normalize(normal
        - tangent * (luminanceR - luminanceC) * 0.22
        - bitangent * (luminanceU - luminanceC) * 0.22);
    normal = normalize(mix(ng, normal, limbMask));

    float3 albedo = photo * float3(1.0, 0.985, 0.96);
    float3 light = normalize(uniforms.lightDir.xyz);
    float3 normalSoft = normalize(mix(ng, normal, 0.55));
    float ndl = dot(normalSoft, light);
    float relief = dot(normal, light) - ndl;
    float penumbra = smoothstep(-0.12, 0.22, ndl);
    float body = pow(clamp(ndl, 0.0, 1.0), 0.62);
    float sun = penumbra * (0.38 + 0.62 * body);
    float dayShade = clamp(1.0 + relief * 0.7, 0.8, 1.14);

    float facing = clamp(dot(ng, viewDir), 0.0, 1.0);
    float limb = pow(max(facing, 0.001), 0.4);
    float3 lightColor = float3(1.0, 0.965, 0.91);
    float3 lit = albedo * lightColor * sun * dayShade * mix(0.9, 1.0, limb) * 1.05;

    float3 earthDir = float3(0.0, 0.0, 1.0);
    float earthPhase = pow(clamp(0.5 * (1.0 - dot(light, earthDir)), 0.0, 1.0), 0.9);
    float earthNd = clamp(dot(normal, earthDir) * 0.55 + 0.38, 0.38, 1.0);
    float earthFill = 0.034 + 0.07 * earthPhase;
    float3 earth = albedo * float3(0.46, 0.56, 0.78) * earthNd * earthFill;
    float night = 1.0 - smoothstep(0.02, 0.58, sun);

    float3 color = lit + earth * night;
    float3 shown = mix(float3(0.0, 0.0, 0.0), color, clamp(uniforms.lightDir.w, 0.0, 1.0));
    return float4(shown, 1.0);
}
