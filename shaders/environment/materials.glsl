vec3 materialLight(vec3 rgb,vec3 albedo,vec2 p,vec2 normal,float id,float roughness,float sun,float t) {
  float wet=surface.y;
  // Meadow and paving can share a walkable cell. Keep green blades matte.
  if(id==2. && albedo.g>albedo.r*1.14 && albedo.g>albedo.b*1.25) id=1.;
  // Packed dirt absorbs rain. Preserve its grain without the reflected
  // sky and streaks that belong on sealed surfaces.
  if(id==8. && wet==0.)return rgb;
  if(id==8.)return rgb*(1.-wet*(.095+.085*noise2(p*.032)));
  if(id==0. || id==1. || id>=6.)return rgb;
  float sheen=(1.-roughness)*(1.-roughness);
  float n=dot(normal,vec2(flags.w,-.7));
  float shine=pow(max(0.,1.-abs(n-.20)*1.6),5.);
  float pool=wet>0.?wet*smoothstep(.15,.83,noise2(p*.045)):0.;
  float stripe=sin(p.x*.032+p.y*.014+sin(p.y*.058)*.5);
  float gloss=(sheen*.11+pool*.23)*(shine+.29*stripe+.28);
  if(id==3.)gloss+=.026*pow(.5+.5*stripe,6.);
  if(id==4.)gloss+=.11*shine;
  if(id==5. && climate.x>.5 && climate.w>.5){
    float trail=fract(p.y*.032-t*1.3+hash21(vec2(floor(p.x*.18),.1)));
    gloss+=.24*smoothstep(.86,1.,trail)*smoothstep(.76,1.,sin(p.x*1.14));
  }
  return rgb*(1.-pool*.086)+vec3(.69,.86,1.)*gloss*style.y*(.25+.75*sun);
}
