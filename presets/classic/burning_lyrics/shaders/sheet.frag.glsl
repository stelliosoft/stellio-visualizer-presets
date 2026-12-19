// The paper and the flames over it wherever no word and no cover lies: two reads a pixel. `words` draws the rest
in vec2 v_uv;
out vec4 frag_color;

void main() {
    vec4 fl = stvis_sample_target(u_pass_1, v_uv);
    vec3 c = stvis_sample_target(u_pass_0, v_uv).rgb * (1.0 - fl.a * (0.309 + 0.21 * fl.a)); // as in `words`
    frag_color = vec4(1.0 - (1.0 - c) * (1.0 - fl.rgb), 1.0); // the paper's own grain hides any banding
}
