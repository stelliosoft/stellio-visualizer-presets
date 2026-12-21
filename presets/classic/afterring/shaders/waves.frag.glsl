in vec2 v_uv;
out vec4 frag_color;
void main() {
    ivec2 id = ivec2(gl_FragCoord.xy);
    vec4 p = u_frame < 1.0 ? vec4(0) : stvis_fetch(u_pass_0,id);
    float dt = min(u_dt,0.05);
    // Row 100 holds the playback envelope and the travelling phase.
    vec2 state = u_frame < 1.0 ? vec2(u_is_playing,0) : stvis_fetch(u_pass_0,ivec2(0,100)).xy;
    float progress = clamp(state.x + dt*(u_is_playing > 0.5 ? 1.6 : -0.8),0.0,1.0);
    float motion = smoothstep(0.0,1.0,progress);
    float t = state.y + dt*motion*(1.0-0.75*u_reduce_motion);
    if (id.y == 100) {
        frag_color = vec4(progress,t,0,0);
        return;
    }
    float a = float(id.x)*0.024543693;
    float side = abs(cos(a));
    float f = 0.12 + 0.69*(1.0-side*side) + 0.065*sin(5.0*a+0.6)+0.032*sin(11.0*a);
    vec3 s;
    if (id.y == 0) {
        float amp = stvis_fft(f,0.05)*(1.12+6.4*f);
        float energy = mix(u_treble,u_bass,side*side);
        float h = min(1.5,amp*amp)*(0.36+0.64*side);
        vec3 goal = vec3(h, energy, u_low_mid+u_high_mid)*u_is_playing*motion;
        s = mix(p.xyz,goal,1.0-exp(-dt/mix(vec3(0.22),vec3(0.035),greaterThan(goal,p.xyz))));
    } else {
        float y = max(0.0,float(id.y)-dt*42.0*motion);
        vec3 prev = stvis_fetch(u_pass_0,ivec2(id.x,int(y))).xyz;
        vec3 nextRow = stvis_fetch(u_pass_0,ivec2(id.x,min(int(y)+1,99))).xyz;
        s = mix(prev,nextRow,fract(y));
        if (u_frame < 1.0) s = vec3(0);
    }
    // Drain stored peaks as the rings slow, including on a short pause.
    if (u_is_playing < 0.5) s *= motion/max(smoothstep(0.0,1.0,state.x),0.00001);
    frag_color = vec4(s,t);
}
