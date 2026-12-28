#include <flutter/runtime_effect.glsl>
#include "../noise.glsl"
uniform vec4 rect;
uniform vec4 weather; // time, snow, wind strength, gust
uniform vec2 anchor;
out vec4 fragColor;
float layer(vec2 p,float time,float spacing){
  bool snow=weather.y>.5;
  float lean=snow ? weather.z : -.21;
  p.x-=lean*p.y;
  p.y-=time*(snow ? 68. : 569.);
  if(snow) p.x+=sin(p.y*.042+time*1.9)*7.+weather.w+time*weather.z*17.;
  vec2 cell=floor(p/spacing);
  vec2 d=(fract(p/spacing)-.5)*spacing;
  d+=(vec2(hash21(cell),hash21(cell+27.))-.5)*spacing*.62;
  if(snow) return 1.-smoothstep(.62,2.55,length(vec2(d.x,d.y*.72)));
  return (1.-smoothstep(.18,1.,abs(d.x)))*(1.-smoothstep(3.,10.,abs(d.y)));
}
void main(){
  vec2 p=FlutterFragCoord().xy-rect.xy;
  float t=weather.x;
  float a=.31*layer(p,t*.81,61.)+.53*layer(p,t*1.17,89.);
  if(weather.z< -1.)a+=.64*layer(p,t*1.41,49.);
  if(weather.y<.5){
    vec2 grid=(p+anchor)/vec2(62.,42.);
    float age=fract(1.76*t+hash21(floor(grid))*31.);
    vec2 d=(fract(grid)-.5)*vec2(1.,2.);
    float hit=1.-smoothstep(.0,.024,abs(length(d)-age*.16));
    a+=hit*.39*(1.-age);
  }
  a=clamp(a*(1.+weather.y*.62),0.,1.);
  fragColor=vec4(mix(vec3(.6,.81,1.),vec3(.96,.99,1.),weather.y)*a,a);
}
