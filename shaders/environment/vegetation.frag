#include <flutter/runtime_effect.glsl>
uniform vec4 rect;
uniform vec4 crop;
uniform vec4 wind; // columns, rows, horizontal padding, autumn palette
uniform vec2 atlas;
uniform sampler2D sprite;
out vec4 fragColor;
float opacity(vec2 p){
  if(p.x<0. || p.x>=crop.z || p.y<0. || p.y>=crop.w)return 0.;
  return texture(sprite,(crop.xy+floor(p)+.5)/atlas).a;
}
void main(){
  // Produce all wind poses in one draw. One texel per source pixel.
  vec2 uv=(FlutterFragCoord().xy-rect.xy)/rect.zw;
  bool shadow=uv.y>=.5;
  vec2 grid=vec2(uv.x,fract(uv.y*2.))*wind.xy;
  vec2 cell=floor(grid);
  float pose=cell.y*wind.x+cell.x-floor(wind.x*wind.y*.5);
  vec2 p=fract(grid)*(crop.zw+vec2(2.*wind.z,0.))-vec2(wind.z,0.);
  float h=1.-p.y/crop.w;
  float canopy=smoothstep(.22,.96,h);
  float phase=sin(p.x*.081+h*12.+pose*.59);
  p.x-=canopy*(pose+.73*phase*min(1.,abs(pose)));
  if(shadow){
    // Bake the penumbra in the lower half of the same sheet. The contact
    // stays hard, the projected outer branches spread in the sunlight.
    float spread=2.8*h*h;
    vec2 dx=vec2(spread,0.),dy=vec2(0.,spread);
    float mask=opacity(p)*.28+.18*(opacity(p+dx)+opacity(p-dx)+opacity(p+dy)+opacity(p-dy));
    fragColor=vec4(vec3(0.),mask*(1.-.36*h));
  }else{
    vec2 texel=clamp(floor(p)+.5,vec2(.5),crop.zw-.5);
    vec4 c=texture(sprite,(crop.xy+texel)/atlas);
    if(wind.w>0.){
      vec3 fall=vec3(.6*c.r+1.04*c.g+.035*c.a,.15*c.r+wind.w*c.g,.13*c.r+.07*c.g+.29*c.b+.051*c.a);
      c.rgb=min(fall,vec3(c.a));
    }
    fragColor=p.x<0. || p.x>=crop.z ? vec4(0.) : c;
  }
}
