shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// Ocean shader tuned to eliminate horizon Moire checkerboard patterns:
// - Non-orthogonal wave vectors fading smoothly with camera distance
// - Luminous turquoise shallow water, sapphire offshore, rolling white surf foam & Fresnel sky reflection
uniform float day_k = 1.0;
uniform vec3 horizon_tint = vec3(0.40, 0.72, 0.98);
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal_tex = false;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float cam_d = length(CAMERA_POSITION_WORLD - world_pos);
	float wave_fade = exp(-cam_d * 0.0018);
	float close_k = exp(-cam_d * 0.0055);
	vec2 p = world_pos.xz;
	float t = TIME * 0.38;

	float w1 = sin(dot(p, vec2(0.043, 0.039)) + t * 1.10);
	float w2 = cos(dot(p, vec2(-0.028, 0.061)) - t * 0.88);
	float w3 = sin(dot(p, vec2(0.097, -0.052)) + t * 1.45) * 0.35;
	vec2 dw = vec2((w1 + w3) * 0.048, (w2 - w3) * 0.048) * wave_fade;

	if (use_normal_tex && close_k > 0.04) {
		vec2 n1 = texture(normal_tex, p * 0.034 + vec2(t * 0.008, t * 0.005)).xy * 2.0 - 1.0;
		vec2 n2 = texture(normal_tex, vec2(p.x * 0.071 - p.y * 0.049, p.x * 0.049 + p.y * 0.071) - vec2(t * 0.006, -t * 0.008)).xy * 2.0 - 1.0;
		dw += (n1 + n2 * 0.65) * (0.12 * close_k);
	}
	vec3 wave_n = normalize(vec3(dw.x, 1.0, dw.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(wave_n, 0.0)).xyz);

	float offshore = clamp(COLOR.r, 0.0, 1.0);
	float shore_foam = clamp(COLOR.g, 0.0, 1.0);
	float surf_roll = sin(offshore * 54.0 - t * 0.95 + sin(dot(p, vec2(0.021, 0.019))) * 2.2) * 0.5 + 0.5;
	float shore_band = shore_foam * (0.35 + 0.65 * surf_roll) * (0.50 + 0.50 * close_k);
	float wave_crest = smoothstep(0.68, 1.25, w1 + w2) * 0.16 * wave_fade;

	vec3 col_shallow = vec3(0.05, 0.44, 0.56);
	vec3 col_mid = vec3(0.02, 0.22, 0.52);
	vec3 col_deep = vec3(0.01, 0.12, 0.36);
	vec3 base_col = mix(col_shallow, col_mid, smoothstep(0.0, 0.50, offshore));
	base_col = mix(base_col, col_deep, smoothstep(0.40, 1.0, offshore));

	if (offshore < 0.26 && close_k > 0.08) {
		float caust = pow(max(0.0, sin(dot(p, vec2(0.55, 0.25)) + t * 1.1) * cos(dot(p, vec2(-0.31, 0.62)) - t * 0.9)), 2.0);
		base_col += vec3(0.08, 0.22, 0.22) * caust * (1.0 - offshore / 0.26) * close_k * 0.40;
	}
	base_col += vec3(0.18, 0.24, 0.28) * (wave_crest + shore_band * 0.65);

	float light_k = mix(0.38, 0.82, clamp(day_k, 0.0, 1.0));
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.6);
	vec3 sky_ref = max(horizon_tint * 0.62, vec3(0.08, 0.18, 0.34));
	vec3 sea_col = mix(base_col * light_k, sky_ref, fresnel * 0.36);
	ALBEDO = sea_col;
	EMISSION = sea_col * mix(0.08, 0.0, clamp(day_k, 0.0, 1.0));
	ROUGHNESS = mix(0.28, 0.16, offshore) + shore_band * 0.24;
	SPECULAR = 0.35 * light_k;
	ALPHA = mix(0.56, 1.0, smoothstep(0.03, 0.20, offshore));
}
