#include "stvis_abi.h"
static StvisWasmContext ctx;
uint32_t stvis_get_context_ptr(void) {
    ctx.abi_version = STVIS_ABI_VERSION;
    ctx.ctx_size = sizeof(StvisWasmContext);
    return (uint32_t)(uintptr_t)&ctx;
}
void stvis_init(uint32_t seed, uint32_t p) { (void)seed; (void)p; }
void stvis_update(uint32_t p) {
    StvisWasmContext *c = (StvisWasmContext *)(uintptr_t)p;
    for (int i = 0; i < 10; i++) c->uniforms[i] = c->bands[i];
    c->uniforms[10] = c->lookahead_energy;
    c->uniforms[11] = c->lookahead_bass;
    c->uniforms[12] = c->bpm / 200.0f;
    c->uniforms[13] = c->beat_impulse;
    c->uniforms[14] = c->energy;
    float tp = c->track_pos;
    c->uniforms[15] = tp - (float)(int)tp;
    c->instance_count = 0;
}
