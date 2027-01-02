shader_type canvas_item;

// Unified retro video enhancement for all libretro cores (OpenGL 3 / Vulkan / DirectX 12 safe):
// xBR-lite diagonal & slope smoothing + de-dither + subtle PVM/CRT warmth, scanlines & halation.
uniform float dedither = 0.12;

vec3 _tex(sampler2D t, vec2 uv) {
	return texture(t, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
}

float _y_luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

float _col_dist(vec3 a, vec3 b) {
	vec3 d = abs(a - b);
	float y = abs(_y_luma(a) - _y_luma(b));
	return y * 3.0 + d.r * 1.4 + d.g * 1.8 + d.b * 1.1;
}

vec3 _sample_dedither(sampler2D tex, vec2 uv, vec2 px, float k) {
	vec3 c = _tex(tex, uv);
	if (k <= 0.001) {
		return c;
	}
	vec3 l = _tex(tex, uv - vec2(px.x, 0.0));
	vec3 r = _tex(tex, uv + vec2(px.x, 0.0));
	float edge_lr = _col_dist(l, r);
	float diff_c = _col_dist(c, 0.5 * (l + r));
	float w = k * (1.0 - smoothstep(0.18, 0.85, edge_lr)) * smoothstep(0.10, 0.55, diff_c);
	return mix(c, 0.5 * (l + r), w * 0.65);
}

vec3 _color_grade(vec3 c, float sat, float ctr, float gamma_pow) {
	vec3 g = pow(max(c, vec3(0.0)), vec3(gamma_pow));
	float l = _y_luma(g);
	g = mix(vec3(l), g, sat);
	g = (g - 0.5) * ctr + 0.5;
	return clamp(g, vec3(0.0), vec3(1.0));
}

// Fast single-pass xBR-inspired diagonal & 2:1 slope reconstruction around texel center
vec3 _sample_xbr_lite(sampler2D tex, vec2 uv, vec2 px, vec2 tex_sz, float dk) {
	vec2 p = uv * tex_sz;
	vec2 ip = floor(p);
	vec2 f = p - ip - 0.5;
	vec2 cu = (ip + 0.5) * px;

	vec3 c_mid = _sample_dedither(tex, cu, px, dk);
	vec3 n1 = _tex(tex, cu + vec2(0.0, -px.y));
	vec3 s1 = _tex(tex, cu + vec2(0.0, px.y));
	vec3 w1 = _tex(tex, cu + vec2(-px.x, 0.0));
	vec3 e1 = _tex(tex, cu + vec2(px.x, 0.0));
	vec3 nw = _tex(tex, cu + vec2(-px.x, -px.y));
	vec3 ne = _tex(tex, cu + vec2(px.x, -px.y));
	vec3 sw = _tex(tex, cu + vec2(-px.x, px.y));
	vec3 se = _tex(tex, cu + vec2(px.x, px.y));

	float sx = (f.x >= 0.0) ? 1.0 : -1.0;
	float sy = (f.y >= 0.0) ? 1.0 : -1.0;
	vec2 qf = abs(f);

	vec3 q_h = (sx > 0.0) ? e1 : w1;
	vec3 q_v = (sy > 0.0) ? s1 : n1;
	vec3 q_oh = (sx > 0.0) ? w1 : e1;
	vec3 q_ov = (sy > 0.0) ? n1 : s1;
	vec3 q_d = (sx > 0.0) ? ((sy > 0.0) ? se : ne) : ((sy > 0.0) ? sw : nw);
	vec3 q_dh = (sx > 0.0) ? ((sy > 0.0) ? ne : se) : ((sy > 0.0) ? nw : sw);
	vec3 q_dv = (sx > 0.0) ? ((sy > 0.0) ? sw : nw) : ((sy > 0.0) ? se : ne);
	vec3 q_h2 = _tex(tex, cu + vec2(2.0 * sx * px.x, 0.0));
	vec3 q_v2 = _tex(tex, cu + vec2(0.0, 2.0 * sy * px.y));

	float d_keep = _col_dist(q_h, q_v);
	float d_cross = _col_dist(c_mid, q_d);
	float w_along = d_cross + _col_dist(q_ov, q_dv) + _col_dist(q_oh, q_dh);
	float w_across = d_keep * 2.0 + _col_dist(c_mid, q_h) * 0.35 + _col_dist(c_mid, q_v) * 0.35;

	vec3 edge_col = (_col_dist(c_mid, q_h) <= _col_dist(c_mid, q_v)) ? q_h : q_v;
	float diag_hit = smoothstep(0.06, 0.38, w_along - w_across) * (1.0 - smoothstep(0.45, 1.35, d_keep));

	float slope_h = (_col_dist(q_v, q_h2) < 0.35 && _col_dist(q_v, q_dv) > 0.35) ? 1.0 : 0.0;
	float slope_v = (_col_dist(q_h, q_v2) < 0.35 && _col_dist(q_h, q_dh) > 0.35) ? 1.0 : 0.0;

	vec2 fw = max(fwidth(p), vec2(0.04));
	float aa = max(fw.x, fw.y) * 1.15;
	float line_45 = qf.x + qf.y - 0.50;
	float line_h = qf.y + qf.x * 0.50 - 0.42;
	float line_v = qf.x + qf.y * 0.50 - 0.42;
	float blend = smoothstep(-aa, aa, line_45) * diag_hit;
	blend = max(blend, smoothstep(-aa, aa, line_h) * diag_hit * slope_h);
	blend = max(blend, smoothstep(-aa, aa, line_v) * diag_hit * slope_v);

	vec3 rounded = mix(c_mid, 0.5 * (q_h + q_v), blend * step(0.0, diag_hit - 0.01));
	rounded = mix(rounded, edge_col, blend * 0.35);

	vec2 frac_edge = clamp((qf - (0.5 - aa * 0.65)) / max(aa * 0.65, 1e-4), 0.0, 1.0);
	float card_blend = max(frac_edge.x, frac_edge.y) * (1.0 - diag_hit) * 0.45;
	vec3 card_col = (frac_edge.x >= frac_edge.y) ? q_h : q_v;
	return mix(rounded, mix(c_mid, card_col, 0.5), card_blend);
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 tex_sz = vec2(1.0) / max(px, vec2(1e-6));

	// Subtle CRT tube curvature + soft rounded bezel corners (no HUD distortion)
	vec2 cc = UV * 2.0 - 1.0;
	cc *= 1.0 + vec2(cc.y * cc.y, cc.x * cc.x) * 0.015;
	vec2 uv = cc * 0.5 + 0.5;
	vec2 edge = abs(cc) - vec2(0.968);
	float corner_d = length(max(edge, vec2(0.0)));
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0 || corner_d > 0.033) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		float bezel = 1.0 - smoothstep(0.026, 0.033, corner_d);

		// Base: smooth HD vector-like xBR-lite curves + horizontal de-dither
		vec3 base = _sample_xbr_lite(TEXTURE, uv, px, tex_sz, max(dedither, 0.12));

		// Best of CRT #1: gentle warm phosphor halation / soft glow on bright pixels
		vec3 bloom = (
			_tex(TEXTURE, uv + vec2(px.x * 1.1, 0.0)) +
			_tex(TEXTURE, uv - vec2(px.x * 1.1, 0.0)) +
			_tex(TEXTURE, uv + vec2(0.0, px.y * 0.8)) +
			_tex(TEXTURE, uv - vec2(0.0, px.y * 0.8)) +
			0.5 * _tex(TEXTURE, uv + vec2(px.x * 2.0, 0.0)) +
			0.5 * _tex(TEXTURE, uv - vec2(px.x * 2.0, 0.0)) +
			0.5 * _tex(TEXTURE, uv + vec2(px.x * 1.2, px.y * 0.9)) +
			0.5 * _tex(TEXTURE, uv - vec2(px.x * 1.2, px.y * 0.9))
		) / 6.0;
		vec3 glow = max(bloom - vec3(0.36), vec3(0.0)) * 0.32;
		vec3 src = clamp(base + glow, vec3(0.0), vec3(1.0));

		// Best of CRT #2: refined, non-darkening PVM scanlines modulated by luminance
		float lum = _y_luma(src);
		float scan_phase = sin(uv.y * tex_sz.y * PI * 2.0 - PI * 0.5);
		float scan = mix(0.84, 1.03, 0.5 + 0.5 * scan_phase);
		scan = mix(scan, 1.0, lum * 0.42);

		// Best of CRT #3: subtle moiré-free cosine aperture grille anchored to game pixels (4K-safe)
		float ph = uv.x * tex_sz.x * PI * 2.0;
		vec3 grille = vec3(
			cos(ph),
			cos(ph - 2.0943951),
			cos(ph - 4.1887902)
		);
		vec3 mask = mix(vec3(1.0), 1.0 + grille * 0.065, 1.0 - lum * 0.45);

		float vig = clamp(1.0 - dot(cc * cc, vec2(0.09, 0.11)), 0.80, 1.0);
		vec3 col = _color_grade(src * scan * mask * 1.09 * vig * bezel, 1.18, 1.06, 0.96);
		COLOR = vec4(col, 1.0);
	}
}
