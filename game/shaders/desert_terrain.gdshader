shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

// Photorealistic desert terrain shader tuned against Sahara, Monument Valley, Salar de Uyuni & Obsidian glass refs:
// - Single XZ projection on flat dunes (~85-90% of pixels), conditional slope strata on steep mesas
// - Dual-scale rotated anti-tiling + distance normal fade (zero stripes, zero pixel-dot glitter, zero Moire)
// - Sahara golden-ochre dunes, Monument Valley rust-red shale/sandstone bands, dark volcanic crater basalt,
//   Salar de Uyuni soft polygonal salt cracks (S, z > 0), dark iridescent obsidian-amethyst glass (NW, z < 0)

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

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_uv2 = UV2;
}

void fragment() {
	vec3 wn = normalize(v_wnrm);
	float cam_d = length(CAMERA_POSITION_WORLD - v_wpos);
	float detail_fade = exp(-cam_d * 0.0055);
	float macro_fade = exp(-cam_d * 0.00055);

	vec2 p = v_wpos.xz;
	vec2 uv_a = p * 0.062;
	vec2 uv_b = vec2(p.x * 0.017 - p.y * 0.012, p.x * 0.012 + p.y * 0.017);
	float anti_tile = 0.38 + 0.22 * sin(p.x * 0.011 + p.y * 0.009 + sin(p.y * 0.005) * 1.4);

	vec3 s_col = texture(sand_alb, uv_a).rgb;
	vec3 s_macro = texture(sand_alb, uv_b).rgb;
	s_col = mix(s_col, s_macro, clamp(anti_tile * macro_fade + smoothstep(180.0, 950.0, cam_d) * 0.58, 0.0, 0.85));
	// Shift raw beach sand slightly warmer toward Sahara golden amber-ochre
	s_col = mix(s_col, s_col * vec3(1.10, 0.90, 0.66), 0.42);

	float slope_w = smoothstep(0.16, 0.48, 1.0 - clamp(wn.y, 0.0, 1.0));
	float basalt_w = clamp(v_uv2.x, 0.0, 1.0);
	float salt_glass_w = clamp(v_uv2.y, 0.0, 1.0);
	float is_obsidian_glass = smoothstep(80.0, -220.0, v_wpos.z);

	vec3 n_ws_pert = vec3(0.0);
	if (detail_fade > 0.04) {
		// Soft domain-warped wind ripples (NO rigid parallel corrugated stripes!)
		vec2 sn = (texture(sand_nor, uv_a).xy * 2.0 - 1.0) * 0.30;
		float rip_fade = (1.0 - slope_w) * (1.0 - salt_glass_w * 0.95) * (1.0 - basalt_w * 0.85) * exp(-cam_d * 0.022);
		if (rip_fade > 0.02) {
			float warp = sin(p.x * 0.09 + p.y * 0.07) * 2.1 + cos(p.y * 0.14 - p.x * 0.06) * 1.3;
			float rp = dot(p, vec2(1.08, 0.54)) + warp;
			float rip_d = cos(rp) * 0.055 * rip_fade;
			n_ws_pert += vec3(sn.x + rip_d, 0.0, sn.y + rip_d * 0.52) * detail_fade;
		} else {
			n_ws_pert += vec3(sn.x, 0.0, sn.y) * detail_fade;
		}
	}

	vec3 base_col = s_col;
	float rough = 0.88;
	float spec = 0.24;
	float metal = 0.0;

	// Conditional Monument Valley cliff strata on steep slopes only (~10-15% of pixels)
	if (slope_w > 0.02) {
		vec3 r_aw = abs(wn);
		vec2 c_uv = (r_aw.x > r_aw.z) ? vec2(p.y * 0.036, v_wpos.y * 0.048) : vec2(p.x * 0.036, v_wpos.y * 0.048);
		vec3 r_col = texture(rock_alb, c_uv).rgb;
		float b1 = sin(v_wpos.y * 0.38 + r_col.r * 2.6);
		float b2 = cos(v_wpos.y * 0.95 - p.x * 0.015);
		float strata = 0.72 + 0.18 * b1 + 0.10 * b2;
		vec3 shale = vec3(0.46, 0.21, 0.16);
		vec3 sandstone = vec3(0.86, 0.44, 0.24);
		r_col *= mix(shale, sandstone, smoothstep(-0.35, 0.55, b1)) * strata * 1.18;
		base_col = mix(base_col, r_col, slope_w);
		rough = mix(rough, 0.93, slope_w);
		if (detail_fade > 0.04) {
			vec2 rn = (texture(rock_nor, c_uv).xy * 2.0 - 1.0) * 0.52 * slope_w * detail_fade;
			n_ws_pert += vec3(rn.x, 0.0, rn.y);
		}
	}

	// Dark volcanic basalt crater floor (Zone-777 UFO glows sharply against dark slate!)
	if (basalt_w > 0.02) {
		vec3 b_col = texture(basalt_alb, uv_a * 0.85).rgb * vec3(0.32, 0.34, 0.38);
		base_col = mix(base_col, b_col, basalt_w * 0.92);
		rough = mix(rough, 0.80, basalt_w);
		if (detail_fade > 0.04) {
			vec2 bn = (texture(basalt_nor, uv_a * 0.85).xy * 2.0 - 1.0) * 0.48 * basalt_w * detail_fade;
			n_ws_pert += vec3(bn.x, 0.0, bn.y);
		}
	}

	// South Salar de Uyuni white salt crust (soft albedo, ZERO blowout!) vs NW dark Obsidian-Amethyst Glass Desert
	if (salt_glass_w > 0.02) {
		vec2 cell_uv = p * 0.16;
		vec2 f = abs(fract(cell_uv) - 0.5);
		float edge = smoothstep(0.42, 0.485, max(f.x, f.y));
		vec3 salt_col = mix(vec3(0.76, 0.80, 0.86), vec3(0.58, 0.62, 0.68), edge * 0.45);
		vec3 obs_base = mix(vec3(0.16, 0.14, 0.28), vec3(0.28, 0.22, 0.46), 0.5 + 0.5 * sin(p.x * 0.045 - p.y * 0.038));
		vec3 sg_col = mix(salt_col, obs_base, is_obsidian_glass);
		base_col = mix(base_col, sg_col, salt_glass_w * 0.82);
		rough = mix(rough, mix(0.32, 0.28, is_obsidian_glass), salt_glass_w);
		spec = mix(spec, mix(0.46, 0.58, is_obsidian_glass), salt_glass_w);
		metal = mix(metal, mix(0.04, 0.20, is_obsidian_glass), salt_glass_w);
	}

	// Biome vertex color tint & baked crevice AO (clamped so sun never blows sand out to white)
	vec3 tint_c = mix(COLOR.rgb, vec3(0.88, 0.88, 0.94), is_obsidian_glass * salt_glass_w * 0.55);
	base_col *= tint_c;

	// Subtle macro shadow variation across dune ergs
	float macro_var = 0.91 + 0.09 * sin(p.x * 0.0085 - p.y * 0.0062);
	base_col *= macro_var;
	base_col = mix(base_col, vec3(0.82, 0.62, 0.40), sandstorm_k * 0.24);

	// Wet reflective beach sand near OCEAN_Y
	float wet_band = 1.0 - smoothstep(ocean_y - 0.15, ocean_y + 2.2, v_wpos.y);
	if (wet_band > 0.01 && cam_d < 1200.0) {
		base_col *= mix(1.0, 0.58, wet_band);
		rough = mix(rough, 0.16, wet_band);
		spec = mix(spec, 0.78, wet_band);
	}

	// Natural subtle sand sheen (NO dotted white pixel grid!)
	if (length(n_ws_pert) > 0.0001) {
		vec3 n_ws = normalize(wn + n_ws_pert);
		NORMAL = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);
	}

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	if (is_obsidian_glass > 0.2 && salt_glass_w > 0.2) {
		base_col += vec3(0.18, 0.34, 0.62) * fresnel * salt_glass_w * is_obsidian_glass * 0.28;
	}

	ALBEDO = clamp(base_col, vec3(0.02), vec3(0.82));
	ROUGHNESS = clamp(rough, 0.12, 0.96);
	METALLIC = metal;
	SPECULAR = spec;
}
