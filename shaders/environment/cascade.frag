#include <flutter/runtime_effect.glsl>
#include "../noise.glsl"
uniform vec4 rect;
uniform vec4 flow; // world x,y, time, height in map units
uniform vec4 options; // crest, foot, front curtain, spray
out vec4 fragColor;
void main(){
  vec2 p=(FlutterFragCoord().xy-rect.xy)/rect.zw*vec2(32.,flow.w);
  vec2 world=p+flow.xy;
  float t=flow.z;
  float jet=noise2(vec2(world.x*.25,t*.81));
  float streak=noise2(vec2(world.x*.57,(world.y-t*(74.+12.*jet))*.075));
  float stream=smoothstep(.35,.91,streak)*(.35+.65*jet);
  float start=-options.x*(3.+2.*sin(world.x*.16+t*2.)+2.*jet);
  float sheet=step(start,p.y)*step(p.y,flow.w+options.y*3.*jet);
  float crest=options.x*(1.-smoothstep(0.,2.8,p.y-start))*sheet;
  float foam=options.y*(1.-smoothstep(1.,5.+jet*6.,abs(p.y-flow.w+jet*2.+3.*sin(world.x*.31+t*3.))));
  float age=fract(t*1.36+hash21(vec2(floor(world.x*.22),flow.y)));
  vec2 drop=vec2(fract(world.x*.22)-.5,(p.y-flow.w+36.*age*(1.-age))*.2);
  float spray=options.w*options.y*(1.-smoothstep(.07,.38,length(drop)))*(1.-age);
  float white=clamp(stream+crest+foam+spray,0.,1.);
  vec3 water=mix(vec3(.29,.7,.95),vec3(.91,1.,1.),white);
  float alpha=clamp(sheet*(.41+.38*white)+.56*foam+spray,0.,.93)*(1.-.59*options.z);
  fragColor=vec4(water*alpha,alpha);
}
