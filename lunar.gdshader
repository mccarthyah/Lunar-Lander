shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
varying vec3 world;
uniform vec3 rock_color : source_color;
uniform float cliff = 0.0;

float hash(vec2 p) {
    vec3 a = fract(p.xyx * vec3(.1031,.1030,.0973));
    a += dot(a,a.yzx+33.33);
    return fract((a.x+a.y)*a.z);
}
float grain(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f*f*(3.0-2.0*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
               mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
void fragment() {
    vec2 p = world.xz + world.y*vec2(.57,1.23);
    float patches = grain(p*.35);
    float grit = grain(p*3.0)*.24 + grain(p*17.)*.22;
    float strata = grain(vec2(p.x*.3,world.y*1.7+patches));
    float lightness = .51 + patches*.48 + grit;
    lightness *= mix(1.,(.65+.55*strata)*(.5+.5*smoothstep(0.,9.,world.y)),cliff);
    ALBEDO = rock_color * lightness;
    ROUGHNESS = 1.;
}
