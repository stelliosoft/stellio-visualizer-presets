// stvis/1 compute prelude: frame block at binding 0; storage buffers 0..3 (stvis_buffer); canonical
// textures at bindings 4..16 (samplers 0..10, 12, 13). One invocation per thread, 64 per workgroup:
// stvis_thread_id runs 0..u_count-1 plus padding up to the next multiple of 64, so check it.
precision highp float;

layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

layout(binding=0) uniform stvis_cs_frame {
    vec4 _stvis_f[27];
};

// Storage buffer at a pass "buffers" slot 0..3: stvis_buffer(0, Particle, particles);
#define stvis_buffer(slot, type, name) layout(binding=slot, std430) buffer stvis_buffer_##slot { type name[]; }
#define stvis_thread_id (gl_GlobalInvocationID.x)

layout(binding=4) uniform texture2D u_audio_tex;
layout(binding=0) uniform sampler   u_audio_tex_smp;
layout(binding=5) uniform texture2D u_cover_tex;
layout(binding=1) uniform sampler   u_cover_tex_smp;
layout(binding=6) uniform texture2D u_lyrics_tex;
layout(binding=2) uniform sampler   u_lyrics_tex_smp;
layout(binding=7) uniform texture2D u_asset_0;
layout(binding=3) uniform sampler   u_asset_0_smp;
layout(binding=8) uniform texture2D u_asset_1;
layout(binding=4) uniform sampler   u_asset_1_smp;
layout(binding=9) uniform texture2D u_asset_2;
layout(binding=5) uniform sampler   u_asset_2_smp;
layout(binding=10) uniform texture2D u_asset_3;
layout(binding=6) uniform sampler   u_asset_3_smp;
layout(binding=11) uniform texture2D u_pass_0;
layout(binding=7) uniform sampler   u_pass_0_smp;
layout(binding=12) uniform texture2D u_pass_1;
layout(binding=8) uniform sampler   u_pass_1_smp;
layout(binding=13) uniform texture2D u_pass_2;
layout(binding=9) uniform sampler   u_pass_2_smp;
layout(binding=14) uniform texture2D u_pass_3;
layout(binding=10) uniform sampler   u_pass_3_smp;
layout(binding=15) uniform texture2D u_track_text_tex;
layout(binding=12) uniform sampler   u_track_text_tex_smp;
layout(binding=16) uniform texture2D u_text_data;
layout(binding=13) uniform sampler   u_text_data_smp;
#define _stvis_text_data sampler2D(u_text_data, u_text_data_smp)

// @stvis_common

// Offscreen FBO sampling: normalizes the Metal, WebGPU, DirectX and Vulkan (STVIS_SPIRV, stvis-pack defines it) top-left origin vs GL/GLES3 bottom-left origin.
vec4 _stvis_sample_target(texture2D t, sampler s, vec2 uv) {
#if defined(SOKOL_MSL) || defined(SOKOL_METAL) || defined(SOKOL_WGSL) || defined(SOKOL_HLSL) || defined(STVIS_SPIRV)
    uv.y = 1.0 - uv.y;
#endif
    return textureLod(sampler2D(t, s), uv, 0.0);
}

// Static image sampling (row 0 = top on all backends; authored uv (0,0) = bottom-left).
vec4 _stvis_sample_image(texture2D t, sampler s, vec2 uv) {
    uv.y = 1.0 - uv.y;
    return textureLod(sampler2D(t, s), uv, 0.0);
}

#define stvis_sample_target(tex, uv) _stvis_sample_target(tex, tex##_smp, (uv))
#define stvis_sample_image(tex, uv)  _stvis_sample_image(tex, tex##_smp, (uv))

float _stvis_audio_row_v(float time_offset_sec) {
    float now_row = u_audio_ring.x;
    float total_rows = max(u_audio_ring.y, 1.0);
    float rows_per_sec = u_audio_ring.z;
    float ahead = u_audio_ring.w;
    float row_delta = clamp(time_offset_sec * rows_per_sec, -(total_rows - 1.0 - ahead), ahead);
    return fract((now_row + row_delta + 0.5) / total_rows);
}

float stvis_fft(float bin_0_to_1, float time_offset_sec) {
    float u = clamp(bin_0_to_1, 0.0, 1.0) * (255.0 / 512.0) + (0.5 / 512.0);
    float v = _stvis_audio_row_v(time_offset_sec);
    return textureLod(sampler2D(u_audio_tex, u_audio_tex_smp), vec2(u, v), 0.0).r;
}

float stvis_pcm(float x_0_to_1, float time_offset_sec) {
    float u = 0.5 + clamp(x_0_to_1, 0.0, 1.0) * (255.0 / 512.0) + (0.5 / 512.0);
    float v = _stvis_audio_row_v(time_offset_sec);
    return textureLod(sampler2D(u_audio_tex, u_audio_tex_smp), vec2(u, v), 0.0).r;
}

// Exact texel of a target read (integer coords, row 0 = the row a fragment at gl_FragCoord.y = 0.5 wrote).
#define stvis_fetch(tex, coord)     texelFetch(sampler2D(tex, tex##_smp), (coord), 0)
#define stvis_target_size(tex)      textureSize(sampler2D(tex, tex##_smp), 0)
