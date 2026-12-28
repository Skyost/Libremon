#include <flutter/runtime_effect.glsl>
#include "../noise.glsl"
uniform vec4 rect;
uniform vec4 hit; // motif, normalised age of this strike, intensity, particles
uniform vec4 tint; // linear components of the element colour, clock
out vec4 fragColor;
// Motifs: 0 burst, 1 flame, 2 wave, 3 lightning, 4 ripples, 5 haze,
// 6 frost, 7 bubbles, 8 quake, 9 stream.
float line(float d,float w){return 1.-smoothstep(.0,w,abs(d));}
void main(){
  vec2 p=(FlutterFragCoord().xy-rect.xy)/rect.zw*2.-1.;
  float r=length(p),a=atan(p.y,p.x+.00001);
  float motif=hit.x,u=hit.y,t=tint.w;
  vec3 c=tint.rgb;
  float v=0.,hot=0.;
  if(motif==1.){
    vec2 f=p*vec2(4.,2.)+vec2(0.,t*4.);
    float n=noise2(f)+.38*noise2(f*2.7);
    float plume=.38+n*.46-length(p*vec2(1.34,.82)+vec2(.0,.09));
    v=smoothstep(.03,.38,plume)*(1.-smoothstep(.02,.53,p.y));
    hot=smoothstep(.27,.57,plume);
    c=mix(c*vec3(1.,.4,.2),mix(c,vec3(1.,.9,.5),.6),hot);
  }else if(motif==2.){
    float radius=length(p*vec2(1.,1.43));
    float crest=radius-.12-.76*u+.06*sin(9.*a-u*8.);
    v=.48*line(crest,.19)+.34*line(crest+.21,.09);
    hot=line(crest,.058)+hit.w*step(.91,noise2(p*29.-u*2.))*line(crest-.17,.25);
  }else if(motif==3.){
    for(int i=0;i<5;i++){
      float k=float(i)*1.2566+floor(u*6.)*.11;
      vec2 arm=mat2(cos(k),sin(k),-sin(k),cos(k))*p;
      float arc=arm.x+(noise2(vec2(arm.y*18.,k*9.+floor(t*25.)))-.5)*.24;
      float bolt=step(0.,arm.y)*line(arc,.075);
      v+=bolt;
      hot+=bolt*bolt;
    }
  }else if(motif==4.){
    float bands=length(p*vec2(1.,1.24))+.052*sin(5.*a-9.*u);
    hot=pow(.5+.5*cos(bands*26.-u*14.),14.);
    v=.27+.52*hot;
  }else if(motif==5.){
    float haze=noise2(p*3.+vec2(sin(t*4.),t*1.6));
    v=smoothstep(.23,.82,haze)*line(r-.53,.56);
    hot=.43*line(haze-.57,.056);
    c=mix(c*.3,c,haze);
  }else if(motif==6.){
    float arm=abs(sin(a*3.))*r;
    float frost=line(arm,.044)+.8*line(arm-abs(fract(r*5.)-.5)*.28,.031);
    hot=frost*(1.-smoothstep(.0,.09,r-u));
    v=hot+.32*(1.-smoothstep(.0,u+.11,r));
  }else if(motif==7.){
    vec2 q=p*4.+vec2(.0,t*2.);
    float gas=noise2(q*.65);
    float bubble=length(fract(q)-.5)-.28*hash21(floor(q));
    hot=line(bubble,.081)*hit.w;
    v=.65*gas+.43*hot;
  }else if(motif==8.){
    float n=noise2(p*14.);
    float d=length(p*vec2(1.,1.46))-.85*u;
    float crack=line(sin(a*5.+n*1.38),.15)*step(d,0.);
    v=.73*crack+(.26+.52*n)*line(d,.19);
    hot=.74*line(d,.04);
    c=mix(c,c*.25,crack);
  }else if(motif==9.){
    float stream=sin(3.*a+9.*r-u*12.+.73*sin(23.*r+t*5.));
    hot=pow(.5+.5*stream,9.);
    v=.34+.65*hot;
    c=mix(c,c.gbr,.5+.5*sin(a*3.+u*6.));
  }else{
    // An expanding ring with short rays, for elements without a motif.
    float ring=line(r-.2-.7*u,.07);
    float rays=pow(.5+.5*cos(a*7.+u*2.),12.)*step(.15,r)*(1.-smoothstep(.3,.95,r-u*.4));
    hot=ring;
    v=.6*ring+.5*rays*hit.w;
  }
  float alpha=clamp(v+.41*hot,.0,1.)*hit.z*(1.-smoothstep(.62,1.,r));
  fragColor=vec4(mix(c,vec3(1.),clamp(.78*hot,0.,1.))*alpha,alpha);
}
