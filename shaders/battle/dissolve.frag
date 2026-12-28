#include <flutter/runtime_effect.glsl>
#include "../noise.glsl"
uniform vec4 rect;
uniform vec4 crop;
uniform vec4 state; // threshold, silhouette tint, alpha, phase
uniform vec4 tint;
uniform vec2 atlas;
uniform sampler2D sprite;
out vec4 fragColor;
void main(){
  vec2 uv=(FlutterFragCoord().xy-rect.xy)/rect.zw;
  vec2 texel=clamp(floor(uv*crop.zw)+.5,vec2(.5),crop.zw-.5);
  vec4 c=texture(sprite,(crop.xy+texel)/atlas);
  float grain=.53*noise2(texel*.18+state.w)+.47*hash21(texel);
  float rim=step(.001,state.x)*(1.-smoothstep(0.,.083,grain-state.x));
  c.rgb=mix(c.rgb,tint.rgb*c.a,state.y);
  c.rgb=mix(c.rgb,vec3(c.a),rim*.81);
  fragColor=c*step(state.x,grain)*state.z*tint.w;
}
