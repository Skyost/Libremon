// Coordinates are in terrain pixels, including the offset of adjacent maps.
float waves(vec2 pos, float time) {
  vec2 p = pos / vec2(400.,170.);
  return sin(p.y*136.+p.x*11.+time*2.7)+sin(p.y*65.-p.x*19.+time*1.6);
}
float bed(vec2 pos) {
  return .78+.10*sin(pos.y/34.+sin(pos.x*.01));
}
