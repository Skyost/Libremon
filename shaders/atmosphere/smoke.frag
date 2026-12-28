#include <flutter/runtime_effect.glsl>
#include "../noise.glsl"
uniform vec4 rect;
uniform vec4 plume; // seconds, drift, opacity, cold
out vec4 fragColor;
void main(){
  vec2 uv=(FlutterFragCoord().xy-rect.xy)/rect.zw;
  float h=1.-uv.y, t=plume.x;
  vec2 flow=vec2(uv.x*4.,uv.y*4.+t*1.15);
  float swirl=noise2(flow)+.44*noise2(flow*2.7+t*.39);
  float x=uv.x-.5-h*plume.y+(.045+.27*h)*(swirl-.72)+.07*h*sin(6.*h-t);
  float density=1.-smoothstep(.02,.07+.33*h,abs(x));
  float a=plume.z*density*clamp(swirl,0.,1.)*smoothstep(.0,.09,h)*(1.-smoothstep(.08,.99,h));
  fragColor=vec4(mix(vec3(1.,.91,.79),vec3(.77,.91,1.),plume.w)*a,a);
}
