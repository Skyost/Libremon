#include <flutter/runtime_effect.glsl>
#include "../noise.glsl"
uniform vec4 rect;
uniform vec4 sky; // time, day, rain, reflections
uniform vec2 pane;
out vec4 fragColor;
void main(){
  vec2 uv=(FlutterFragCoord().xy-rect.xy)/rect.zw;
  vec2 p=uv*pane;
  float t=sky.x;
  float cloud=noise2(p*.05+vec2(t*.06,0.));
  float glint=pow(.5+.5*cos((p.x+p.y*.46)*.31+sin(t*.4)*.36),9.);
  float lane=floor(p.x/5.);
  float seed=hash21(vec2(lane,1.));
  float stream=fract(p.y*.045-t*(.23+seed*.8)+seed*31.);
  float drop=abs(fract(p.x*.2)-.18-.6*seed-.06*sin(p.y*.64));
  float rain=sky.z*(1.-smoothstep(.03,.17,drop))*smoothstep(.42,.99,stream);
  vec3 light=mix(vec3(.61,.74,.98),vec3(1.,.96,.79),sky.y);
  float a=sky.w*(.14*cloud+.22*glint)*(.32+.68*sky.y)+.65*rain;
  fragColor=vec4(mix(light,vec3(.82,.94,1.),rain)*a,a);
}
