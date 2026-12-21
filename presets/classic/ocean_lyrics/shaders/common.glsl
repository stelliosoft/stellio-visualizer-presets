// The sea's state lives in a 512 x 3 strip: row 0 the bass of the last 8 s, row 1 eased values, row 2 the swells rolling in.
// Who includes this has `vec4 strip(vec2 px)`, reads it with load() and then has these:
const int N = 128;                        // a wave field's side, texels
const vec2 TILE = vec2(180.0, 23.0);      // and metres, two of them
const vec2 SEA = vec2(260.0, 294.0);      // the atlas they end in
const vec3 SUN = normalize(vec3(0.17, 0.125, 0.97));
const float COVER = 1.65, COVER_AWAY = 3.6; // the cover's side and how far ahead of the resting camera it hangs, metres
const float NEAR = 0.25, TAU = 6.2831853, REACH = 140.0;
vec3 CAM, TINT;
vec2 DRIFT; // how far the water above the camera has moved from its rest
vec4 SHOWN; // eased: the lyrics shown, the cover there, the voice
float YAW, PITCH, ROLL, SWELL, CHOP, FOAM, GLITTER, DIVE, CLOCK, BIG, FILM, LEVEL; // LEVEL: the water's height at the camera

vec4 strip(vec2 px);
float settle(float x) { // the dive, reaching its depth and stopping there: no creeping on for seconds
    float u = clamp((x - 0.6) / 0.3, 0.0, 1.0);
    return x < 0.6 ? x : 0.6 + 0.4 * u * (0.75 + u * (1.5 - 1.25 * u));
}
mat3 rot(float yaw, float pitch, float roll) { // right, up, forward
    vec3 f = vec3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)), a = vec3(cos(yaw), 0.0, -sin(yaw)), b = cross(f, a);
    return mat3(a * cos(roll) + b * sin(roll), b * cos(roll) - a * sin(roll), f);
}
vec3 REST, REST_TURN; // where the camera comes to rest paused with a cover, and its yaw, pitch, roll there
float STILL;          // how far it has stopped: paused, a cover, diving; 1 stopped dead
const float HOLD = -2.8; // stopped, the camera is 2.6 m under this, not riding the waves: deep enough for the troughs of a calm sea
const float STOP = 0.05; // above where a half float stalls the ease, at 240 fps too
float going(float still) { return max(1.0 - STOP - still, 0.0) / (1.0 - STOP); } // what is left of the camera's going: none well before the ease ends, as half floats would stall it short
float sum(float x, float k) { return x * (1.0 - pow(x, k)) / (1.0 - x); } // x + x^2 + ... + x^k
void load() { // row 1: the clock | the water at the camera | gains | gains | the cover's colour | . | the music | . | SHOWN | the camera's clock
    vec4 t = strip(vec2(0.5, 1.5)), c = strip(vec2(1.5, 1.5)), a = strip(vec2(2.5, 1.5)), k = strip(vec2(4.5, 1.5)), m = strip(vec2(6.5, 1.5)), w = strip(vec2(9.5, 1.5));
    float late = t.y / 16.0 + t.z, ride = w.y / 16.0 + w.z;
    CLOCK = t.x * 8.0 + late;
    float along = w.x * 8.0 + ride; // the camera's own clock: it stops, paused with a cover; the sea's goes on
    LEVEL = c.y; DRIFT = c.zw;
    float STILL_EASED = strip(vec2(8.5, 1.5)).w;
    STILL = 1.0 - going(STILL_EASED);
    SWELL = a.x; DIVE = mix(a.y, settle(a.y), STILL); BIG = a.z; GLITTER = a.w;
    TINT = k.rgb;
    CAM = vec3(7.0 * sin(0.037 * along), mix(c.x, HOLD, STILL) + 2.4 - 5.0 * DIVE, mod(14.4 * w.x, 4140.0) + 1.8 * ride);
    YAW = 0.1 * cos(0.037 * along);
    PITCH = -0.06 + 0.26 * DIVE + 0.035 * sin(0.11 * along);
    ROLL = 0.03 * cos(0.11 * along);
    // where it stops: what is left of its going, each part slowing frame by frame as state.frag eases it, series summed
    float dt = max(u_dt, 1e-4), rs = 0.6 / (dt + 0.6), ra = 0.9 / (dt + 0.9), rb = 1.1 / (dt + 1.1), s0 = 1.0 - STILL_EASED;
    float K = s0 > STOP ? log(STOP / s0) / log(rs) : 0.0; // frames until it stops
    float left = dt / (1.0 - STOP) * (0.3 * (s0 * sum(rs, K) - STOP * K) + 0.7 * m.x * (s0 * sum(rs * ra, K) - STOP * sum(ra, K))
        + 0.25 * m.y * (s0 * sum(rs * rb, K) - STOP * sum(rb, K))), stop = along + left;
    REST = vec3(7.0 * sin(0.037 * stop), HOLD + 2.4 - 5.0, CAM.z + 1.8 * left);
    REST_TURN = vec3(0.1 * cos(0.037 * stop), -0.06 + 0.26 + 0.035 * sin(0.11 * stop), 0.03 * cos(0.11 * stop));
}
void load_more() { vec4 b = strip(vec2(3.5, 1.5)); CHOP = b.x; FOAM = b.y; FILM = b.z; SHOWN = strip(vec2(8.5, 1.5)); }
mat3 cam_rot() { return rot(YAW, PITCH, ROLL); }
vec2 cam_tan() {
    float aspect = u_screen_res.x / u_screen_res.y, v = 0.62 / sqrt(aspect);
    return vec2(v * aspect, v);
}
// Places in the atlas, pixels: slopes, fold and foam; above them height and drift; then the slopes at 1/4 and 1/16
const float G = float(N) + 2.0;
vec2 sea_px(vec2 p, int c) { return 1.5 + fract(p / TILE[c]) * float(N) + vec2(float(c) * G, 0.0); }
vec2 sea_px4(vec2 p, int c) { return 1.0 + (fract(p / TILE[c]) * float(N) + 0.5) / 4.0 + vec2(c * (N / 4 + 2), 2.0 * G); }
vec2 sea_px16(vec2 p, int c) { return 1.0 + (fract(p / TILE[c]) * float(N) + 0.5) / 16.0 + vec2(N / 2 + 8 + c * (N / 16 + 2), 2.0 * G); }
float lum(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
