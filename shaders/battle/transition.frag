#include <flutter/runtime_effect.glsl>
uniform vec4 rect;
uniform vec4 sequence; // mode (0 wipe, 1 ring, 2 halo, 3 radiant), progress, seconds, intensity
uniform vec4 color;
out vec4 fragColor;
void main(){
  vec2 uv=(FlutterFragCoord().xy-rect.xy)/rect.zw;
  float mode=sequence.x,u=sequence.y,t=sequence.z;
  vec3 c=color.rgb;
  float alpha;
  if(mode<.5){
    float row=floor(uv.y*12.);
    float v=mix(uv.x,1.-uv.x,mod(row,2.));
    float edge=u*1.29-.13-mod(row,3.)*.039+.034*sin(uv.y*48.+u*7.)-v;
    alpha=smoothstep(-.012,.013,edge);
    c=mix(vec3(.051,.098,.157),c,1.-smoothstep(.0,.049,edge));
  }else{
    vec2 p=uv*2.-1.;
    float r=length(p),a=atan(p.y,p.x+.0001);
    float flow=mode<1.5 ? r-abs(1.-u)*.88 : r-.56-.18*sin(3.*a+t*2.);
    float ring=1.-smoothstep(.0,.09,abs(flow));
    float lines=pow(.5+.5*sin(a*(mode>2.5?17.:9.)+5.*r-t*2.),6.);
    alpha=(ring*.58+lines*.39+.11)*(1.-smoothstep(.42,.98,r))*sequence.w;
    c=mix(c,vec3(1.),ring*.62);
  }
  fragColor=vec4(c*alpha,alpha)*color.a;
}
