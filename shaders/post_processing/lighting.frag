#include <flutter/runtime_effect.glsl>
uniform vec2 size;
uniform vec2 focus;
uniform vec4 clockData; // seconds, daylight, sunset, cloud cover
uniform vec4 optics; // depth, vignette, exposure, contrast
uniform vec4 air; // mist, shafts, diffusion, grading
uniform vec4 flags; // bloom, relief, outdoors, sun direction
uniform vec4 hit; // impact position, strength, distortion enabled
uniform vec4 source0;
uniform vec4 tint0;
uniform vec4 source1;
uniform vec4 tint1;
uniform vec4 source2;
uniform vec4 tint2;
uniform vec4 source3;
uniform vec4 tint3;
uniform vec4 source4;
uniform vec4 tint4;
uniform vec4 source5;
uniform vec4 tint5;
uniform vec4 source6;
uniform vec4 tint6;
uniform vec4 source7;
uniform vec4 tint7;
uniform vec4 source8;
uniform vec4 tint8;
uniform vec4 source9;
uniform vec4 tint9;
uniform vec4 terrain;
uniform float fade;
uniform float heat;
uniform vec4 projection;
uniform vec4 surface; // biome, wetness, material map present, shadows
uniform vec4 style; // impact motif, reflections, fog, particles
uniform vec4 climate; // rain, wind, dust, rays
uniform sampler2D scene;
uniform sampler2D depthMap;
uniform sampler2D normals;
uniform sampler2D properties;
uniform sampler2D bloomMap;
out vec4 fragColor;
#include "../noise.glsl"
#include "../lighting/occlusion.glsl"
#include "../environment/materials.glsl"
#include "../atmosphere/landscape.glsl"
#include "../battle/distortion.glsl"
vec3 sampleScene(vec2 uv) { return texture(scene,clamp(uv,vec2(0.),vec2(1.))).rgb; }
vec3 lamp(vec2 p,vec4 light,vec4 color,vec3 albedo) {
 vec2 v=(light.xy-p)/max(1.,light.z);
 float f=max(0.,1.-dot(v,v));
 float core=f*f;
 float emission=flags.x>.5 && core>0.?color.w*pow(core,6.):0.;
 return light.w*color.rgb*(core*(.14+albedo*.76)+emission*.22);
}
void main() {
 vec2 p=FlutterFragCoord().xy;
 vec2 uv=p/size;
 float t=clockData.x;
 float day=clockData.y;
 float warm=clockData.z;
 float cloud=clockData.w;
 vec2 world=(p-projection.xy)/projection.zw;
 vec4 depth=texture(depthMap,uv);
 float region=surface.x;
 float clear=1.-smoothstep(.0,.08,depth.g);
 if(clear>0. && hit.w>.5 && (hit.z>0. || region==6.)){
   vec2 offset=impactUV(p,t,style.x);
   if(region==6.)offset+=vec2(.0016*sin(world.y*.09+t*1.8),.0008*cos(world.x*.11+t*1.2));
   vec2 moved=uv+offset*clear;
   if(texture(depthMap,moved).g<.01)uv=moved;
 }
 // Bend the distant scenery only. A second mask sample prevents the
 // neighbouring background from pulling pixels out of the sprite outline.
 if(heat>0. && hit.w>0. && depth.g<.01) {
   float ripple=sin(uv.y*109.+t*4.+sin(uv.x*34.+t*2.7));
   float weight=1.-smoothstep(.26,.64,uv.y);
   vec2 hazeUV=uv+vec2(ripple*size.y/size.x,0.)*.003*weight*heat;
   if(texture(depthMap,hazeUV).g<.01) uv=hazeUV;
 }
 float z=mix(uv.y,depth.r,depth.b);
 float df=abs(z-focus.y/size.y);
 float blur=smoothstep(.26,.64,df)*optics.x*(1.-depth.g);
 float radius=blur*size.y*.0035;
 vec3 c=sampleScene(uv);
 if(radius>.1){
   vec2 stepUv=vec2(radius)/size;
   vec3 blurred=sampleScene(uv+stepUv)+sampleScene(uv-stepUv)
               +sampleScene(uv+vec2(-stepUv.x,stepUv.y))+sampleScene(uv+vec2(stepUv.x,-stepUv.y));
   blurred+=sampleScene(uv+vec2(0.,stepUv.y))+sampleScene(uv-vec2(0.,stepUv.y))
           +sampleScene(uv+vec2(stepUv.x,0.))+sampleScene(uv-vec2(stepUv.x,0.));
   c=mix(c,(blurred+c)/9.,min(1.,blur*1.6));
 }
 float drift=uv.x+uv.y*.37+sin(t*.19)*.045;
 float sunray=0.;
 // The golden dust biome can keep shafts even at night.
 if(air.y>.5 && (day>0. || region==2.)) sunray=pow(.5+.5*sin(drift*29.+sin(drift*18.)*2.+t*.08),5.)*.54
            +pow(.5+.5*sin(drift*59.+t*.22),9.)*.25;
 float sun=mix(.32,1.,flags.z)*day*(1.-cloud*.55);
 vec3 ambient=mix(vec3(.29,.40,.65),vec3(.86,.92,.99),day);
 vec3 sunlight=vec3(1.,.84,.45)*(.10+.11*(1.-uv.y)+.07*sin(8.*drift+t*.2))*sun;
 vec3 mat=surface.z>.5?texture(properties,uv).rgb:vec3(0.,1.,0.);
 float kind=floor(mat.r*7.96875+.5);
 // Raised foliage and props should not inherit the underlying pavement.
 if(depth.b>.5 && kind!=5.)kind=1.;
 float relief=0.;
 vec3 normal=vec3(0.,0.,1.);
 // At night only reflective materials still consume the surface normal.
 bool glossy=style.y>.5 && clear>0. && kind>=2. && kind<=5.;
 if(flags.y>.5 && (sun>0. || glossy)){
   bool useSlope=true;
   if(terrain.z>0. && depth.b<.5){
     vec2 groundUV=(p-terrain.xy)/terrain.zw;
     if(groundUV.x>=0.&&groundUV.y>=0.&&groundUV.x<=1.&&groundUV.y<=1.){
       vec4 ground=texture(normals,groundUV);
       if(ground.a>.5){normal=ground.xyz*2.-1.; useSlope=false;}
     }
   }
   if(useSlope){
     vec2 dx=vec2(1.5,0.)/size;
     vec2 dy=vec2(0.,1.5)/size;
     vec3 l=vec3(.24,.64,.12);
     vec2 slope=vec2(dot(sampleScene(uv-dx)-sampleScene(uv+dx),l),dot(sampleScene(uv-dy)-sampleScene(uv+dy),l));
     normal=normalize(vec3(slope,1.));
   }
   relief=.115*dot(normal.xy,vec2(flags.w,-.7))*sun;
 }
 // Retain a little fill on actors at night without lifting cast shadows.
 ambient+=vec3(.16,.14,.08)*depth.g*(1.-day);
 vec3 rgb=c*(ambient+sunlight+relief);
 if(flags.z>.5 && sun>.0 && surface.w>.5)
   rgb*=1.-cloudShade(world,t,region)*sun*(.68+.32*clear);
 if(surface.z>.5 && clear>0.){
   if(glossy || (style.y>.5 && kind==8. && surface.y>0.))rgb=materialLight(rgb,c,world,normal.xy,kind,mat.g,sun,t);
   if(surface.w>.5)rgb*=1.-.32*contactShade(uv,max(projection.zw*1.6,vec2(2.))/size,mat.b);
 }
 rgb*=mix(vec3(1.),vec3(1.24,.86,.75),warm*air.w);
 rgb=mix(rgb,rgb*vec3(.81,.89,1.03),cloud*.6);
 // The power is uniform across the entire draw. Skip unused light slots.
 if(source0.w>0.)rgb+=lamp(p,source0,tint0,c);
 if(source1.w>0.)rgb+=lamp(p,source1,tint1,c);
 if(source2.w>0.)rgb+=lamp(p,source2,tint2,c);
 if(source3.w>0.)rgb+=lamp(p,source3,tint3,c);
 if(source4.w>0.)rgb+=lamp(p,source4,tint4,c);
 if(source5.w>0.)rgb+=lamp(p,source5,tint5,c);
 if(source6.w>0.)rgb+=lamp(p,source6,tint6,c);
 if(source7.w>0.)rgb+=lamp(p,source7,tint7,c);
 if(source8.w>0.)rgb+=lamp(p,source8,tint8,c);
 if(source9.w>0.)rgb+=lamp(p,source9,tint9,c);
 if(flags.x>.5)rgb+=texture(bloomMap,p/size).rgb*(.12+.40*clear);
 if(region>1. && clear>.5)rgb=landmark(rgb,world,t,region,kind,sunray,z,c);
 float haze=pow(1.-z,3.)*flags.z;
 float mist=0.;
 if(air.x>0. && style.z>.5)mist=air.x*(.05+mistBank(world,t,z,max(mat.b,depth.b)));
 rgb=mix(rgb,mix(vec3(.18,.28,.45),vec3(.86,.94,.87),day),(.20*haze+mist)*clear);
 rgb+=vec3(1.,.91,.54)*air.y*sun*sunray*pow(max(0.,1.-uv.y),2.)*.19*flags.z;
 if(air.z>0. && sun>0.)rgb+=air.z*vec3(.13,.105,.07)*sun*pow(max(0.,1.-length(uv-vec2(.25,.05))),4.);
 rgb=mix(rgb,vec3(rgb.r*1.035,rgb.g*.983+.012,rgb.b*.94+.023),air.w);
 rgb=(rgb-.42)*optics.w+.42;
 vec2 q=uv-.5;
 rgb*=1.-optics.y*.26*smoothstep(.12,.55,dot(q,q));
 rgb=clamp(rgb*optics.z,0.,1.);
 // Close from the edges towards the travelling actor after the lighting
 // pass, so bright windows never bleed through the doorway transition.
 if (fade>0.) {
   float edge=clamp(length((p-focus)/size)/.72,0.,1.);
   float cover=smoothstep(0.,1.,fade*1.28-.28*(1.-edge));
   rgb=mix(rgb,vec3(.051,.098,.157),cover);
 }
 fragColor=vec4(rgb,1.);
}
