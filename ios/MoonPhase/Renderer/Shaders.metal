#include <metal_stdlib>
using namespace metal;

// MARK: - Sky

struct SkyUniforms {
    float4x4 worldToSky;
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

// NASA SVS "Deep Star Maps 2020" is an equirectangular all-sky plate.
// The longitude convention is u = 0.5 - atan2(z, x) / 2pi, and the image
// must not be mirrored, otherwise the Milky Way runs through the wrong
// constellations.
fragment float4 sky_fragment(
    SkyOut in [[stage_in]],
    constant SkyUniforms &uniforms [[buffer(0)]],
    constant float2 &viewport [[buffer(1)]],
    texture2d<float> skyMap [[texture(0)]],
    texture2d<float> starMap [[texture(1)]],
    sampler skySampler [[sampler(0)]]
) {
    float2 uv = in.position.xy / viewport;
    float2 ndc = float2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
    float3 ray = normalize(float3(
        ndc.x * uniforms.params.z * uniforms.params.w,
        ndc.y * uniforms.params.w,
        -1.0
    ));
    float3 dir = normalize((uniforms.worldToSky * float4(ray, 0.0)).xyz);

    float2 skyUV = float2(
        0.5 - atan2(dir.z, dir.x) / 6.28318530718,
        0.5 - asin(clamp(dir.y, -1.0, 1.0)) / 3.14159265359
    );
    skyUV.x -= floor(skyUV.x);

    // The plate is a tone-mapped version of NASA's linear EXR Milky Way
    // background, with the point stars removed. Sample it just above level 0
    // so the dust lanes stay crisp without bringing back the 1-pixel Gaia
    // stars that made the old 4K JPEG look like television static.
    float3 sky = skyMap.sample(skySampler, skyUV, level(0.65)).rgb;
    float3 color = sky * 0.96;

    // A sub-LSB dither keeps the very dark sky from banding on OLED.
    float2 cell = in.position.xy;
    float dither = fract(sin(dot(cell, float2(12.9898, 78.233))) * 43758.5453);
    color += (dither - 0.5) / 255.0;

    return float4(max(color, float3(0.0)) * uniforms.params.x, 1.0);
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
    float2 uv;
    float3 color;
    float halo;
    float flicker;
};

vertex StarOut star_vertex(
    uint vertexID [[vertex_id]],
    const device StarVertex *stars [[buffer(0)]],
    constant StarUniforms &uniforms [[buffer(1)]]
) {
    StarOut out;
    if (vertexID < 6) {
        float2 c = vertexID == 0 || vertexID == 3 ? float2(-1.0, -1.0)
            : vertexID == 1 ? float2(1.0, -1.0)
            : vertexID == 2 || vertexID == 4 ? float2(1.0, 1.0)
            : float2(-1.0, 1.0);
        out.position = float4(0.65 + c.x * 0.08, 0.65 + c.y * 0.08, 0.0, 1.0);
        out.uv = c;
        out.color = float3(1.0, 0.0, 0.0);
        out.halo = 0.0;
        out.flicker = 1.0;
        return out;
    }
    uint starIndex = vertexID / 6;
    uint cornerIndex = vertexID % 6;
    StarVertex star = stars[starIndex];

    float3 center = (uniforms.skyToWorld * float4(star.position.xyz, 1.0)).xyz;
    float3 toCamera = normalize(uniforms.camera.xyz - center);
    float3 right = normalize(cross(float3(0.0, 1.0, 0.0), toCamera));
    float3 up = normalize(cross(toCamera, right));
    float distance = length(uniforms.camera.xyz - center);
    float yScale = max(1.0, uniforms.viewProjection.columns[1].y);
    float halfSize = max(0.6, star.size) * distance
        / (max(1.0, uniforms.camera.w) * yScale);

    const float2 corners[6] = {
        float2(-1.0, -1.0), float2(1.0, -1.0), float2(1.0, 1.0),
        float2(-1.0, -1.0), float2(1.0, 1.0), float2(-1.0, 1.0)
    };
    float2 corner = corners[cornerIndex];
    float3 world = center + right * corner.x * halfSize + up * corner.y * halfSize;

    out.position = uniforms.viewProjection * float4(world, 1.0);
    out.uv = corner;
    out.color = float3(1.0); // DEBUG bypass buffer colour
    out.halo = star.halo;
    out.flicker = 1.0 + star.twinkle * sin(uniforms.params.x * 1.7 + star.phase);
    return out;
}

fragment float4 star_fragment(
    StarOut in [[stage_in]]
) {
    float2 uv = in.uv;
    float r2 = dot(uv, uv);
    if (r2 > 1.0) {
        discard_fragment();
    }
    float r = sqrt(r2);
    float halo = clamp(in.halo, 0.0, 1.0);

    float core = exp(-r * r * 18.0);
    float wing = exp(-r * r * 4.0) * 0.35 * smoothstep(0.2, 0.9, halo);
    float veil = exp(-r * r * 1.6) * 0.10 * smoothstep(0.5, 1.0, halo);

    float body = core + wing + veil;
    float alpha = clamp(body * in.flicker, 0.0, 1.0);
    if (alpha < 0.02) {
        discard_fragment();
    }

    float3 color = in.color * (1.0 + veil * 0.10);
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
    MoonVertex v = vertices[vertexID];
    float lon = (v.uv.x - 0.5) * 6.2831853;
    float lat = (0.5 - v.uv.y) * 3.14159265;
    float3 tangent = normalize(float3(
        cos(lat) * cos(lon),
        0.0,
        -cos(lat) * sin(lon) + 0.00001
    ));
    float3 bitangent = normalize(cross(tangent, v.normal.xyz));

    float4 world = uniforms.model * float4(v.position.xyz, 1.0);

    MoonOut out;
    out.position = uniforms.viewProjection * world;
    out.worldPos = world.xyz;
    out.worldNormal = normalize((uniforms.model * float4(v.normal.xyz, 0.0)).xyz);
    out.tangent = normalize((uniforms.model * float4(tangent, 0.0)).xyz);
    out.bitangent = normalize((uniforms.model * float4(bitangent, 0.0)).xyz);
    out.uv = v.uv;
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
