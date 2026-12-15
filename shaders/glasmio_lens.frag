// Port of Glasmio NativeGlassRefraction.kt and Lens.kt, Apache-2.0.
// Copyright 2026 NEORUAA. Modified for Flutter's Impeller filter pipeline.
// See assets/licenses/Glasmio.txt for the upstream revision and terms.
#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uDensity;
uniform sampler2D uBackdrop;
out vec4 fragColor;

float glassDisplacement(float signedDistance, float inverseHeight, float amount) {
  float u = clamp(-signedDistance * inverseHeight, 0.0, 1.0);
  return amount * (1.0 - clamp(sqrt(u * (2.0 - u)), 0.0, 1.0));
}

void main() {
  vec2 pos = FlutterFragCoord().xy;
  vec2 halfSize = uSize * 0.5;
  float radius = min(halfSize.x, halfSize.y);
  vec2 centered = pos - halfSize;
  vec2 axis = max(halfSize - radius, vec2(0.0));
  vec2 edge = centered - clamp(centered, -axis, axis);
  float magnitude = length(edge);
  float distanceToEdge = magnitude - radius;
  vec2 normal = edge / max(magnitude, 0.0001);
  float depth = max(1.0, min(10.0 * uDensity, radius));
  float offset = glassDisplacement(distanceToEdge, 1.0 / depth, -1.4 * depth);
  vec2 uv = (pos + normal * offset) / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  vec4 color = texture(uBackdrop, clamp(uv, vec2(0.0), vec2(1.0)));
  float glint = max(0.0, dot(normal, vec2(-0.6, -0.8)));
  float rim = smoothstep(-2.0 * uDensity, 0.0, distanceToEdge);
  fragColor = vec4(mix(color.rgb, vec3(color.a), glint * rim * 0.38), color.a);
}
