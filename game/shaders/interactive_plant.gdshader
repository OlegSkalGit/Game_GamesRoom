shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

global uniform vec3 sgt_player_position;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform bool use_albedo_tex = false;
uniform bool use_normal_tex = false;
uniform vec4 albedo_tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.42;
uniform float roughness_val : hint_range(0.0, 1.0) = 0.72;
uniform float wind_speed = 0.68;
uniform float wind_strength = 0.07;
uniform float bend_radius = 2.1;
uniform float bend_strength = 0.65;
uniform float mesh_height = 0.65;
uniform float sss_strength = 0.42;
uniform float max_draw_dist = 0.0;
uniform float fade_span = 10.0;

varying float v_tint;
varying float v_height_k;

void vertex() {
	vec3 inst_pos = MODEL_MATRIX[3].xyz;
	float cam_d = distance(inst_pos, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	float dist_k = (max_draw_dist > 0.1) ? clamp(1.0 - smoothstep(max_draw_dist - max(fade_span, 0.5), max_draw_dist, cam_d), 0.0, 1.0) : 1.0;
	if (dist_k <= 0.001) {
		VERTEX = vec3(0.0);
		v_tint = 0.0;
		v_height_k = 0.0;
	} else {
		if (dist_k < 0.999) {
			VERTEX *= dist_k;
		}
		v_tint = fract(sin(dot(inst_pos.xz, vec2(12.9898, 78.233))) * 43758.5453);
		float hk = clamp(VERTEX.y / max(mesh_height * max(dist_k, 0.01), 0.15), 0.0, 1.0);
		v_height_k = hk;
		float flex = hk * sqrt(hk) * dist_k;

		float t_w = TIME * wind_speed;
		float gust = sin(t_w + inst_pos.x * 0.32 + inst_pos.z * 0.24)
			+ 0.40 * cos(t_w * 1.6 + inst_pos.x * 0.75 - inst_pos.z * 0.58);
		vec3 world_disp = vec3(gust, 0.0, gust * 0.55) * (wind_strength * flex);

		vec2 inst_to_p = inst_pos.xz - sgt_player_position.xz;
		float quick_r = bend_radius + 2.2;
		if (abs(inst_pos.y - sgt_player_position.y) < 3.2 && dot(inst_to_p, inst_to_p) < quick_r * quick_r) {
			vec3 world_v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
			vec2 to_v = world_v.xz - sgt_player_position.xz;
			float dist_sq = dot(to_v, to_v);
			if (dist_sq < bend_radius * bend_radius) {
				float dist_xz = sqrt(dist_sq);
				float k = 1.0 - clamp(dist_xz / max(bend_radius, 0.1), 0.0, 1.0);
				float push = k * k * flex * bend_strength;
				vec2 dir_xz = dist_xz > 0.02 ? (to_v / dist_xz) : vec2(0.7, 0.7);
				float tremble = sin(TIME * 8.0 + inst_pos.x * 4.0) * 0.02 * k;
				world_disp.xz += dir_xz * (push + tremble);
				world_disp.y -= push * 0.35;
			}
		}

		vec3 rx = MODEL_MATRIX[0].xyz;
		vec3 ry = MODEL_MATRIX[1].xyz;
		vec3 rz = MODEL_MATRIX[2].xyz;
		VERTEX += vec3(
			dot(world_disp, rx) / max(dot(rx, rx), 0.0001),
			dot(world_disp, ry) / max(dot(ry, ry), 0.0001),
			dot(world_disp, rz) / max(dot(rz, rz), 0.0001)
		);
	}
}

void fragment() {
	vec4 base = albedo_tint;
	if (use_albedo_tex) {
		base *= texture(albedo_tex, UV);
	}
	if (alpha_cutoff > 0.01 && base.a < alpha_cutoff) {
		discard;
	}
	vec3 col = mix(base.rgb, base.rgb * vec3(0.86, 1.05, 0.83), v_tint * 0.30);
	float ao = mix(0.76, 1.06, v_height_k);
	ALBEDO = col * ao;
	ROUGHNESS = clamp(roughness_val + (v_tint - 0.5) * 0.12, 0.35, 0.95);
	SPECULAR = 0.18;
	if (use_normal_tex) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = 0.85;
	}
	BACKLIGHT = col * (sss_strength * (0.45 + 0.55 * v_height_k));
}
