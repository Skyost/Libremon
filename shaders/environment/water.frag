#include <flutter/runtime_effect.glsl>
#include "waves.glsl"
uniform vec4 rect;
uniform vec4 vortex; // centre on screen, radius, strength
uniform vec3 params; // seconds, daylight, rain
uniform vec4 splash; // centre in rect units, age from 0 to 1, strength
uniform vec2 phaseOrigin; // world position of the rect, in terrain pixels
out vec4 fragColor;
void main(){
 vec2 local=FlutterFragCoord().xy-rect.xy;
 vec2 uv=local/rect.zw;
 vec2 world=(local+phaseOrigin)/vec2(400.,170.);
 float t=params.x;
 float spiral=0., center=0.;
 if (vortex.z>0.) {
   vec2 radial=(FlutterFragCoord().xy-vortex.xy)/vec2(vortex.z,.76*vortex.z);
   float r=length(radial);
   float swirl=(1.-smoothstep(0.,1.,r));
   float angle=swirl*(4.+.55*sin(t*3.))*vortex.w;
   vec2 rotated=mat2(cos(angle),sin(angle),-sin(angle),cos(angle))*radial;
   world+=(rotated-radial)*vec2(47./400.,36./170.);
   float phase=3.*atan(radial.y,radial.x+.0001)+r*32.+t*7.;
   spiral=smoothstep(.61,.96,sin(phase))*(1.-smoothstep(.66,1.,r));
   center=swirl;
 }
 vec2 pos=world*vec2(400.,170.);
 float depth=bed(pos);
 float ripples=waves(pos,t);
 vec3 base=mix(vec3(.23,.82,.71),vec3(.05,.42,.60),depth);
 base+=vec3(.02,.08,.105)*ripples*.42;
 base=mix(base,vec3(.025,.16,.29),center*.82);
 base+=vec3(.55,.78,.9)*spiral*(1.-.33*center);
 float glint=smoothstep(1.69,1.99,ripples)*smoothstep(.0,.85,sin(world.x*63.-t*1.4));
 float d=length((uv-splash.xy)*rect.zw);
 float circle=(1.-smoothstep(.6,2.,abs(d-splash.z*27.)))*max(0.,1.-splash.z)*splash.w;
 vec2 cell=world*vec2(14.,9.);
 float pulse=fract(t*1.6+sin(dot(floor(cell),vec2(53.8,78.2)))*31.);
 float rain=(1.-smoothstep(.01,.07,abs(length(fract(cell)-.5)-pulse*.38)))*(1.-pulse)*params.z;
 fragColor=vec4(base+vec3(.83,.97,.99)*(glint*(.38+.34*params.y)+circle+.4*rain),1.);
}
