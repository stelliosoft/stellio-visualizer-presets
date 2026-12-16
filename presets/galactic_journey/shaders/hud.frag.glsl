in vec2 v_uv;
out vec4 frag_color;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;

float sample_ring(float angle, float playing, float energy, float beat) {
    float norm = fract((angle + PI) / TAU);
    // 4-fold cosmic portal symmetry
    float q = norm * 4.0;
    float qi = floor(q);
    float qf = fract(q);
    if (mod(qi, 2.0) > 0.5) qf = 1.0 - qf;

    float pcm = stvis_pcm(qf, 0.0) * playing;
    float fft = stvis_fft(qf, 0.0) * playing;
    float spike = sin(qf * PI * 3.0 + u_time * 8.0);
    spike = spike * spike * spike * (0.35 + beat * 0.85) * playing;
    return clamp((pcm * 0.55 + (fft - 0.35) * 0.45 + spike * 0.35) * (0.45 + 0.65 * energy + 0.40 * beat), -1.0, 1.0);
}

void main() {
    float aspect = u_resolution.x / max(u_resolution.y, 1.0);
    vec2 p = (v_uv - 0.5) * 2.0;
    if (aspect >= 1.0) {
        p.x *= aspect;
    } else {
        p.y /= max(aspect, 0.1);
    }

    float playing = clamp(u_is_playing, 0.0, 1.0);
    // Levels arrive over their own peak (~1.0 on kicks): scaled back to the raw range this look was tuned on
    float energy = 0.27 * u_energy * playing;
    float beat = u_beat_impulse * playing;
    float eye_pulse = stvis_mod(6);

    float r = length(p);
    float ang = atan(p.y, p.x);
    vec3 hud = vec3(0.0);

    // 1. Needle-sharp Glowing White Circular Waveform Ring
    float wave = sample_ring(ang, playing, energy, beat);
    float base_r = 0.345 + eye_pulse * 0.55;
    float target_r = base_r + wave * 0.044;
    float wave_n = sample_ring(ang + 0.025, playing, energy, beat);
    float dr_da = (wave_n - wave) * 0.044 / 0.025;
    float grad_scale = inversesqrt(1.0 + (dr_da / max(r, 0.1)) * (dr_da / max(r, 0.1)));
    float d_ring = abs(r - target_r) * grad_scale;

    float ring_core = smoothstep(0.0068, 0.0020, d_ring);
    float ring_glow = exp(-d_ring * 62.0) * 0.38 + exp(-d_ring * 22.0) * 0.09;
    hud += vec3(1.0) * ring_core * 1.65;
    hud += vec3(0.72, 0.86, 1.0) * ring_glow * (0.85 + 0.25 * beat);

    // 2. Mirrored Vertical Bar Equalizer (17 razor-sharp rounded white pill bars)
    const float total_w = 0.416;
    const float bar_step = total_w / 16.0;
    const float bar_half_w = 0.0036;

    if (abs(p.x) < total_w * 0.55 && abs(p.y) < 0.24) {
        float fx = (p.x + total_w * 0.5) / bar_step;
        float idx_f = clamp(floor(fx + 0.5), 0.0, 16.0);
        float bx = -total_w * 0.5 + idx_f * bar_step;
        float dist_c = abs(idx_f - 8.0) / 8.0;
        float band = (stvis_fft(dist_c, 0.0) * 0.72 + stvis_fft(dist_c, -0.05) * 0.28) * playing;
        float env_center = 1.0 - 0.58 * dist_c * dist_c;
        float eq_h = clamp((0.12 + band * 0.68 + beat * 0.30 * (1.0 - 0.5 * dist_c)) * env_center, 0.08, 1.0);
        float bh = 0.016 + eq_h * 0.155;

        vec2 q = abs(vec2(p.x - bx, p.y)) - vec2(bar_half_w, bh);
        float d_bar = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.0018;

        float bar_core = smoothstep(0.0026, -0.0006, d_bar);
        float bar_glow = exp(-max(d_bar, 0.0) * 85.0) * 0.30 + exp(-max(d_bar, 0.0) * 28.0) * 0.06;
        hud += vec3(1.0) * bar_core * 1.65;
        hud += vec3(0.78, 0.90, 1.0) * bar_glow * (0.80 + 0.25 * beat);
    }

    frag_color = vec4(hud, 1.0);
}
