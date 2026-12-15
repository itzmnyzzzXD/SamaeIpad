#include <metal_stdlib>
using namespace metal;

static float chromeNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);

    float a = fract(sin(dot(i, float2(127.1, 311.7))) * 43758.5453);
    float b = fract(sin(dot(i + float2(1.0, 0.0), float2(127.1, 311.7))) * 43758.5453);
    float c = fract(sin(dot(i + float2(0.0, 1.0), float2(127.1, 311.7))) * 43758.5453);
    float d = fract(sin(dot(i + float2(1.0, 1.0), float2(127.1, 311.7))) * 43758.5453);

    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

static float chromeFBM(float2 p) {
    float value = 0.0;
    float weight = 0.5;
    value += chromeNoise(p) * weight;
    p = p * 2.03 + float2(17.1, 9.2);
    weight *= 0.5;
    value += chromeNoise(p) * weight;
    p = p * 2.01 - float2(4.7, 13.3);
    weight *= 0.5;
    value += chromeNoise(p) * weight;
    return value;
}

[[ stitchable ]] half4 liquidChrome(
    float2 position,
    half4 sourceColor,
    float2 size,
    float time,
    float2 touch,
    float touchActive,
    float speed,
    float amplitude,
    float detail,
    float thickness,
    float frequencyX,
    float frequencyY,
    float depth,
    float exposure,
    float rippleSize,
    float tilt
) {
    float2 safeSize = max(size, float2(1.0));
    float2 uv = position / safeSize;
    float aspect = safeSize.x / safeSize.y;

    float2 p = (uv - 0.5) * 2.0;
    p.x *= aspect;

    float skew = tilt * 0.16;
    p.x += p.y * skew;

    float t = time * speed;
    float turbulence = chromeFBM(p * detail + float2(t * 0.11, -t * 0.08));

    float rippleDistance = length((uv - touch) * float2(aspect, 1.0));
    float rippleEnvelope = exp(-rippleDistance * 4.2) * touchActive;
    float ripple = sin(rippleDistance * (22.0 * rippleSize) - t * 4.0) * rippleEnvelope;

    float bendX = sin(p.y * frequencyY * 2.0 + t * 0.45 + turbulence * depth);
    float bendY = cos(p.x * frequencyX * 1.75 - t * 0.34 + turbulence * depth);
    float2 q = p + amplitude * 0.18 * float2(bendX, bendY);
    q += float2(ripple, -ripple) * 0.045;

    float phase = (q.x * frequencyX + q.y * frequencyY * 0.72 + turbulence * amplitude) * 6.2831853;
    float broadWave = sin(phase + sin(q.y * 2.4 + t * 0.38) * depth);
    float foldedSurface = 1.0 - abs(sin(phase + broadWave * 0.72 + turbulence * 0.55));
    float sharpReflection = smoothstep(1.0 - thickness, 1.0, foldedSurface);

    float secondaryWave = 0.5 + 0.5 * cos(phase * 0.47 - broadWave * 0.8 - t * 0.22);
    float softReflection = smoothstep(0.70, 0.99, secondaryWave);
    float grazingLight = 0.5 + 0.5 * sin(q.x * 1.7 - q.y * 2.1 + t * 0.2);

    float light = 0.018
        + sharpReflection * 0.82
        + softReflection * 0.11
        + grazingLight * sharpReflection * 0.07;

    float vignette = 1.0 - smoothstep(1.15, 2.3, length(p));
    float luminance = clamp(light * exposure * 0.5 * mix(0.78, 1.0, vignette), 0.0, 1.0);

    return half4(half3(luminance), sourceColor.a);
}
