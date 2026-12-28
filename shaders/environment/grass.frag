#include <flutter/runtime_effect.glsl>
#include "../noise.glsl"
uniform vec4 rect;
uniform vec4 field; // terrain origin and closest actor, in map pixels
uniform vec4 motion; // time, wind, foreground only, frost
out vec4 fragColor;
void main(){
  vec2 p=floor((FlutterFragCoord().xy-rect.xy)*32./rect.zw)+.5;
  // The field clips its entire grass patch. Work across tile edges so
  // a tip can reach the preceding row without a gap every 32 pixels.
  vec4 tuft=vec4(0.);
  // Two staggered rows can overlap each pixel. Bend the tips away from
  // the actor and keep the roots fixed even during the foreground redraw.
  for(int j=0;j<2;j++){
    float row=floor(p.y/8.)+float(j);
    float y=row*8.+7.;
    float col=floor((p.x+mod(row,2.)*4.)/8.);
    float x=col*8.+4.-mod(row,2.)*4.;
    vec2 pos=field.xy+vec2(x,y);
    float seed=hash21(pos);
    float growth=noise2(pos/82.);
    // Keep alternating roots even in sparse grass so each encounter
    // tile remains recognisable on its own.
    if(mod(col+row,2.)>0. && seed<.45*(1.-growth)) continue;
    // Vary the roots within a row. Keeping the offset under four
    // pixels lets the same two rows cover every blade tip.
    y-=floor(fract(seed*17.)*4.);
    vec2 root=vec2(x+fract(seed*7.)*3.5-1.75,y);
    vec2 delta=root-field.zw;
    if(motion.z>.5 && (delta.y< -4. || delta.y>11. || abs(delta.x)>19.)) continue;
    float h=(y-p.y)/(6.+4.*seed+2.5*growth);
    float breeze=sin(motion.x*1.7+pos.x*.019+pos.y*.012)+.5*sin(motion.x*3.+pos.x*.01);
    float wave=1.5*breeze*motion.y+.8*motion.y*sin(3.*motion.x+6.*seed);
    float bend=sign(delta.x)*5.*(1.-smoothstep(3.,21.,length(delta)));
    float lean=fract(23.*seed)*2.8-1.4;
    float dx=p.x-root.x-h*(lean+h*(wave+bend));
    float blade=abs(abs(dx)-h*(1.7+seed*2.7));
    bool middle=seed>.4 && h<.72 && abs(dx)<.85;
    if(h>=0. && h<1. && (middle || blade<1.35-.74*h)){
      vec3 green=mix(vec3(.16,.42,.23),vec3(.38,.66,.23),h);
      if(middle) green+=vec3(.07,.08,.01);
      green+=vec3(.09,.03,-.035)*(.5-growth);
      green+=vec3(.26,.17,.08)*step(.73,seed)*h;
      vec3 alpine=mix(vec3(.11,.29,.32),vec3(.32,.54,.52),h);
      alpine=mix(alpine,vec3(.84,.95,1.),smoothstep(.64,.86,h+.13*seed));
      tuft=vec4(mix(green,alpine,motion.w),1.);
    }
  }
  fragColor=tuft;
}
