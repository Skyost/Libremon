// Contacts are additive in the blue channel. The two radii give a firm
// foot, then a short soft transition into the existing directional shadow.
float contactShade(vec2 uv,vec2 stride,float core) {
  vec2 x=vec2(stride.x,0.), y=vec2(0.,stride.y);
  float nearShade=texture(properties,uv-x).b+texture(properties,uv+x).b
                 +texture(properties,uv-y).b+texture(properties,uv+y).b;
  float farShade=texture(properties,uv-2.7*y).b+texture(properties,uv+2.7*y).b;
  return core*.32+nearShade*.105+farShade*.13;
}
