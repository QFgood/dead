#include <flutter/runtime_effect.glsl>
uniform vec2 uSize;
uniform sampler2D uTexture;
uniform vec3 uAccentColor;
uniform float uLift;
out vec4 fragColor;

void main() {
  vec2 halfSize = uSize * 0.5;
  vec2 p = FlutterFragCoord().xy - halfSize;
  float r = min(halfSize.x, halfSize.y);
  vec2 axis = halfSize - vec2(r);
  vec2 q = p - clamp(p, -axis, axis);
  float len = length(q);
  float sdf = len - r;
  vec2 normal = q / max(len, 0.001);
  float bevel = smoothstep(-0.38*r, 0.0, sdf);
  float power = mix(0.12, 1.0, uLift);
  vec2 bend = (0.035*p + normal*r*0.17*bevel)*power;
  vec2 uv = (p + halfSize - bend)/uSize;
  vec2 splitUV = normal * (0.019*r*bevel*power)/uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
  splitUV.y = -splitUV.y;
#endif
  vec4 pixel = texture(uTexture, uv);
  vec3 c = pixel.rgb;
  if (bevel > 0.0) {
    c.r = texture(uTexture, uv + splitUV).r;
    c.b = texture(uTexture, uv - splitUV).b;
  }
  float lum = dot(c, vec3(0.2126,0.7152,0.0722));
  c += (c-lum)*0.09*power;
  float rim = smoothstep(-0.07*r, 0.0, sdf);
  float spec = normal.y*normal.y*(0.32*rim + 0.055*bevel);
  vec2 local = p/halfSize;
  float glow = max(0.0, 1.0-dot(local,local));
  c *= 1.0 + power*(0.035 - 0.12*bevel*abs(normal.x));
  c += pixel.a*power*(vec3(spec) + uAccentColor*glow*0.08);
  fragColor = vec4(clamp(c,vec3(0.0),vec3(pixel.a)),pixel.a);
}
