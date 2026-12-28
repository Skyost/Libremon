#include <flutter/runtime_effect.glsl>
#include "waves.glsl"
uniform vec4 rect;
uniform vec4 crop;
uniform vec4 world; // screen origin, projection
uniform vec4 animation; // time, vertical compression, maximum reflected height, distortion
uniform float visibility;
uniform vec2 atlas;
uniform sampler2D sprite;
out vec4 fragColor;
void main(){
  vec2 p=FlutterFragCoord().xy;
  vec2 pos=(p-world.xy)/world.zw;
  float y=p.y-rect.y-rect.w;
  float d=y/animation.z;
  float wave=waves(pos,animation.x)*animation.w;
  float h=(y+.35*wave*world.w)/(animation.y*rect.w);
  float shift=world.z*(.6+d)*wave;
  vec2 uv=vec2((p.x-rect.x-shift)/rect.z,1.-h);
  vec2 texel=clamp(uv*crop.zw,vec2(.5),crop.zw-.5);
  vec4 tint=texture(sprite,(crop.xy+texel)/atlas);
  float alpha=visibility*.42*(1.-smoothstep(.0,1.,d))*(1.55-bed(pos));
  if (d<0. || uv.x<0. || uv.x>1.) alpha=0.;
  fragColor=tint*vec4(.77,.94,1.,1.)*alpha;
}
