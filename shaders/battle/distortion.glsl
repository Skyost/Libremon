// Screen distortion around an impact, shaped by the energy motif:
// 1 flame (heat shimmer), 2 wave (radial ripple), 4 ripples (swirl),
// 5 haze (wobble), anything else a shock wave.
vec2 impactUV(vec2 p,float t,float motif){
  vec2 d=(p-hit.xy)/size.y;
  float r=length(d), k=hit.z*hit.w*(1.-smoothstep(.02,.31,r));
  if(k<=0.)return vec2(0.);
  if(motif==1.)return vec2(sin(d.y*104.+t*9.+sin(d.x*84.))*.009,-.005)*k;
  if(motif==2.)return d*k*.15*sin(138.*r-t*17.);
  if(motif==4.)return vec2(-d.y,d.x)*k*.27*sin(77.*r-t*13.);
  if(motif==5.)return vec2(.015*sin(d.y*91.+t*8.),0.)*k;
  return d*k*.14*sin(64.*r-12.*hit.z);
}
