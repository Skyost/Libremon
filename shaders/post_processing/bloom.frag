#include <flutter/runtime_effect.glsl>
uniform vec4 rect;
uniform float stride;
uniform vec2 extent;
uniform sampler2D emission;
out vec4 fragColor;
vec4 pairs(vec2 p,vec2 d){
  return texture(emission,p+d)+texture(emission,p-d);
}
void main(){
  // Quarter resolution, linear samples. A single 13-tap kernel avoids an
  // extra transient framebuffer and render-target switch on OpenGL ES.
  vec2 p=(FlutterFragCoord().xy-rect.xy)/rect.zw;
  vec2 x=vec2(stride/extent.x,0.), y=vec2(0.,stride/extent.y);
  vec4 sum=texture(emission,p)*.16;
  sum+=.105*(pairs(p,x)+pairs(p,y));
  sum+=.073*(pairs(p,x+y)+pairs(p,x-y));
  sum+=.032*(pairs(p,2.*x)+pairs(p,2.*y));
  fragColor=sum;
}
