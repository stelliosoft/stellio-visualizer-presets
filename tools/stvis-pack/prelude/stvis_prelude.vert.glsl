// stvis/1 vertex prelude: frame block at binding 0; the pass's target reads as u_vpass_0..3 (exact texels).
layout(binding=0) uniform stvis_vs_frame {
    vec4 _stvis_f[27];
};

layout(binding=11) uniform texture2D u_vpass_0;
layout(binding=12) uniform texture2D u_vpass_1;
layout(binding=13) uniform texture2D u_vpass_2;
layout(binding=14) uniform texture2D u_vpass_3;
layout(binding=17) uniform texture2D u_vtext_data;
layout(binding=11) uniform sampler   u_vpass_smp;
#define _stvis_text_data sampler2D(u_vtext_data, u_vpass_smp)

// @stvis_common

// Exact texel of a target read (integer coords, row 0 = the row a fragment at gl_FragCoord.y = 0.5 wrote).
#define stvis_fetch(tex, coord)     texelFetch(sampler2D(tex, u_vpass_smp), (coord), 0)
#define stvis_target_size(tex)      textureSize(sampler2D(tex, u_vpass_smp), 0)

// Nearest sample of a target read at uv (0,0) = bottom-left, as in fragment stvis_sample_target.
vec4 _stvis_vsample_target(texture2D t, vec2 uv) {
#if defined(SOKOL_MSL) || defined(SOKOL_METAL) || defined(SOKOL_WGSL) || defined(SOKOL_HLSL) || defined(STVIS_SPIRV)
    uv.y = 1.0 - uv.y;
#endif
    return textureLod(sampler2D(t, u_vpass_smp), uv, 0.0);
}
#define stvis_sample_target(tex, uv) _stvis_vsample_target(tex, (uv))
