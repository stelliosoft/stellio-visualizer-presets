// The night, small: near black, a deep blue round the words, and their light in the falling snow
#include "shaders/common.glsl"
in vec2 v_uv;
out vec4 frag_color;
void main() {
    vec4 b = word_box();
    vec2 d = (v_uv - b.xy - 0.5 * b.zw) * vec2(aspect(), 1.0);
    d.x /= max(aspect(), 1.0) ;
    float far = length(d * vec2(1.0, 0.85)), g = stvis_sample_target(u_pass_0, v_uv).r;
    float breath = 0.60 + 0.95 * stvis_fetch(u_pass_1, ivec2(0)).x;
    vec3 c = mix(vec3(0.0014, 0.0050, 0.0170), vec3(0.0003, 0.0009, 0.0036), smoothstep(0.0, 0.72, far));
    c += vec3(0.16, 0.36, 0.72) * g * 0.25 * breath;
    frag_color = vec4(shown(c), 1.0);
}
