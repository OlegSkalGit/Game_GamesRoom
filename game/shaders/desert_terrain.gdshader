shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

// Photorealistic desert terrain shader tuned against Sahara, Monument Valley, Salar de Uyuni & Obsidian glass refs:
// - Silky golden-ochre Sahara sand with subtle high-freq micro-grain (no giant gravel pebbles/twigs!)
// - Organic domain-warped wind ripples fading smoothly with camera distance (zero stripes/Moire)
// - Warm triplanar Monument Valley terracotta/ochre sandstone strata on steep slopes
// - Deep scorched volcanic basalt inside Zone-777 UFO crater (no pale camo blobs!)
// - Organic Voronoi polygonal Salar de Uyuni salt crust (zero bathroom-tile square grid!)
// - Deep iridescent obsidian-amethyst glass desert in NW (no snowy pink blowout!)

uniform sampler2D sand_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D basalt_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D basalt_nor : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float ocean_y = 0.25;
uniform float sandstorm_k = 0.0;

varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec2 v_uv2;

float _hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 _hash22(vec2 p) {
	float n = sin(dot(p, vec2(127.1, 311.7)));
	float m = sin(dot(p, vec2(269.5, 183.3)));
	return fract(vec2(n, m) * 43758.5453);
}

// Fast 2D Voronoi edge distance for organic salt flat polygons & obsidian glass facets
float _voronoi_edge(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	vec2 mg, mr;
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = _hash22(n + g);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md) {
				md = d;
				mr = r;
				mg = g;
			}
		}
	}
	md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 o = _hash22(n + g);
			vec2 r = g + o - f;
			if (dot(mr - r, mr - r) > 0.0001) {
				md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return md;
}

float _snoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = _hash21(i);
	float b = _hash21(i + vec2(1.0, 0.0));
	float c = _hash21(i + vec2(0.0, 1.0));
	float d = _hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_uv2 = UV2;
}

void fragment() {
	vec3 wn = normalize(v_wnrm);
	float cam_d = length(CAMERA_POSITION_WORLD - v_wpos);
	float detail_fade = exp(-cam_d * 0.0065);
	float macro_fade = exp(-cam_d * 0.0005);

	vec2 p = v_wpos.xz;
	// Subtle fine-grain sand only (prevents coast_sand_01 pebbles/twigs from looking like giant mud blobs!)
	vec2 uv_fine = p * 0.24;
	vec2 uv_rot = vec2(p.x * 0.073 - p.y * 0.052, p.x * 0.052 + p.y * 0.073);
	float grain = _snoise(p * 0.55) * 0.5 + _snoise(p * 1.45) * 0.5;
	float macro_n = _snoise(p * 0.012) * 0.65 + _snoise(p * 0.036 + vec2(11.3, 4.7)) * 0.35;

	float raw_lum = dot(texture(sand_alb, uv_fine).rgb, vec3(0.30, 0.58, 0.12));
	float raw_lum2 = dot(texture(sand_alb, uv_rot).rgb, vec3(0.30, 0.58, 0.12));
	float sand_micro = mix(raw_lum, raw_lum2, 0.5);
	// Softly modulate rich golden-amber Sahara palette (avoids pale pastel cream blowout in noon sun!)
	vec3 sand_deep = vec3(0.56, 0.36, 0.17);
	vec3 sand_gold = vec3(0.76, 0.54, 0.28);
	vec3 s_col = mix(sand_deep, sand_gold, clamp(macro_n * 0.65 + grain * 0.28 + 0.12, 0.0, 1.0));
	s_col *= mix(0.84, 1.12, clamp((sand_micro - 0.32) * 1.45 + 0.5, 0.0, 1.0)) * mix(1.0, 0.94, 1.0 - macro_fade);

	float slope_w = smoothstep(0.10, 0.36, 1.0 - clamp(wn.y, 0.0, 1.0));
	float basalt_w = clamp(v_uv2.x, 0.0, 1.0);
	float salt_glass_w = clamp(v_uv2.y, 0.0, 1.0);
	float is_obsidian_glass = smoothstep(80.0, -220.0, v_wpos.z);

	vec3 n_ws_pert = vec3(0.0);
	if (detail_fade > 0.04) {
		vec2 sn = (texture(sand_nor, uv_fine).xy * 2.0 - 1.0) * 0.26;
		float rip_fade = (1.0 - slope_w) * (1.0 - salt_glass_w * 0.95) * (1.0 - basalt_w * 0.85) * exp(-cam_d * 0.015);
		if (rip_fade > 0.02) {
			// Domain-warped natural asymmetric desert wind ripples (crisp relief close-up, smooth far away)
			float warp = sin(p.x * 0.08 + p.y * 0.05) * 1.9 + cos(p.y * 0.11 - p.x * 0.06) * 1.2;
			float rp = dot(p, vec2(0.86, 0.46)) + warp;
			float s_rp = sin(rp);
			float rip_d = cos(rp) * (0.26 + 0.09 * s_rp) * rip_fade;
			// Brighten windward crests, shade slip-face troughs
			s_col *= (1.0 + s_rp * 0.065 * rip_fade);
			n_ws_pert += vec3(sn.x + rip_d, 0.0, sn.y + rip_d * 0.54) * detail_fade;
		} else {
			n_ws_pert += vec3(sn.x, 0.0, sn.y) * detail_fade;
		}
	}

	vec3 base_col = s_col;
	float rough = 0.92;
	float spec = 0.22;
	float metal = 0.0;

	// Warm Monument Valley triplanar cliff strata on steep walls & canyons
	if (slope_w > 0.02) {
		vec3 r_aw = abs(wn);
		vec2 c_uv = (r_aw.x > r_aw.z) ? vec2(p.y * 0.042, v_wpos.y * 0.056) : vec2(p.x * 0.042, v_wpos.y * 0.056);
		float r_lum = dot(texture(rock_alb, c_uv).rgb, vec3(0.30, 0.58, 0.12));
		float b1 = sin(v_wpos.y * 0.48 + r_lum * 3.2 + macro_n * 2.0);
		float b2 = cos(v_wpos.y * 1.25 - p.x * 0.018 + p.y * 0.014);
		float strata = 0.72 + 0.20 * b1 + 0.08 * b2;
		vec3 shale = vec3(0.46, 0.20, 0.12);
		vec3 ochre = vec3(0.76, 0.42, 0.22);
		vec3 cream = vec3(0.84, 0.62, 0.38);
		vec3 rock_pal = mix(shale, ochre, smoothstep(-0.5, 0.45, b1));
		rock_pal = mix(rock_pal, cream, smoothstep(0.62, 0.96, b2) * 0.55);
		vec3 r_col = rock_pal * mix(0.68, 1.24, r_lum) * strata;
		base_col = mix(base_col, r_col, slope_w);
		rough = mix(rough, 0.92, slope_w);
		if (detail_fade > 0.04) {
			vec2 rn = (texture(rock_nor, c_uv).xy * 2.0 - 1.0) * 0.52 * slope_w * detail_fade;
			float ledge_d = cos(v_wpos.y * 1.25) * 0.16 * slope_w * detail_fade;
			n_ws_pert += vec3(rn.x, ledge_d, rn.y);
		}
	}

	// Dark scorched volcanic basalt inside Zone-777 UFO crater (rich dark slate, no pale grey blowout!)
	if (basalt_w > 0.02) {
		float b_lum = dot(texture(rock_alb, p * 0.095).rgb, vec3(0.30, 0.58, 0.12));
		float b_ash = _snoise(p * 0.045);
		vec3 b_col = mix(vec3(0.06, 0.06, 0.08), vec3(0.16, 0.14, 0.13), clamp(b_lum * 1.25 + b_ash * 0.35, 0.0, 1.0));
		base_col = mix(base_col, b_col, basalt_w * 0.96);
		rough = mix(rough, 0.90, basalt_w);
		spec = mix(spec, 0.20, basalt_w);
		if (detail_fade > 0.04) {
			vec2 bn = (texture(rock_nor, p * 0.095).xy * 2.0 - 1.0) * 0.48 * basalt_w * detail_fade;
			n_ws_pert += vec3(bn.x, 0.0, bn.y);
		}
	}

	// South Salar de Uyuni organic Voronoi salt polygons vs NW dark Obsidian-Amethyst Glass Desert
	if (salt_glass_w > 0.02) {
		vec2 w_off = vec2(_snoise(p * 0.05), _snoise(p * 0.05 + vec2(5.2, 1.3))) * 0.35;
		float ridge = 0.0;
		float g_edge = 0.0;
		if (cam_d < 1100.0) {
			if (is_obsidian_glass < 0.98) {
				ridge = 1.0 - smoothstep(0.015, 0.085, _voronoi_edge(p * 0.14 + w_off));
			}
			if (is_obsidian_glass > 0.02) {
				g_edge = 1.0 - smoothstep(0.01, 0.07, _voronoi_edge(p * 0.09 + w_off * 0.6));
			}
		}
		// Linear-space albedos: true dark obsidian-amethyst glass (NW) & crisp sunlit Salar de Uyuni salt (S)
		vec3 salt_col = mix(vec3(0.46, 0.50, 0.56), vec3(0.22, 0.27, 0.34), ridge * 0.80);
		salt_col *= mix(0.94, 1.05, _snoise(p * 0.22));
		vec3 obs_base = mix(vec3(0.008, 0.006, 0.018), vec3(0.024, 0.014, 0.048), _snoise(p * 0.055));
		obs_base = mix(obs_base, vec3(0.11, 0.042, 0.20), g_edge * 0.72);
		vec3 sg_col = mix(salt_col, obs_base, is_obsidian_glass);
		base_col = mix(base_col, sg_col, salt_glass_w * 0.96);
		rough = mix(rough, mix(0.62, 0.36, is_obsidian_glass), salt_glass_w);
		spec = mix(spec, mix(0.30, 0.44, is_obsidian_glass), salt_glass_w);
		metal = mix(metal, mix(0.0, 0.08, is_obsidian_glass), salt_glass_w);
		if (detail_fade > 0.04) {
			float rf = mix(ridge * 0.22, g_edge * 0.28, is_obsidian_glass) * salt_glass_w * detail_fade;
			n_ws_pert += vec3(rf, 0.0, -rf * 0.6);
		}
	}

	// Soft biome vertex color tint (skip bright lilac tint on NW obsidian glass so it stays dark dramatic glass!)
	vec3 tint_c = mix(COLOR.rgb, vec3(0.92, 0.90, 0.95), salt_glass_w * (1.0 - is_obsidian_glass) * 0.45);
	tint_c = mix(tint_c, vec3(0.96, 0.92, 1.0), is_obsidian_glass * salt_glass_w * 0.92);
	tint_c = mix(tint_c, vec3(1.0, 0.96, 0.92), basalt_w * 0.72);
	base_col *= tint_c;

	// Subtle macro shadow variation across dune ergs
	float macro_var = 0.93 + 0.07 * sin(p.x * 0.0085 - p.y * 0.0062);
	base_col *= macro_var;
	base_col = mix(base_col, vec3(0.84, 0.64, 0.40), sandstorm_k * 0.24);

	// Warm bleached coral beach sand fading into glossy dark wet swash near OCEAN_Y
	float beach_band = (1.0 - smoothstep(ocean_y + 1.4, ocean_y + 15.0, v_wpos.y)) * (1.0 - basalt_w) * (1.0 - salt_glass_w);
	if (beach_band > 0.01) {
		base_col = mix(base_col, vec3(0.66, 0.54, 0.35), beach_band * 0.44);
	}
	float wet_band = 1.0 - smoothstep(ocean_y - 0.15, ocean_y + 2.2, v_wpos.y);
	if (wet_band > 0.01 && cam_d < 1400.0) {
		base_col *= mix(1.0, 0.54, wet_band);
		rough = mix(rough, 0.14, wet_band);
		spec = mix(spec, 0.80, wet_band);
	}

	if (length(n_ws_pert) > 0.0001) {
		vec3 n_ws = normalize(wn + n_ws_pert);
		NORMAL = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);
	}

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.6);
	if (is_obsidian_glass > 0.2 && salt_glass_w > 0.2) {
		base_col += vec3(0.28, 0.16, 0.52) * fresnel * salt_glass_w * is_obsidian_glass * 0.16;
	}

	ALBEDO = clamp(base_col, vec3(0.02), vec3(0.84));
	ROUGHNESS = clamp(rough, 0.12, 0.96);
	METALLIC = metal;
	SPECULAR = spec;
}
