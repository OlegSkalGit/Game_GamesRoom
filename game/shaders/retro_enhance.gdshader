shader_type canvas_item;

// Universal retro video post-processing for all libretro cores (OpenGL 3 & Vulkan safe):
// mode 1 = Sharp Bilinear + subtle color/de-dither
// mode 2 = Smooth Scale2x/EPX-inspired diagonal edge smoothing + color/de-dither
// mode 3 = CRT scanlines + soft RGB aperture mask + subtle curvature + vignette
uniform int mode = 1;
uniform float dedither = 0.0;

vec3 _sample_dedither(sampler2D tex, vec2 uv, vec2 px, float k) {
	vec3 c = texture(tex, uv).rgb;
	if (k <= 0.001) {
		return c;
	}
	vec3 l = texture(tex, clamp(uv - vec2(px.x, 0.0), vec2(0.0), vec2(1.0))).rgb;
	vec3 r = texture(tex, clamp(uv + vec2(px.x, 0.0), vec2(0.0), vec2(1.0))).rgb;
	float edge_lr = length(l - r);
	float diff_c = length(c - 0.5 * (l + r));
	// Blend horizontal checkerboard dithering (e.g. Sega waterfalls/glass) without blurring sharp outlines
	float w = k * (1.0 - smoothstep(0.08, 0.34, edge_lr)) * smoothstep(0.04, 0.22, diff_c);
	return mix(c, mix(c, 0.5 * (l + r), 0.5), w);
}

vec3 _color_grade(vec3 c, float sat, float ctr) {
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, sat);
	c = (c - 0.5) * ctr + 0.5;
	return clamp(c, vec3(0.0), vec3(1.0));
}

bool _close_col(vec3 a, vec3 b) {
	vec3 d = abs(a - b);
	return (d.r * 0.30 + d.g * 0.59 + d.b * 0.11) < 0.085 && max(d.r, max(d.g, d.b)) < 0.16;
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 tex_sz = vec2(1.0) / max(px, vec2(1e-6));
	vec3 col;

	if (mode == 1) {
		// Sharp bilinear: snaps inside each texel center and anti-aliases only ~1 screen pixel across edges
		vec2 p = UV * tex_sz;
		vec2 ip = floor(p);
		vec2 f = p - ip - 0.5;
		vec2 fw = max(fwidth(p), vec2(1e-4));
		vec2 sharp_f = clamp(f / fw + 0.5, 0.0, 1.0);
		vec2 suv = (ip + sharp_f) * px;
		col = _sample_dedither(TEXTURE, clamp(suv, vec2(0.0), vec2(1.0)), px, dedither);
		col = _color_grade(col, 1.08, 1.04);
	} else if (mode == 2) {
		// Perceptual EPX/Scale2x corner smoothing: turns jagged diagonal staircases into crisp smooth curves
		vec2 p = UV * tex_sz;
		vec2 ip = floor(p);
		vec2 f = p - ip;
		vec2 cu = (ip + 0.5) * px;
		vec3 C = _sample_dedither(TEXTURE, clamp(cu, vec2(0.0), vec2(1.0)), px, dedither);
		vec3 n_col = texture(TEXTURE, clamp(cu + vec2(0.0, -px.y), vec2(0.0), vec2(1.0))).rgb;
		vec3 e_col = texture(TEXTURE, clamp(cu + vec2(px.x, 0.0), vec2(0.0), vec2(1.0))).rgb;
		vec3 w_col = texture(TEXTURE, clamp(cu + vec2(-px.x, 0.0), vec2(0.0), vec2(1.0))).rgb;
		vec3 s_col = texture(TEXTURE, clamp(cu + vec2(0.0, px.y), vec2(0.0), vec2(1.0))).rgb;
		bool wn = _close_col(w_col, n_col) && !_close_col(w_col, s_col) && !_close_col(n_col, e_col);
		bool ne = _close_col(n_col, e_col) && !_close_col(n_col, w_col) && !_close_col(e_col, s_col);
		bool ws = _close_col(w_col, s_col) && !_close_col(w_col, n_col) && !_close_col(s_col, e_col);
		bool se = _close_col(s_col, e_col) && !_close_col(s_col, w_col) && !_close_col(e_col, n_col);
		vec3 out_c = C;
		if (wn && f.x + f.y < 0.62) {
			out_c = mix(C, 0.5 * (w_col + n_col), smoothstep(0.62, 0.44, f.x + f.y));
		} else if (ne && (1.0 - f.x) + f.y < 0.62) {
			out_c = mix(C, 0.5 * (n_col + e_col), smoothstep(0.62, 0.44, (1.0 - f.x) + f.y));
		} else if (ws && f.x + (1.0 - f.y) < 0.62) {
			out_c = mix(C, 0.5 * (w_col + s_col), smoothstep(0.62, 0.44, f.x + (1.0 - f.y)));
		} else if (se && (1.0 - f.x) + (1.0 - f.y) < 0.62) {
			out_c = mix(C, 0.5 * (s_col + e_col), smoothstep(0.62, 0.44, (1.0 - f.x) + (1.0 - f.y)));
		}
		col = _color_grade(out_c, 1.10, 1.05);
	} else {
		// Subtle CRT curvature, de-dither, luminance-modulated scanlines, RGB phosphor mask & soft vignette
		vec2 cc = UV * 2.0 - 1.0;
		cc *= 1.0 + vec2(cc.y * cc.y, cc.x * cc.x) * 0.026;
		vec2 uv = cc * 0.5 + 0.5;
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
			col = vec3(0.0);
		} else {
			col = _sample_dedither(TEXTURE, uv, px, max(dedither, 0.16));
			float lum = dot(col, vec3(0.2126, 0.7152, 0.0722));
			float scan = 0.78 + 0.22 * sin(uv.y * tex_sz.y * PI * 2.0 - PI * 0.5);
			scan = mix(scan, 1.0, lum * 0.48);
			float m_phase = mod(floor(FRAGCOORD.x), 3.0);
			vec3 mask = (m_phase < 1.0) ? vec3(1.06, 0.94, 0.94) : ((m_phase < 2.0) ? vec3(0.94, 1.06, 0.94) : vec3(0.94, 0.94, 1.06));
			float vig = 1.0 - dot(cc * cc, vec2(0.10, 0.12));
			col = _color_grade(col * scan * mask * 1.20 * clamp(vig, 0.72, 1.0), 1.12, 1.06);
		}
	}

	COLOR = vec4(col, 1.0);
}
