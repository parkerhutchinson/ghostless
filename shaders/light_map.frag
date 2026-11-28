// A light map (gradient map) for the sign-in screen's 3D scene: each
// pixel's lightness is mapped through a ramp of the theme's background
// color, so the model takes on the background's hue. Shadows become a
// darker shade of it, mid-tones the color itself, highlights a lighter
// tint. Used through ImageFilter.shader (SignInModel), which sets
// u_size and u_scene itself; the colors are set from Dart, in order.
#version 460 core

#include <flutter/runtime_effect.glsl>

// Set by the engine: the size of the filtered texture.
uniform vec2 u_size;

// The ramp, in sRGB, 0 to 1: lightness 0, 0.5 and 1.
uniform vec3 u_shadow;
uniform vec3 u_mid;
uniform vec3 u_light;

// How much of the ramp to use: 0 leaves the scene as drawn, 1 is fully
// the background's colors.
uniform float u_amount;

// The scene's fade in, 0 to 1. Applied here because an opacity widget
// around this filter doesn't reach its output under Impeller.
uniform float u_opacity;

// How hard the brightest parts glow: extra highlight color added from
// lightness u_glow.x, rising to u_boost of it by u_glow.y. The lit scene
// is dark, so these sit low.
uniform float u_boost;
uniform vec2 u_glow;

// Frosted glass behind the sign-in card: inside this rect (left, top,
// right, bottom, in the texture's pixels) the scene is blurred, by up to
// u_blur pixels. An empty rect blurs nothing.
uniform vec4 u_glass;
uniform float u_blur;

// Set by the engine: the scene, as drawn.
uniform sampler2D u_scene;

out vec4 frag_color;

const int kTaps = 48;
const float kGoldenAngle = 2.39996323;

// The scene at [uv] through the light map, premultiplied (transparent
// around the model, so the screen shows through).
vec4 mapped(vec2 uv) {
  vec4 color = texture(u_scene, uv);
  // Premultiplied: back to the drawn color to read its lightness.
  vec3 rgb = color.rgb / max(color.a, 1e-4);
  float lightness = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
  vec3 ramp = lightness < 0.5
      ? mix(u_shadow, u_mid, lightness * 2.0)
      : mix(u_mid, u_light, (lightness - 0.5) * 2.0);
  // Only the faces catching the light: mid-tones and shadows stay as is.
  ramp = min(
      ramp + u_light * smoothstep(u_glow.x, u_glow.y, lightness) * u_boost,
      vec3(1.0));
  return vec4(mix(rgb, ramp, u_amount) * color.a, color.a);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 uv = frag / u_size;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  vec4 result;
  bool glass = frag.x >= u_glass.x && frag.x <= u_glass.z &&
      frag.y >= u_glass.y && frag.y <= u_glass.w;
  if (glass && u_blur > 0.0) {
    // A disk of samples spread evenly (a Vogel spiral): a smooth blur in
    // one pass, only under the card.
    vec4 sum = vec4(0.0);
    for (int i = 0; i < kTaps; i++) {
      float t = float(i) + 0.5;
      float r = sqrt(t / float(kTaps)) * u_blur;
      float a = t * kGoldenAngle;
      sum += mapped(uv + vec2(cos(a), sin(a)) * r / u_size);
    }
    result = sum / float(kTaps);
  } else {
    result = mapped(uv);
  }
  frag_color = result * u_opacity;
}
