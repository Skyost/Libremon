float hash21(vec2 p) {
  vec3 v = fract(p.xyx * vec3(.1031, .11369, .13787));
  v += dot(v, v.yzx + 19.19);
  return fract((v.x + v.y) * v.z);
}
float noise2(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f*f*(3.-2.*f);
  return mix(mix(hash21(i), hash21(i+vec2(1.,0.)), f.x),
             mix(hash21(i+vec2(0.,1.)), hash21(i+1.), f.x), f.y);
}
