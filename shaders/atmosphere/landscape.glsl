float cloudShade(vec2 pos,float t,float region){
  vec2 wind=vec2(.093,.031)*t*climate.y;
  float cloud=noise2(pos/284.-wind);
  float shade=.105*smoothstep(.24,.83,cloud);
  if(region==1.){
    vec2 leaf=pos*.047+sin(t*1.7*climate.y+pos.y*.012)*.066;
    shade+=.29*smoothstep(.27,.75,noise2(leaf)+.16*noise2(leaf*3.1));
  }
  return shade;
}
float mistBank(vec2 pos,float t,float z,float relief){
  vec2 p=pos*vec2(.011,.026);
  float a=noise2(p-vec2(t*.22,.0));
  float b=noise2(p*1.74+vec2(-.08*t,.07*t));
  return smoothstep(.16,.88,.72*a+.28*b)*(.29+.27*(1.-z))*(1.-.52*relief);
}
vec3 landmark(vec3 rgb,vec2 pos,float t,float region,float kind,float sunray,float z,vec3 albedo){
  if(region==2. || region==3.){
    bool ash=region==3.;
    vec2 grid=(pos+vec2(sin(t+pos.y*.031)*4.,t*(ash?14.:-8.)))/vec2(32.,43.);
    float seed=hash21(floor(grid));
    vec2 d=fract(grid)-vec2(.18+seed*.64,.21+fract(47.*seed)*.58);
    float dust=(1.-smoothstep(.003,.043,length(d)))*(.45+.44*sin(17.*seed+t*3.))*style.w;
    if(ash){
      float fire=.6+.19*sin(4.3*t+pos.y*.06)+.12*sin(11.*t+pos.x*.016);
      rgb+=vec3(.16,.053,.012)*fire*albedo;
      rgb+=mix(vec3(.32,.23,.17),vec3(1.,.34,.04),step(.74,seed))*dust;
    }else{
      rgb+=vec3(1.,.76,.31)*(dust*climate.z+.26*sunray*air.y*(1.-z));
    }
  }else if(region==4. && kind==6.){
    float wave=sin(pos.y*.52+pos.x*.071+sin(pos.x*.09+t)-t*3.);
    float foam=smoothstep(.86,1.,wave)*smoothstep(.42,.94,noise2(pos*.041-t*.18));
    rgb+=vec3(.37,.69,.8)*foam*(.33+.36*style.w);
  }else if(region==5. && kind==7.){
    rgb+=vec3(.18,.48,.7)*style.y*pow(.5+.5*cos(pos.y*.067+pos.x*.11+t*1.3),27.)*.19;
  }else if(region==6. && kind!=0.){
    // Isolate the warm inlays and turquoise glyphs of the stone tablets.
    float glyph=max(min(albedo.r-.51,albedo.g-albedo.b),min(albedo.g-.53,albedo.b-albedo.r));
    float glow=smoothstep(.068,.27,glyph)*(.58+.42*sin(t*1.8+pos.x*.041));
    rgb+=albedo*glow*.52;
  }else if(region==7. && kind>0. && kind<6.){
    float drift=noise2(pos*vec2(.027,.075));
    float cover=smoothstep(.46,.93,drift)*smoothstep(.26,.65,albedo.g);
    rgb=mix(rgb,vec3(.76,.88,1.)*(.46+.47*clockData.y),cover*.47);
  }
  return rgb;
}
