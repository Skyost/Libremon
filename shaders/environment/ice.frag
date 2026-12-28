#include <flutter/runtime_effect.glsl>
#include "../noise.glsl"
uniform vec4 rect;
uniform vec4 projection;
uniform vec2 motion;
uniform vec2 atlas;
uniform sampler2D ground;
out vec4 fragColor;
void main(){
  vec2 p=(FlutterFragCoord().xy-projection.xy)/projection.zw;
  vec2 uv=(FlutterFragCoord().xy-rect.xy)/rect.zw;
  float n=noise2(p*.07);
  float vein=abs(noise2(p*.023+.06*n)-.54);
  float crack=(1.-smoothstep(.0,.012,vein))*smoothstep(.38,.72,n);
  float angle=p.x-.54*p.y-motion.x*23.;
  float spec=pow(.5+.5*cos(angle*.033+.28*n),19.);
  float glitter=step(.987,hash21(floor(p*.62)))*pow(.5+.5*sin(p.x*3.+motion.x*4.),9.);
  vec2 offset=vec2(n-.5,vein-.19)*motion.y*3.;
  vec3 ice=texture(ground,uv+offset/atlas).rgb;
  vec3 c=ice+vec3(.46,.79,.96)*(.4*spec+.86*crack+1.23*glitter);
  fragColor=vec4(clamp(c,0.,1.)*.61,.61);
}
