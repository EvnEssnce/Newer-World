// The breeze on Astra's trees and plants (wilds.gdshader), shared with their
// shadows (wilds_shadow.gdshader) so both move together. How far a vertex at
// `p` (world space) is pushed on x and z: `bend` = UV.x, `kind` = UV.y,
// `time` = TIME.
uniform float breeze : hint_range(0.,2.) = 0.72;

vec2 sway(vec3 p, float bend, float kind, float time) {
    float wave=sin(dot(p.xz,vec2(0.56,0.24))+time*1.55)+0.36*sin(time*3.3+p.y+p.z);
    return vec2(0.105,0.036)*wave*bend*breeze*(kind>.75 ? .69 : 1.);
}
