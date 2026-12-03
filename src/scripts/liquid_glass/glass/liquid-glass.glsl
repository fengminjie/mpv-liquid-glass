// Physical Liquid Glass shader for vo=gpu-next:
// Multi-scale true Gaussian soft-focus pyramid (MZG_CLEAR / MZG_REGULAR) + 270p frosted
// pyramid (MZG_C) + C1 convex-squircle Snell refraction with 5-tap edge AA footprint,
// RGB dispersion, pre-specular Adaptive Content Contrast (ACC), Schlick Fresnel rim
// reflection, smooth-min liquid fusion, scene-coloured reflections, and HDR preservation.
// Up to four rounded rectangles, in normalized video-rect coordinates.

//!PARAM mzg_on
//!TYPE DYNAMIC int
//!MINIMUM 0
//!MAXIMUM 1
0

//!PARAM mzg_strength
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
1.0

//!PARAM mzg_unit
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.0014

//!PARAM mzg_lens
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
1.0

//!PARAM mzg_shadow
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
1.0

//!PARAM mzg_tone
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
1.0

//!PARAM mzg_disp
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 2.0
0.75

//!PARAM mzg_fresnel
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.5
0.65

//!PARAM mzg_merge
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.50

//!PARAM mzg_lx
//!TYPE DYNAMIC float
//!MINIMUM -1.0
//!MAXIMUM 1.0
-0.55

//!PARAM mzg_ly
//!TYPE DYNAMIC float
//!MINIMUM -1.0
//!MAXIMUM 1.0
-0.83

//!PARAM mzg_hdr
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.0

//!PARAM mzg_blur
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.0

//!PARAM mzg_has_menu
//!TYPE DYNAMIC int
//!MINIMUM 0
//!MAXIMUM 1
0

//!PARAM mzg_soft
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.0

//!PARAM mzg_cg
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
1.0

//!PARAM mzg_sigma_c
//!TYPE DYNAMIC float
//!MINIMUM 0.2
//!MAXIMUM 6.0
1.0

//!PARAM mzg_sigma_r
//!TYPE DYNAMIC float
//!MINIMUM 0.2
//!MAXIMUM 10.0
2.5

//!PARAM mzg_vib_c
//!TYPE DYNAMIC float
//!MINIMUM 0.8
//!MAXIMUM 1.6
1.15

//!PARAM mzg_vib_r
//!TYPE DYNAMIC float
//!MINIMUM 0.8
//!MAXIMUM 1.6
1.20

//!PARAM mzg_refract
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 2.0
1.0

//!PARAM mzg_tint_r
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.09

//!PARAM mzg_tint_g
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.094

//!PARAM mzg_tint_b
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.11

//!PARAM mzg_tint_a
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.12

//!PARAM mzg_tint_a_m
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.24

//!PARAM mzg_aurora
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.0

//!PARAM mzg_light
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.0

//!PARAM mzg_0x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_0y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_0w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_0h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_0r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_0a
//!TYPE DYNAMIC float
1.0
//!PARAM mzg_0f
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_0g
//!TYPE DYNAMIC float
0.0

//!PARAM mzg_1x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_1y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_1w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_1h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_1r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_1a
//!TYPE DYNAMIC float
1.0
//!PARAM mzg_1f
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_1g
//!TYPE DYNAMIC float
0.0

//!PARAM mzg_2x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_2y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_2w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_2h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_2r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_2a
//!TYPE DYNAMIC float
1.0
//!PARAM mzg_2f
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_2g
//!TYPE DYNAMIC float
0.0

//!PARAM mzg_3x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_3y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_3w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_3h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_3r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_3a
//!TYPE DYNAMIC float
1.0
//!PARAM mzg_3f
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_3g
//!TYPE DYNAMIC float
0.0

//!PARAM mzg_acc
//!TYPE DYNAMIC int
//!MINIMUM 0
//!MAXIMUM 1
0
//!PARAM mzg_acc_mf
//!TYPE DYNAMIC int
//!MINIMUM 0
//!MAXIMUM 1
0
//!PARAM mzg_acc_pg
//!TYPE DYNAMIC int
//!MINIMUM 0
//!MAXIMUM 1
1
//!PARAM mzg_acc_pkr
//!TYPE DYNAMIC float
//!MINIMUM 0.30
//!MAXIMUM 0.95
0.65
//!PARAM mzg_acc_dbg
//!TYPE DYNAMIC int
//!MINIMUM 0
//!MAXIMUM 2
0
//!PARAM mzg_acc_lreq
//!TYPE DYNAMIC float
//!MINIMUM 0.02
//!MAXIMUM 0.50
0.1833
//!PARAM mzg_acc_max
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 0.95
0.85
//!PARAM mzg_acc_dz
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 0.20
0.03
//!PARAM mzg_acc_atk
//!TYPE DYNAMIC float
//!MINIMUM 0.01
//!MAXIMUM 1.0
0.28
//!PARAM mzg_acc_rel
//!TYPE DYNAMIC float
//!MINIMUM 0.01
//!MAXIMUM 1.0
0.09
//!PARAM mzg_acc_gen
//!TYPE DYNAMIC int
//!MINIMUM 0
//!MAXIMUM 65535
1
//!PARAM mzg_acc_es
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 2.0
0.00
//!PARAM mzg_acc_ee
//!TYPE DYNAMIC float
//!MINIMUM 0.05
//!MAXIMUM 3.0
0.45
//!PARAM mzg_acc_cf
//!TYPE DYNAMIC float
//!MINIMUM 2.0
//!MAXIMUM 32.0
10.0
//!PARAM mzg_acc_uw
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.90
//!PARAM mzg_acc_pw
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.65
//!PARAM mzg_acc_tgl
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 0.5
0.045
//!PARAM mzg_acc_tgh
//!TYPE DYNAMIC float
//!MINIMUM 0.05
//!MAXIMUM 1.0
0.22
//!PARAM mzg_acc_tll
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 0.5
0.025
//!PARAM mzg_acc_tlh
//!TYPE DYNAMIC float
//!MINIMUM 0.05
//!MAXIMUM 1.0
0.15
//!PARAM mzg_acc_ts
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 1.0
0.64
//!PARAM mzg_acc_fs
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 0.5
0.18
//!PARAM mzg_acc_mfmax
//!TYPE DYNAMIC float
//!MINIMUM 0.0
//!MAXIMUM 0.8
0.35
//!PARAM mzg_acc_mfr
//!TYPE DYNAMIC float
//!MINIMUM 0.5
//!MAXIMUM 5.0
1.50

//!PARAM mzg_c0x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c0y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c0w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c0h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c0r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c0s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c1x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c1y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c1w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c1h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c1r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c1s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c2x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c2y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c2w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c2h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c2r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c2s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c3x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c3y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c3w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c3h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c3r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c3s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c4x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c4y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c4w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c4h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c4r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c4s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c5x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c5y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c5w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c5h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c5r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c5s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c6x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c6y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c6w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c6h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c6r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c6s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c7x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c7y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c7w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c7h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c7r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c7s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c8x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c8y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c8w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c8h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c8r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c8s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c9x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c9y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c9w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c9h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c9r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c9s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c10x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c10y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c10w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c10h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c10r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c10s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c11x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c11y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c11w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c11h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c11r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c11s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c12x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c12y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c12w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c12h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c12r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c12s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c13x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c13y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c13w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c13h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c13r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c13s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c14x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c14y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c14w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c14h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c14r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c14s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c15x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c15y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c15w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c15h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c15r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c15s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c16x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c16y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c16w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c16h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c16r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c16s
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c17x
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c17y
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c17w
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c17h
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c17r
//!TYPE DYNAMIC float
0.0
//!PARAM mzg_c17s
//!TYPE DYNAMIC float
0.0

//!BUFFER MZG_ACC_STATE
//!VAR float acc_v[9216];
//!VAR float acc_t[9216];
//!VAR uint acc_g[9216];
//!STORAGE

//!HOOK OUTPUT
//!BIND HOOKED
//!SAVE MZG_A
//!WIDTH HOOKED.w 270 * HOOKED.h /
//!HEIGHT 270
//!WHEN mzg_on
//!DESC [Liquid Glass] glass: 13-tap downscale
// Constant-cost 13-tap CoD/Jimenez filter down to fixed 270 rows (4K-friendly)
vec4 hook() {
    vec2 t = max(HOOKED_size.y / 540.0, 1.0) * HOOKED_pt;
    vec3 a = HOOKED_tex(HOOKED_pos + t * vec2(-2.0,  2.0)).rgb;
    vec3 b = HOOKED_tex(HOOKED_pos + t * vec2( 0.0,  2.0)).rgb;
    vec3 c = HOOKED_tex(HOOKED_pos + t * vec2( 2.0,  2.0)).rgb;
    vec3 d = HOOKED_tex(HOOKED_pos + t * vec2(-2.0,  0.0)).rgb;
    vec3 e = HOOKED_tex(HOOKED_pos).rgb;
    vec3 f = HOOKED_tex(HOOKED_pos + t * vec2( 2.0,  0.0)).rgb;
    vec3 g = HOOKED_tex(HOOKED_pos + t * vec2(-2.0, -2.0)).rgb;
    vec3 h = HOOKED_tex(HOOKED_pos + t * vec2( 0.0, -2.0)).rgb;
    vec3 i = HOOKED_tex(HOOKED_pos + t * vec2( 2.0, -2.0)).rgb;
    vec3 j = HOOKED_tex(HOOKED_pos + t * vec2(-1.0,  1.0)).rgb;
    vec3 k = HOOKED_tex(HOOKED_pos + t * vec2( 1.0,  1.0)).rgb;
    vec3 l = HOOKED_tex(HOOKED_pos + t * vec2(-1.0, -1.0)).rgb;
    vec3 m = HOOKED_tex(HOOKED_pos + t * vec2( 1.0, -1.0)).rgb;
    vec3 r = e * 0.125 + (a + c + g + i) * 0.03125 + (b + d + f + h) * 0.0625 + (j + k + l + m) * 0.125;
    return vec4(r, 1.0);
}

//!HOOK OUTPUT
//!BIND MZG_A
//!SAVE MZG_B
//!WIDTH MZG_A.w
//!HEIGHT MZG_A.h
//!WHEN mzg_on
//!DESC [Liquid Glass] glass: horizontal blur
vec4 hook() {
    const float w[6] = float[6](0.13304, 0.23238, 0.13539, 0.05118, 0.01254, 0.00199);
    const float o[6] = float[6](0.0, 1.4584, 3.4040, 5.3518, 7.3029, 9.2582);
    vec4 c = MZG_A_tex(MZG_A_pos) * w[0];
    for (int i = 1; i < 6; i++) {
        vec2 d = vec2(o[i] * MZG_A_pt.x, 0.0);
        c += (MZG_A_tex(MZG_A_pos + d) + MZG_A_tex(MZG_A_pos - d)) * w[i];
    }
    return c;
}

//!HOOK OUTPUT
//!BIND MZG_B
//!SAVE MZG_C
//!WIDTH MZG_B.w
//!HEIGHT MZG_B.h
//!WHEN mzg_on
//!DESC [Liquid Glass] glass: vertical blur
vec4 hook() {
    const float w[6] = float[6](0.13304, 0.23238, 0.13539, 0.05118, 0.01254, 0.00199);
    const float o[6] = float[6](0.0, 1.4584, 3.4040, 5.3518, 7.3029, 9.2582);
    vec4 c = MZG_B_tex(MZG_B_pos) * w[0];
    for (int i = 1; i < 6; i++) {
        vec2 d = vec2(0.0, o[i] * MZG_B_pt.y);
        c += (MZG_B_tex(MZG_B_pos + d) + MZG_B_tex(MZG_B_pos - d)) * w[i];
    }
    return c;
}

//!HOOK OUTPUT
//!BIND HOOKED
//!SAVE MZG_H
//!WIDTH HOOKED.w 540 * HOOKED.h /
//!HEIGHT 540
//!WHEN mzg_on
//!DESC [Liquid Glass] glass: 540p soft-focus base
vec4 hook() {
    if (mzg_blur >= 0.74) return HOOKED_tex(HOOKED_pos);
    vec2 t = max(HOOKED_size.y / 1080.0, 0.5) * HOOKED_pt;
    vec3 e = HOOKED_tex(HOOKED_pos).rgb;
    vec3 a = HOOKED_tex(HOOKED_pos + t * vec2(-1.0, -1.0)).rgb;
    vec3 b = HOOKED_tex(HOOKED_pos + t * vec2( 1.0, -1.0)).rgb;
    vec3 c = HOOKED_tex(HOOKED_pos + t * vec2(-1.0,  1.0)).rgb;
    vec3 d = HOOKED_tex(HOOKED_pos + t * vec2( 1.0,  1.0)).rgb;
    return vec4(e * 0.50 + (a + b + c + d) * 0.125, 1.0);
}

//!HOOK OUTPUT
//!BIND MZG_H
//!SAVE MZG_CL_H
//!WIDTH MZG_H.w
//!HEIGHT MZG_H.h
//!WHEN mzg_on
//!DESC [Liquid Glass] glass: clear horizontal gaussian
vec4 hook() {
    if (mzg_blur >= 0.74) return MZG_H_tex(MZG_H_pos);
    float s1 = sqrt(max(mzg_sigma_c * mzg_sigma_c - 0.14, 0.01));
    float uv_per_osd = mzg_unit * (MZG_H_size.y / max(MZG_H_size.x, 1.0));
    float step_uv = 0.58 * s1 * uv_per_osd;
    vec3 acc = MZG_H_tex(MZG_H_pos).rgb;
    float wsum = 1.0;
    for (int i = 1; i <= 5; i++) {
        float x = float(i) * 0.58;
        float w = exp(-0.5 * x * x);
        vec2 d = vec2(float(i) * step_uv, 0.0);
        acc += (MZG_H_tex(clamp(MZG_H_pos + d, vec2(0.0), vec2(1.0))).rgb
              + MZG_H_tex(clamp(MZG_H_pos - d, vec2(0.0), vec2(1.0))).rgb) * w;
        wsum += 2.0 * w;
    }
    return vec4(acc / wsum, 1.0);
}

//!HOOK OUTPUT
//!BIND MZG_CL_H
//!SAVE MZG_CLEAR
//!WIDTH MZG_CL_H.w
//!HEIGHT MZG_CL_H.h
//!WHEN mzg_on
//!DESC [Liquid Glass] glass: clear vertical gaussian
vec4 hook() {
    if (mzg_blur >= 0.74) return MZG_CL_H_tex(MZG_CL_H_pos);
    float s1 = sqrt(max(mzg_sigma_c * mzg_sigma_c - 0.14, 0.01));
    float step_uv = 0.58 * s1 * mzg_unit;
    vec3 acc = MZG_CL_H_tex(MZG_CL_H_pos).rgb;
    float wsum = 1.0;
    for (int i = 1; i <= 5; i++) {
        float x = float(i) * 0.58;
        float w = exp(-0.5 * x * x);
        vec2 d = vec2(0.0, float(i) * step_uv);
        acc += (MZG_CL_H_tex(clamp(MZG_CL_H_pos + d, vec2(0.0), vec2(1.0))).rgb
              + MZG_CL_H_tex(clamp(MZG_CL_H_pos - d, vec2(0.0), vec2(1.0))).rgb) * w;
        wsum += 2.0 * w;
    }
    return vec4(acc / wsum, 1.0);
}

//!HOOK OUTPUT
//!BIND MZG_CLEAR
//!SAVE MZG_REG_H
//!WIDTH MZG_CLEAR.w
//!HEIGHT MZG_CLEAR.h
//!WHEN mzg_on
//!DESC [Liquid Glass] glass: regular incremental H gaussian
vec4 hook() {
    if (mzg_blur >= 0.74 || mzg_soft <= 0.001 || mzg_has_menu == 0) return MZG_CLEAR_tex(MZG_CLEAR_pos);
    float sd = sqrt(max(mzg_sigma_r * mzg_sigma_r - mzg_sigma_c * mzg_sigma_c, 0.01));
    float uv_per_osd = mzg_unit * (MZG_CLEAR_size.y / max(MZG_CLEAR_size.x, 1.0));
    float step_uv = 0.48 * sd * uv_per_osd;
    vec3 acc = MZG_CLEAR_tex(MZG_CLEAR_pos).rgb;
    float wsum = 1.0;
    for (int i = 1; i <= 6; i++) {
        float x = float(i) * 0.48;
        float w = exp(-0.5 * x * x);
        vec2 d = vec2(float(i) * step_uv, 0.0);
        acc += (MZG_CLEAR_tex(clamp(MZG_CLEAR_pos + d, vec2(0.0), vec2(1.0))).rgb
              + MZG_CLEAR_tex(clamp(MZG_CLEAR_pos - d, vec2(0.0), vec2(1.0))).rgb) * w;
        wsum += 2.0 * w;
    }
    return vec4(acc / wsum, 1.0);
}

//!HOOK OUTPUT
//!BIND MZG_REG_H
//!SAVE MZG_REGULAR
//!WIDTH MZG_REG_H.w
//!HEIGHT MZG_REG_H.h
//!WHEN mzg_on
//!DESC [Liquid Glass] glass: regular incremental V gaussian
vec4 hook() {
    if (mzg_blur >= 0.74 || mzg_soft <= 0.001 || mzg_has_menu == 0) return MZG_REG_H_tex(MZG_REG_H_pos);
    float sd = sqrt(max(mzg_sigma_r * mzg_sigma_r - mzg_sigma_c * mzg_sigma_c, 0.01));
    float step_uv = 0.48 * sd * mzg_unit;
    vec3 acc = MZG_REG_H_tex(MZG_REG_H_pos).rgb;
    float wsum = 1.0;
    for (int i = 1; i <= 6; i++) {
        float x = float(i) * 0.48;
        float w = exp(-0.5 * x * x);
        vec2 d = vec2(0.0, float(i) * step_uv);
        acc += (MZG_REG_H_tex(clamp(MZG_REG_H_pos + d, vec2(0.0), vec2(1.0))).rgb
              + MZG_REG_H_tex(clamp(MZG_REG_H_pos - d, vec2(0.0), vec2(1.0))).rgb) * w;
        wsum += 2.0 * w;
    }
    return vec4(acc / wsum, 1.0);
}

// ============================================================================
// Adaptive Content Contrast (ACC): Pre-composite luminance & texture analysis
// Runs before glass composite so specular/Fresnel highlights stay untouched
// and the luminance field spans the entire glass panel without inner seams.
// ============================================================================

//!HOOK OUTPUT
//!BIND MZG_H
//!BIND MZG_CLEAR
//!SAVE MZG_ACC_F
//!WIDTH 128
//!HEIGHT 72
//!WHEN mzg_on
//!DESC [Liquid Glass] acc: backdrop feature extract
vec3 acc_to_linear(vec3 c) {
    vec3 x = max(c, vec3(0.0));
    if (mzg_hdr >= 0.5) return x;
    vec3 lo = x / 12.92;
    vec3 hi = pow((x + 0.055) / 1.055, vec3(2.4));
    return mix(lo, hi, step(vec3(0.04045), x));
}

float acc_luma(vec2 uv) {
    const vec3 w = vec3(0.2126, 0.7152, 0.0722);
    vec2 suv = clamp(uv, vec2(0.0), vec2(1.0));
    vec3 src = (mzg_soft > 0.5) ? MZG_CLEAR_tex(suv).rgb : MZG_H_tex(suv).rgb;
    vec3 lin = acc_to_linear(src);
    float l = dot(lin, w);
    if (mzg_hdr >= 0.5) {
        l = l / (1.0 + max(l, 0.0));
    }
    return clamp(l, 0.0, 1.0);
}

vec4 hook() {
    if (mzg_acc == 0 || mzg_lens <= 0.001) return vec4(0.0);
    vec2 cell_uv = vec2(1.0 / 128.0, 1.0 / 72.0);
    vec2 step_uv = max(cell_uv * 0.33, MZG_CLEAR_pt);
    float l00 = acc_luma(MZG_CLEAR_pos + vec2(-step_uv.x, -step_uv.y));
    float l01 = acc_luma(MZG_CLEAR_pos + vec2( 0.0,       -step_uv.y));
    float l02 = acc_luma(MZG_CLEAR_pos + vec2( step_uv.x, -step_uv.y));
    float l10 = acc_luma(MZG_CLEAR_pos + vec2(-step_uv.x,  0.0));
    float l11 = acc_luma(MZG_CLEAR_pos);
    float l12 = acc_luma(MZG_CLEAR_pos + vec2( step_uv.x,  0.0));
    float l20 = acc_luma(MZG_CLEAR_pos + vec2(-step_uv.x,  step_uv.y));
    float l21 = acc_luma(MZG_CLEAR_pos + vec2( 0.0,        step_uv.y));
    float l22 = acc_luma(MZG_CLEAR_pos + vec2( step_uv.x,  step_uv.y));

    float sum_l = l00 + l01 + l02 + l10 + l11 + l12 + l20 + l21 + l22;
    float sum_l2 = l00*l00 + l01*l01 + l02*l02 + l10*l10 + l11*l11 + l12*l12 + l20*l20 + l21*l21 + l22*l22;
    float mean_l = sum_l / 9.0;
    float var_l = max(0.0, sum_l2 / 9.0 - mean_l * mean_l);
    float sigma = sqrt(var_l);

    float max_l = max(max(max(l00, l01), max(l02, l10)), max(max(l11, l12), max(max(l20, l21), l22)));
    float min_l = min(min(min(l00, l01), min(l02, l10)), min(min(l11, l12), min(min(l20, l21), l22)));
    float bright_cov = (step(0.25, l00) + step(0.25, l01) + step(0.25, l02)
                      + step(0.25, l10) + step(0.25, l11) + step(0.25, l12)
                      + step(0.25, l20) + step(0.25, l21) + step(0.25, l22)) / 9.0;

    float upper_l = clamp(max(mean_l + 1.28 * sigma, mix(mean_l, max_l, 0.50 + 0.50 * bright_cov)), 0.0, 1.0);

    float gx = (l02 + 2.0 * l12 + l22) - (l00 + 2.0 * l10 + l20);
    float gy = (l20 + 2.0 * l21 + l22) - (l00 + 2.0 * l01 + l02);
    float grad = clamp(0.25 * sqrt(gx * gx + gy * gy) + 0.50 * (max_l - min_l), 0.0, 1.0);
    return vec4(mean_l, upper_l, grad, max_l);
}

//!HOOK OUTPUT
//!BIND MZG_ACC_F
//!BIND MZG_ACC_STATE
//!SAVE MZG_ACC_S
//!COMPUTE 8 8 8 8
//!WIDTH 128
//!HEIGHT 72
//!WHEN mzg_on
//!DESC [Liquid Glass] acc: spatial & temporal smooth
void hook() {
    ivec2 pos = ivec2(gl_GlobalInvocationID.xy);
    if (pos.x >= 128 || pos.y >= 72) return;
    if (mzg_acc == 0 || mzg_lens <= 0.001) {
        imageStore(out_image, pos, vec4(0.0));
        return;
    }

    vec2 inv = vec2(1.0 / 128.0, 1.0 / 72.0);
    vec2 uv = (vec2(pos) + 0.5) * inv;

    // 13-tap panel-smooth spatial neighborhood (~45-60 px span at 1080p for continuous luminance field)
    vec4 s0  = MZG_ACC_F_tex(uv);
    vec4 sx1 = MZG_ACC_F_tex(clamp(uv + vec2( inv.x, 0.0), vec2(0.0), vec2(1.0)));
    vec4 sx2 = MZG_ACC_F_tex(clamp(uv + vec2(-inv.x, 0.0), vec2(0.0), vec2(1.0)));
    vec4 sy1 = MZG_ACC_F_tex(clamp(uv + vec2(0.0,  inv.y), vec2(0.0), vec2(1.0)));
    vec4 sy2 = MZG_ACC_F_tex(clamp(uv + vec2(0.0, -inv.y), vec2(0.0), vec2(1.0)));
    vec4 sd1 = MZG_ACC_F_tex(clamp(uv + vec2( inv.x,  inv.y), vec2(0.0), vec2(1.0)));
    vec4 sd2 = MZG_ACC_F_tex(clamp(uv + vec2(-inv.x,  inv.y), vec2(0.0), vec2(1.0)));
    vec4 sd3 = MZG_ACC_F_tex(clamp(uv + vec2( inv.x, -inv.y), vec2(0.0), vec2(1.0)));
    vec4 sd4 = MZG_ACC_F_tex(clamp(uv + vec2(-inv.x, -inv.y), vec2(0.0), vec2(1.0)));
    vec4 sx3 = MZG_ACC_F_tex(clamp(uv + vec2( 2.0 * inv.x, 0.0), vec2(0.0), vec2(1.0)));
    vec4 sx4 = MZG_ACC_F_tex(clamp(uv + vec2(-2.0 * inv.x, 0.0), vec2(0.0), vec2(1.0)));
    vec4 sy3 = MZG_ACC_F_tex(clamp(uv + vec2(0.0,  2.0 * inv.y), vec2(0.0), vec2(1.0)));
    vec4 sy4 = MZG_ACC_F_tex(clamp(uv + vec2(0.0, -2.0 * inv.y), vec2(0.0), vec2(1.0)));

    vec4 avg = s0 * 0.16
             + (sx1 + sx2 + sy1 + sy2) * 0.10
             + (sd1 + sd2 + sd3 + sd4) * 0.06
             + (sx3 + sx4 + sy3 + sy4) * 0.05;
    float local_upper = max(s0.g, max(max(sx1.g, sx2.g), max(sy1.g, sy2.g)));
    float local_max = max(s0.a, max(max(sx1.a, sx2.a), max(sy1.a, sy2.a)));
    float mean_l = avg.r;
    float upper_l = mix(avg.g, local_upper, 0.45);
    float max_l = mix(avg.a, local_max, 0.55);
    float grad = avg.b;

    float l_target = clamp(max(
        mix(mean_l, upper_l, mzg_acc_uw),
        mix(mean_l, max_l, mzg_acc_pw)
    ), 0.0, 1.0);

    float t_target = smoothstep(mzg_acc_tgl, mzg_acc_tgh, grad)
                   * smoothstep(mzg_acc_tll, mzg_acc_tlh, upper_l)
                   * mzg_acc_ts;

    uint idx = uint(pos.y) * 128u + uint(pos.x);
    uint cur_gen = uint(mzg_acc_gen);
    float l_out = l_target;
    float t_out = t_target;
    if (acc_g[idx] != cur_gen) {
        acc_g[idx] = cur_gen;
        acc_v[idx] = l_target;
        acc_t[idx] = t_target;
    } else {
        float prev_l = acc_v[idx];
        float diff_l = l_target - prev_l;
        if (abs(diff_l) < mzg_acc_dz * 0.5 && l_target > 0.005) {
            l_out = prev_l;
        } else if (diff_l > 0.0) {
            l_out = prev_l + diff_l * mzg_acc_atk;
        } else {
            l_out = prev_l + diff_l * mzg_acc_rel;
        }
        acc_v[idx] = l_out;

        float prev_t = acc_t[idx];
        float diff_t = t_target - prev_t;
        if (abs(diff_t) < mzg_acc_dz && t_target > 0.005) {
            t_out = prev_t;
        } else if (diff_t > 0.0) {
            t_out = prev_t + diff_t * mzg_acc_atk;
        } else {
            t_out = prev_t + diff_t * mzg_acc_rel;
        }
        acc_t[idx] = t_out;
    }

    imageStore(out_image, pos, vec4(l_out, t_out, upper_l, grad));
}

//!HOOK OUTPUT
//!BIND HOOKED
//!BIND MZG_C
//!BIND MZG_CLEAR
//!BIND MZG_REGULAR
//!BIND MZG_ACC_S
//!WHEN mzg_on
//!DESC [Liquid Glass] glass: composite

struct MzgSurface {
    float distance_px;
    vec4 material;   // opacity during fades, menu weight, bezel width, picture-margin blend
    vec2 body_ray;   // displacement on the shallow inner face, in picture pixels
};

MzgSurface mzg_box(vec2 p, float x, float y, float w, float h, float r, float alpha, float menu) {
    vec2 half_size = 0.5 * vec2(w, h) * HOOKED_size;
    float short_half = min(half_size.x, half_size.y);
    float rad = min(r * HOOKED_size.y, short_half);
    vec2 to_center = vec2(x, y) * HOOKED_size + half_size - p;
    vec2 q = abs(to_center) - half_size + rad;
    float distance_px = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rad;
    // A video texture ends at the picture border. Gradually meet the OSD tint
    // on the other side, but only along borders that this surface crosses.
    float margin = 1e6;
    if (x < 0.0) margin = min(margin, p.x);
    if (y < 0.0) margin = min(margin, p.y);
    if (x + w > 1.0001) margin = min(margin, HOOKED_size.x - p.x);
    if (y + h > 1.0001) margin = min(margin, HOOKED_size.y - p.y);
    float feather = max(1.0, min(14.0 * mzg_unit * HOOKED_size.y, 0.45 * short_half));
    float bezel = min(0.70 * rad, 0.35 * short_half);
    float gain = min(0.025, 0.18 * rad / max(max(half_size.x, half_size.y), 1.0));
    return MzgSurface(distance_px, vec4(alpha, menu, bezel, 1.0 - smoothstep(0.0, feather, margin)), to_center * gain);
}

float mzg_smin(float a, float b, float k) {
    if (k <= 0.0001) return min(a, b);
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

// Blend the ray as well as the contour where the dock and volume surfaces join.
void mzg_accum(MzgSurface box, float merged, float k_merge, inout MzgSurface group, inout MzgSurface single) {
    if (merged > 0.5) {
        float weight = clamp(0.5 + 0.5 * (box.distance_px - group.distance_px) / max(k_merge, 1e-4), 0.0, 1.0);
        group.material = mix(box.material, group.material, weight);
        group.body_ray = mix(box.body_ray, group.body_ray, weight);
        group.distance_px = mzg_smin(group.distance_px, box.distance_px, k_merge);
    } else if (box.distance_px < single.distance_px) {
        single = box;
    }
}

MzgSurface mzg_surface(vec2 p, float k_merge) {
    MzgSurface group = MzgSurface(1e6, vec4(0.0), vec2(0.0));
    MzgSurface single = group;
    if (mzg_0w > 0.0) mzg_accum(mzg_box(p, mzg_0x, mzg_0y, mzg_0w, mzg_0h, mzg_0r, mzg_0a, mzg_0f), mzg_0g, k_merge, group, single);
    if (mzg_1w > 0.0) mzg_accum(mzg_box(p, mzg_1x, mzg_1y, mzg_1w, mzg_1h, mzg_1r, mzg_1a, mzg_1f), mzg_1g, k_merge, group, single);
    if (mzg_2w > 0.0) mzg_accum(mzg_box(p, mzg_2x, mzg_2y, mzg_2w, mzg_2h, mzg_2r, mzg_2a, mzg_2f), mzg_2g, k_merge, group, single);
    if (mzg_3w > 0.0) mzg_accum(mzg_box(p, mzg_3x, mzg_3y, mzg_3w, mzg_3h, mzg_3r, mzg_3a, mzg_3f), mzg_3g, k_merge, group, single);
    return group.distance_px < single.distance_px ? group : single;
}

float mzg_sdf(vec2 p, float k_merge) {
    return mzg_surface(p, k_merge).distance_px;
}

// C2-friendly convex bezel height profile (88% quartic squircle + 12% circular lens)
// so curvature merges smoothly into the flat center without a visible crease at t = 1.
float mzg_profile(float t) {
    float s = 1.0 - clamp(t, 0.0, 1.0);
    float sq = pow(max(1.0 - s * s * s * s, 0.0), 0.25);
    float ci = sqrt(max(1.0 - s * s, 0.0));
    return mix(sq, ci, 0.12);
}

// Optical backdrop sampler supporting 3 user-facing material modes with smooth transitions:
//   Liquid  (mzg_soft = 0, mzg_blur = 0.24): crisp original high-clarity liquid glass
//   Sheer   (mzg_soft = 1): true multi-scale Gaussian soft-focus (MZG_CLEAR / MZG_REGULAR)
//   Frosted (mzg_blur >= 0.75): heavy 270p pyramid MZG_C
vec3 mzg_sample(vec2 uv, float menu, float frosted_mix) {
    if (frosted_mix >= 0.999) return MZG_C_tex(uv).rgb;
    vec3 orig = mix(HOOKED_tex(uv).rgb, MZG_C_tex(uv).rgb, clamp(mzg_blur * 0.75, 0.0, 1.0));
    vec3 base = (mzg_soft <= 0.001)
        ? orig
        : mix(orig, mix(MZG_CLEAR_tex(uv).rgb, MZG_REGULAR_tex(uv).rgb, menu), clamp(mzg_soft, 0.0, 1.0));
    if (frosted_mix <= 0.001) return base;
    return mix(base, MZG_C_tex(uv).rgb, frosted_mix);
}

// Second-layer Control Material SDF evaluation (up to 18 rounded capsules in video space).
void mzg_ctrl_test(vec2 p, float x, float y, float w, float h, float r, float s,
                   inout float best_d, inout float best_s, inout float best_ny) {
    if (w <= 0.0 || h <= 0.0) return;
    vec2 half_sz = 0.5 * vec2(w, h) * HOOKED_size;
    float rad = min(r * HOOKED_size.y, min(half_sz.x, half_sz.y));
    vec2 center = vec2(x, y) * HOOKED_size + half_sz;
    vec2 dp = p - center;
    vec2 q = abs(dp) - half_sz + rad;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - rad;
    if (d < best_d) {
        best_d = d;
        best_s = s;
        best_ny = clamp(dp.y / max(half_sz.y, 1.0), -1.0, 1.0);
    }
}

void mzg_ctrl_eval(vec2 p, out float best_d, out float best_s, out float best_ny) {
    best_d = 1e6;
    best_s = 0.0;
    best_ny = 0.0;
    mzg_ctrl_test(p, mzg_c0x,  mzg_c0y,  mzg_c0w,  mzg_c0h,  mzg_c0r,  mzg_c0s,  best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c1x,  mzg_c1y,  mzg_c1w,  mzg_c1h,  mzg_c1r,  mzg_c1s,  best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c2x,  mzg_c2y,  mzg_c2w,  mzg_c2h,  mzg_c2r,  mzg_c2s,  best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c3x,  mzg_c3y,  mzg_c3w,  mzg_c3h,  mzg_c3r,  mzg_c3s,  best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c4x,  mzg_c4y,  mzg_c4w,  mzg_c4h,  mzg_c4r,  mzg_c4s,  best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c5x,  mzg_c5y,  mzg_c5w,  mzg_c5h,  mzg_c5r,  mzg_c5s,  best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c6x,  mzg_c6y,  mzg_c6w,  mzg_c6h,  mzg_c6r,  mzg_c6s,  best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c7x,  mzg_c7y,  mzg_c7w,  mzg_c7h,  mzg_c7r,  mzg_c7s,  best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c8x,  mzg_c8y,  mzg_c8w,  mzg_c8h,  mzg_c8r,  mzg_c8s,  best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c9x,  mzg_c9y,  mzg_c9w,  mzg_c9h,  mzg_c9r,  mzg_c9s,  best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c10x, mzg_c10y, mzg_c10w, mzg_c10h, mzg_c10r, mzg_c10s, best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c11x, mzg_c11y, mzg_c11w, mzg_c11h, mzg_c11r, mzg_c11s, best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c12x, mzg_c12y, mzg_c12w, mzg_c12h, mzg_c12r, mzg_c12s, best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c13x, mzg_c13y, mzg_c13w, mzg_c13h, mzg_c13r, mzg_c13s, best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c14x, mzg_c14y, mzg_c14w, mzg_c14h, mzg_c14r, mzg_c14s, best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c15x, mzg_c15y, mzg_c15w, mzg_c15h, mzg_c15r, mzg_c15s, best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c16x, mzg_c16y, mzg_c16w, mzg_c16h, mzg_c16r, mzg_c16s, best_d, best_s, best_ny);
    mzg_ctrl_test(p, mzg_c17x, mzg_c17y, mzg_c17w, mzg_c17h, mzg_c17r, mzg_c17s, best_d, best_s, best_ny);
}

vec3 acc_srgb_to_lin(vec3 c) {
    vec3 x = max(c, vec3(0.0));
    if (mzg_hdr >= 0.5) return x;
    vec3 lo = x / 12.92;
    vec3 hi = pow((x + 0.055) / 1.055, vec3(2.4));
    return mix(lo, hi, step(vec3(0.04045), x));
}

vec3 acc_lin_to_srgb(vec3 lin) {
    vec3 x = max(lin, vec3(0.0));
    if (mzg_hdr >= 0.5) return x;
    vec3 lo = x * 12.92;
    vec3 hi = 1.055 * pow(x, vec3(1.0 / 2.4)) - 0.055;
    return clamp(mix(lo, hi, step(vec3(0.0031308), x)), 0.0, 1.0);
}

vec4 hook() {
    const vec3 luma = vec3(0.2126, 0.7152, 0.0722);
    vec4 c = HOOKED_tex(HOOKED_pos);
    vec2 p = HOOKED_pos * HOOKED_size;
    float u = max(mzg_unit * HOOKED_size.y, 0.25);
    float k_merge = 10.0 * u * mzg_merge;

    MzgSurface surface = mzg_surface(p, k_merge);
    vec4 material = surface.material;
    float d = surface.distance_px;
    float alpha = material.x, menu = material.y;
    if (d > 48.0 * u)
        return c;

    if (d > 0.0) {
        if (mzg_shadow > 0.0) {
            MzgSurface shadow_surface = mzg_surface(p - vec2(0.0, 8.0 * u), k_merge);
            float ds = max(shadow_surface.distance_px, 0.0) / (18.0 * u);
            float under = dot(MZG_C_tex(HOOKED_pos).rgb, luma);
            if (mzg_hdr >= 0.5) under = under / (1.0 + max(under, 0.0));
            float k = mzg_shadow * shadow_surface.material.x * mix(0.05, 0.14, smoothstep(0.15, 0.85, under));
            c.rgb *= 1.0 - k * exp(-0.5 * ds * ds);
        }
        if (d >= 0.5)
            return c;
    }

    float frosted_mix = smoothstep(0.35, 0.75, mzg_blur);
    float pure_liquid = (1.0 - clamp(mzg_soft, 0.0, 1.0)) * (1.0 - clamp(mzg_cg, 0.0, 1.0)) * (1.0 - frosted_mix) * mzg_lens;

    float bezel = max(material.z * (1.0 + 0.35 * mzg_lens) * (1.0 + 0.25 * menu), 0.5);
    float depth = max(-d, 0.0);
    float t_raw = depth / max(bezel, 1.0);
    float t = clamp(t_raw, 0.0, 1.0);
    vec2 n = vec2(0.0, -1.0);
    if (t_raw < 1.45 && mzg_lens > 0.0) {
        vec2 dx = vec2(1.0, 0.0);
        vec2 grad = vec2(mzg_sdf(p + dx, k_merge) - mzg_sdf(p - dx, k_merge),
                         mzg_sdf(p + dx.yx, k_merge) - mzg_sdf(p - dx.yx, k_merge));
        if (dot(grad, grad) > 1e-8) n = normalize(grad);
    }
    float slope_3d = 0.0;
    float h_prof = 1.0;
    if (t < 1.0 && mzg_refract > 0.001) {
        float xc = clamp(t, 0.025, 0.995);
        h_prof = mzg_profile(xc);
        float dt = 0.004;
        float dh_dt = (mzg_profile(min(xc + dt, 1.0)) - mzg_profile(max(xc - dt, 0.0))) / (2.0 * dt);
        // Smooth C2 shoulder feather so refraction slope eases cleanly to 0 at t = 1
        float shoulder = smoothstep(1.0, 0.62, t);
        slope_3d = clamp(abs(dh_dt) * 1.60 * mix(0.4, 1.25, clamp(mzg_refract, 0.0, 1.8)) * mix(1.0, shoulder, 0.35), 0.0, 3.8);
    }

    vec3 N3 = normalize(vec3(n * slope_3d, 1.0));
    vec3 R = refract(vec3(0.0, 0.0, -1.0), N3, 1.0 / 1.52);
    // Match the untouched picture at the silhouette before bending further into the glass.
    float edge_ease = smoothstep(0.0, 0.24, t);
    float slab = (1.7 * bezel) * (0.25 + 0.75 * h_prof) * edge_ease * mzg_refract;
    vec2 bend_v = (mzg_refract > 0.001) ? ((R.xy / max(-R.z, 0.12)) * slab * alpha * mzg_lens) : vec2(0.0);
    float bend_max = 1.6 * bezel;
    float bend_len = length(bend_v);
    if (bend_len > bend_max)
        bend_v *= (bend_max / bend_len);

    // True single-scale Gaussian soft-focus for Sheer; crisp original glass for Liquid; heavy MZG_C for Frosted.
    vec2 face = p + surface.body_ray * (smoothstep(0.0, 1.25, t_raw) * alpha * mzg_lens * mzg_refract);
    vec2 q0 = clamp((face + bend_v) / HOOKED_size, vec2(0.0), vec2(1.0));
    vec3 g;
    float tap_blend = smoothstep(0.15 * u, 1.60 * u, bend_len);
    if (mzg_lens > 0.0 && tap_blend > 0.001) {
        vec2 tang = vec2(n.y, -n.x) * (bend_len * tap_blend);
        float rs = (0.04 + 0.07 * (1.0 - t)) * tap_blend;
        const float lat[5] = float[5](-0.36, 0.18, 0.0, -0.18, 0.36);
        const float wts[5] = float[5](0.14, 0.22, 0.28, 0.22, 0.14);
        float d_off = 0.18 * mzg_disp * tap_blend;
        g = vec3(0.0);
        for (int i = 0; i < 5; i++) {
            float rad = 1.0 + float(i - 2) * rs;
            vec2 step_v = bend_v * rad + tang * lat[i];
            vec2 qR = clamp((face + step_v * (1.0 - d_off)) / HOOKED_size, vec2(0.0), vec2(1.0));
            vec2 qG = clamp((face + step_v) / HOOKED_size, vec2(0.0), vec2(1.0));
            vec2 qB = clamp((face + step_v * (1.0 + d_off)) / HOOKED_size, vec2(0.0), vec2(1.0));
            g += wts[i] * vec3(
                mzg_sample(qR, menu, frosted_mix).r,
                mzg_sample(qG, menu, frosted_mix).g,
                mzg_sample(qB, menu, frosted_mix).b
            );
        }
    } else {
        g = mzg_sample(q0, menu, frosted_mix);
    }

    // Wider diffusion for frosted materials and accessibility modes.
    float ring_w = smoothstep(0.35, 1.0, mzg_blur) * 0.85;
    if (ring_w > 0.01) {
        vec3 ring = vec3(0.0);
        for (int i = 0; i < 8; i++) {
            float an = 0.7854 * float(i) + 0.3927;
            ring += MZG_C_tex(clamp(q0 + vec2(cos(an), sin(an)) * 4.5 * MZG_C_pt, vec2(0.0), vec2(1.0))).rgb;
        }
        g = mix(g, (g + ring) / 9.0, ring_w);
    }

    // Meter ambient light from heavy pyramid.
    vec2 o = 10.0 * MZG_C_pt;
    vec3 surround = (MZG_C_tex(q0).rgb
                   + MZG_C_tex(clamp(q0 + vec2(o.x, 0.0), vec2(0.0), vec2(1.0))).rgb
                   + MZG_C_tex(clamp(q0 - vec2(o.x, 0.0), vec2(0.0), vec2(1.0))).rgb
                   + MZG_C_tex(clamp(q0 + vec2(0.0, o.y), vec2(0.0), vec2(1.0))).rgb
                   + MZG_C_tex(clamp(q0 - vec2(0.0, o.y), vec2(0.0), vec2(1.0))).rgb) / 5.0;

    // Role-calibrated Vibrancy (HDR-safe upper range)
    float l = dot(g, luma);
    float vib = mix(mix(mzg_vib_c, mzg_vib_r, menu), 1.0, frosted_mix);
    if (mzg_hdr >= 0.5) {
        g = max(mix(vec3(l), g, vib), vec3(0.0));
    } else {
        g = clamp(mix(vec3(l), g, vib), 0.0, 1.0);
    }

    // Contrast-adaptive luminous glass tone:
    // Pure Liquid mode removes dark scrims completely and keeps a bright crystal lift;
    // Frosted / Sheer modes retain adaptive scrim behavior.
    float under = dot(surround, luma);
    float under_c = (mzg_hdr >= 0.5) ? (under / (1.0 + max(under, 0.0))) : clamp(under, 0.0, 1.0);
    if (mzg_tone > 0.001) {
        float legacy_scrim_w = ((mzg_acc > 0 && mzg_lens > 0.001) ? frosted_mix : 1.0) * (1.0 - pure_liquid);
        float scrim = (mix(0.0, 0.12, mzg_light) + 0.58 * smoothstep(0.62, 0.96, under_c)) * legacy_scrim_w;
        float crystal_lift = mix(0.030, 0.048, pure_liquid);
        g = g * (1.0 - mzg_tone * scrim) + mzg_tone * crystal_lift * (1.0 - under_c * 0.72) * vec3(0.95, 0.98, 1.0);
    }

    // Per-role optical body tint (Liquid Clear 12%, Liquid Regular 24%, Frosted 52%)
    vec3 tint_col = vec3(mzg_tint_r, mzg_tint_g, mzg_tint_b);
    float ag = 0.0;
    if (mzg_aurora > 0.001) {
        float w1 = 0.5 + 0.5 * sin(HOOKED_pos.x * 4.4 + HOOKED_pos.y * 3.1);
        float w2 = 0.5 + 0.5 * cos(HOOKED_pos.x * 2.7 - HOOKED_pos.y * 4.2);
        ag = clamp(0.62 * w1 + 0.38 * w2, 0.0, 1.0);
        vec3 aur_a = vec3(0.49, 0.23, 0.93);
        vec3 aur_b = vec3(0.22, 0.74, 0.97);
        vec3 aur_c = vec3(0.20, 0.85, 0.72);
        vec3 aur = mix(mix(aur_a, aur_b, smoothstep(0.0, 0.65, ag)), aur_c, smoothstep(0.45, 1.0, ag));
        tint_col = mix(tint_col, aur, 0.68 * mzg_aurora);
    }
    float base_tint_a = mix(mzg_tint_a, mzg_tint_a_m, menu);
    float tint_amt = clamp(base_tint_a + mzg_aurora * 0.14, 0.0, 1.0);
    g = mix(g, tint_col, tint_amt);
    if (mzg_light > 0.001) {
        float lum_boost = mzg_light * 0.11 * (1.0 - under_c * 0.65);
        g = mix(g, vec3(0.88, 0.94, 1.0), lum_boost);
    }

    // Pre-specular Adaptive Content Contrast (ACC) & Dual-Layer Control Glass:
    //   - In Sheer mode (mzg_soft > 0): smooth panel-wide pre-specular ACC over soft-focus body.
    //   - In Liquid mode (mzg_cg > 0): non-control areas stay 100% pure high-clarity liquid glass;
    //     control capsules receive a lightweight second glass layer (local soft-focus on noisy
    //     textures, linear ACC dimming, subtle 0.06 tint/rim, and 0.08 top specular — NO double refraction).
    float acc_comp_dbg = 0.0;
    vec4 acc_s = vec4(0.0);
    float acc_mask = 0.0;
    if (mzg_acc > 0 && mzg_lens > 0.001 && frosted_mix < 0.99) {
        float panel_weight = clamp(mzg_soft, 0.0, 1.0);
        float cg_weight = clamp(mzg_cg, 0.0, 1.0);

        float ctrl_d = 1e6;
        float ctrl_style = 0.0;
        float ctrl_ny = 0.0;
        float ctrl_mask = 0.0;
        if (cg_weight > 0.001) {
            mzg_ctrl_eval(p, ctrl_d, ctrl_style, ctrl_ny);
            float cg_feather = (ctrl_style >= 0.5) ? max(2.0 * u, 1.0) : max(8.0 * u, 2.0);
            float cg_edge = smoothstep(0.05, 0.45, t_raw);
            ctrl_mask = (1.0 - smoothstep(-cg_feather, cg_feather, ctrl_d)) * cg_edge * alpha * mzg_lens * (1.0 - frosted_mix) * cg_weight;
        }

        float panel_edge = smoothstep(mzg_acc_es, max(mzg_acc_ee, 0.05), t);
        float panel_mask = clamp(panel_edge * alpha * mzg_lens * (1.0 - frosted_mix) * panel_weight, 0.0, 1.0);
        acc_mask = clamp(max(panel_mask, ctrl_mask), 0.0, 1.0);

        if (acc_mask > 0.0005) {
            acc_s = MZG_ACC_S_tex(HOOKED_pos);
            float tint_lin_luma = dot(acc_srgb_to_lin(tint_col), luma);
            float l_post = mix(acc_s.r, tint_lin_luma, tint_amt);
            float a_luma = (l_post > mzg_acc_lreq)
                ? clamp(1.0 - mzg_acc_lreq / max(l_post, 1e-4), 0.0, mzg_acc_max)
                : 0.0;
            float a_tex = acc_s.g;
            float comp_temporal = clamp(max(a_luma, a_tex) + mzg_acc_fs * min(a_luma, a_tex), 0.0, mzg_acc_max);

            vec3 base_lin = acc_srgb_to_lin(g);
            vec3 tint_lin = acc_srgb_to_lin(tint_col);

            // 1) Sheer panel-wide path (preserves verified Scheme A- quality + optional micro-frost)
            vec3 out_lin = base_lin;
            if (panel_mask > 0.0005) {
                vec3 p_lin = base_lin;
                if (mzg_acc_mf > 0) {
                    float tex_gate_p = smoothstep(mzg_acc_tgl, mzg_acc_tgh, acc_s.a);
                    float mf = tex_gate_p * mzg_acc_mfmax * panel_mask;
                    if (mf > 0.001) {
                        vec3 softer = acc_srgb_to_lin(MZG_REGULAR_tex(q0).rgb);
                        p_lin = mix(p_lin, mix(softer, tint_lin, tint_amt), mf);
                    }
                }
                float comp_p = comp_temporal * panel_mask;
                if (mzg_acc_pg > 0 && mzg_hdr < 0.5) {
                    float pixel_luma = dot(p_lin, luma);
                    float knee = mzg_acc_lreq * mzg_acc_pkr;
                    if (pixel_luma > knee) {
                        float headroom = max(mzg_acc_lreq - knee, 0.01);
                        float excess = pixel_luma - knee;
                        float l_target = knee + headroom * (excess / (excess + headroom));
                        float a_pixel = clamp(1.0 - l_target / max(pixel_luma, 1e-4), 0.0, mzg_acc_max);
                        comp_p = max(comp_p, a_pixel * panel_mask);
                    }
                }
                p_lin *= (1.0 - clamp(comp_p, 0.0, mzg_acc_max));
                out_lin = p_lin;
                acc_comp_dbg = max(acc_comp_dbg, comp_p);
            }

            // 2) Dual-Layer Control Glass path (active inside control capsules in Liquid mode)
            if (ctrl_mask > 0.0005) {
                vec3 c_lin = base_lin;
                float has_chrome = step(0.5, ctrl_style);

                // Refraction-aligned local soft-focus triggered only on complex/noisy backdrops
                float tex_gate = smoothstep(mzg_acc_tgl, mzg_acc_tgh, acc_s.a);
                float blur_w = tex_gate * 0.35;
                if (blur_w > 0.001) {
                    vec3 soft_lin = acc_srgb_to_lin(mix(MZG_CLEAR_tex(q0).rgb, tint_col, tint_amt));
                    c_lin = mix(c_lin, soft_lin, blur_w);
                }

                // Subtle 6% second-layer glass body tint (controls with visible glass pill only)
                if (has_chrome > 0.5) {
                    c_lin = mix(c_lin, tint_lin, 0.06);
                }

                // Linear-space adaptive luminance dimming + SDR soft-knee pixel guard
                float comp_c = comp_temporal;
                if (mzg_acc_pg > 0 && mzg_hdr < 0.5) {
                    float pixel_luma = dot(c_lin, luma);
                    float knee = mzg_acc_lreq * mzg_acc_pkr;
                    if (pixel_luma > knee) {
                        float headroom = max(mzg_acc_lreq - knee, 0.01);
                        float excess = pixel_luma - knee;
                        float l_target = knee + headroom * (excess / (excess + headroom));
                        float a_pixel = clamp(1.0 - l_target / max(pixel_luma, 1e-4), 0.0, mzg_acc_max);
                        comp_c = max(comp_c, a_pixel);
                    }
                }
                comp_c = clamp(comp_c, 0.0, mzg_acc_max);
                c_lin *= (1.0 - comp_c);

                // Lightweight second-layer glass rim, top specular sheen, and hover/press feedback
                // Attenuates gracefully when strong bright-backdrop ACC dimming is active so text contrast stays >= 4.5:1.
                if (has_chrome > 0.5) {
                    float sheen_allow = 1.0 - smoothstep(0.30, 0.65, comp_c);
                    float rim_px = max(0.9 * u, 0.65);
                    float inner_rim = exp(-abs(ctrl_d + 0.55 * rim_px) / rim_px) * 0.06 * (0.25 + 0.75 * sheen_allow);
                    float top_spec = smoothstep(0.35, -0.95, ctrl_ny) * 0.045 * (0.45 + 0.55 * (1.0 - under_c)) * sheen_allow;
                    float interact = ((ctrl_style >= 2.5) ? 0.10 : ((ctrl_style >= 1.5) ? 0.055 : 0.0)) * sheen_allow;
                    float sheen = (inner_rim + top_spec + interact) * ((mzg_hdr >= 0.5) ? 0.65 : 1.0);
                    c_lin = mix(c_lin, vec3(1.0), clamp(sheen, 0.0, 0.22));
                }

                out_lin = mix(out_lin, c_lin, ctrl_mask);
                acc_comp_dbg = max(acc_comp_dbg, comp_c * ctrl_mask);
            }

            g = acc_lin_to_srgb(out_lin);
        }
    }

    // Sample the neighbouring scene across the extended inner shoulder (t_raw in [0, 1.45])
    // so Fresnel reflection and ambient glare merge seamlessly into the clear center.
    float fres = (0.04 + 0.96 * pow(max(1.0 - clamp(N3.z, 0.0, 1.0), 0.0), 3.0))
                 * smoothstep(1.25, 0.0, t_raw) * mzg_fresnel * alpha * mzg_lens;
    vec3 spec_col = vec3(1.0);
    float illumination = 0.0;
    if (mzg_lens > 0.0 && t_raw < 1.45) {
        vec2 rq = clamp((p + n * (depth * 1.6 + bezel * 0.38)) / HOOKED_size, vec2(0.0), vec2(1.0));
        vec3 env = mix(HOOKED_tex(rq).rgb, MZG_C_tex(rq).rgb, 0.35);
        float energy = dot(env, luma);
        if (mzg_hdr >= 0.5) energy /= 1.0 + max(energy, 0.0);
        illumination = mix(0.07, 1.0, smoothstep(0.02, 0.74, energy)) * (1.0 - smoothstep(0.55, 1.45, t_raw));
        spec_col = mix(env, vec3(1.0), 0.30);
        env = mix(env, vec3(1.0), 0.12 + 0.08 * mzg_light) * (1.05 + 0.05 * mzg_light);
        g = mix(g, env, clamp(fres * 0.80, 0.0, 0.62));
    }

    // Subtle refracted contact-edge separation (kept ultra-light in pure Liquid mode so edges stay bright)
    if (mzg_shadow > 0.0) {
        float contact_k = mix(0.22, 0.06, pure_liquid);
        float contact = exp(-depth / max(2.2 * u, 1.0)) * alpha * mzg_lens * contact_k * mzg_shadow;
        g *= 1.0 - contact;
    }

    // A fixed light models the bevel. Wide polished shoulder transition + crisp narrow outer specular rim.
    vec2 L = normalize(menu > 0.5 ? vec2(mzg_lx, mzg_ly) : vec2(-0.55, -0.83));
    float f_dir = dot(n, L);
    float glare_boost = ((mzg_hdr >= 0.5) ? 0.65 : 1.0) * illumination;

    float ang_glare = pow(max(f_dir, 0.0), 2.4) + 0.55 * pow(max(-f_dir, 0.0), 2.4);
    float geo_glare = exp(-depth / max(0.50 * bezel, 1.0)) * (1.0 - smoothstep(0.85, 1.45, t_raw));
    float gla = clamp(ang_glare * geo_glare * (0.65 + 0.15 * mzg_light) * alpha * mzg_lens * glare_boost, 0.0, 0.85);
    g = g * (1.0 + gla * 0.45) + spec_col * gla * 0.28;

    if (mzg_aurora > 0.001) {
        spec_col = mix(spec_col, mix(vec3(0.75, 0.60, 1.0), vec3(0.45, 0.95, 0.90), ag), mzg_aurora * 0.45);
    }
    float rim_ang = mix(0.08, 1.0, pow(abs(f_dir), 1.8)) * (f_dir >= 0.0 ? 1.0 : 0.60);
    float rim_w_sharp = max(0.80 * u, 0.65);
    float rim_x = (depth - 0.80 * u) / rim_w_sharp;
    float line = exp(-0.5 * rim_x * rim_x);
    g = mix(g, spec_col, clamp(line * rim_ang * (0.78 + 0.12 * mzg_light) * alpha * mzg_lens * glare_boost, 0.0, 0.88));

    if (mzg_acc_dbg == 1 && acc_mask > 0.001) {
        vec3 heat = mix(vec3(0.10, 0.85, 0.35), vec3(1.0, 0.82, 0.12), smoothstep(0.0, 0.45, acc_comp_dbg));
        heat = mix(heat, vec3(0.98, 0.22, 0.45), smoothstep(0.45, 0.85, acc_comp_dbg));
        g = mix(g, heat, acc_mask * 0.42);
    } else if (mzg_acc_dbg == 2 && acc_mask > 0.001) {
        g = mix(g, vec3(acc_s.r, acc_s.b, acc_s.a), acc_mask * 0.75);
    }

    if (material.w > 0.0) {
        vec3 backing = mix(c.rgb, tint_col, mix(0.78, 1.0, base_tint_a));
        g = mix(g, backing, material.w);
    }
    float m = clamp(0.5 - d, 0.0, 1.0) * mzg_strength * alpha;
    return vec4(mix(c.rgb, g, m), c.a);
}
