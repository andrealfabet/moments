// Black-hole delete animation (spec 017).
//
// Pulls a snapshot of the screen into a black hole at the top-right corner,
// like cloth being sucked in: the picture bends and twists toward the corner,
// shrinks, darkens near the hole and fades out at the end.
//
// Uniforms (set from lib/widgets/black_hole.dart):
//   floats 0-1: uSize     - canvas size in logical pixels
//   float  2  : uProgress - 0 (untouched screen) .. 1 (fully swallowed)
//   sampler 0 : uTexture  - snapshot of the screen

#version 460 core

#include <flutter/runtime_effect.glsl>

precision mediump float;

uniform vec2 uSize;
uniform float uProgress;
uniform sampler2D uTexture;

out vec4 fragColor;

void main() {
  float p = clamp(uProgress, 0.0, 1.0);
  vec2 uv = FlutterFragCoord().xy / uSize;

  // Work in aspect-corrected space (units of screen height) so the swirl
  // around the hole is circular, not elliptical.
  vec2 aspect = vec2(uSize.x / uSize.y, 1.0);
  vec2 hole = vec2(1.0, 0.0);
  vec2 d = (uv - hole) * aspect;
  float r = length(d);

  // Radial pull: every output pixel samples from farther away, so the picture
  // shrinks toward the hole; strongest close to the hole.
  float pull = p * p * 1.6;
  float k = 1.0 + pull * (1.2 / (r + 0.15));

  // Twist: rotate the sample offset, more near the hole and later in time.
  float swirl = p * 6.0 * exp(-r * 2.5);
  float c = cos(swirl);
  float s = sin(swirl);
  vec2 rotated = vec2(c * d.x - s * d.y, s * d.x + c * d.y);

  vec2 src = hole + (rotated * k) / aspect;

  // Outside the snapshot -> transparent (the updated screen shows through).
  // Soft one-pixel edge to avoid jaggies.
  vec2 edgePx = min(src, 1.0 - src) * uSize;
  float inside = clamp(min(edgePx.x, edgePx.y) + 0.5, 0.0, 1.0);

  vec4 col = texture(uTexture, clamp(src, 0.0, 1.0)) * inside;

  // Darken near the hole (ramps in so frame 0 matches the screen exactly).
  float shade = smoothstep(0.0, 0.25 + 0.4 * p, r);
  col.rgb *= mix(1.0, shade, min(p * 3.0, 1.0));

  // Black core at the corner, growing with progress.
  float coreRadius = 0.08 * p;
  float core = 1.0 - smoothstep(coreRadius, coreRadius + 0.02, r);
  core *= min(p * 4.0, 1.0);
  col = mix(col, vec4(0.0, 0.0, 0.0, 1.0), core);

  // Fade everything out at the very end.
  col *= 1.0 - smoothstep(0.75, 1.0, p);

  fragColor = col;
}
