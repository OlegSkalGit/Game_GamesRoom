shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

global uniform vec3 sgt_player_position;

uniform vec4 color_base : source_color = vec4(0.14, 0.28, 0.08, 1.0);
uniform vec4 color_tip : source_color = vec4(0.32, 0.48, 0.16, 1.0);
uniform vec4 color_flower : source_color = vec4(0.92, 0.86, 0.35, 1.0);
uniform float wind_speed = 0.72;
uniform float wind_strength = 0.09;
uniform float bend_radius = 2.0;
uniform float bend_strength = 0.62;
uniform float sss_strength = 0.45;
uniform bool is_grass_blade = true;
uniform bool is_cattail_reed = false;
uniform float max_draw_dist = 0.0;
uniform float fade_span = 10.0;

varying float v_height;
varying float v_tint;

void vertex() {
	v_height = clamp(1.0 - UV.y, 0.0, 1.0);
	vec3 inst_pos = MODEL_MATRIX[3].xyz;
	float cam_d = distance(inst_pos, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
	float dist_k = (max_draw_dist > 0.1) ? clamp(1.0 - smoothstep(max_draw_dist - max(fade_span, 0.5), max_draw_dist, cam_d), 0.0, 1.0) : 1.0;
	if (dist_k <= 0.001) {
		VERTEX = vec3(0.0);
		v_tint = 0.0;
	} else {
		if (dist_k < 0.999) {
			VERTEX *= dist_k;
		}
		v_tint = fract(sin(dot(inst_pos.xz, vec2(12.9898, 78.233))) * 43758.5453);

		float flex = (is_grass_blade ? (v_height * sqrt(v_height)) : (0.45 * v_height + 0.15)) * dist_k;
		float t_w = TIME * wind_speed;
		float gust = sin(t_w + inst_pos.x * 0.28 + inst_pos.z * 0.21)
			+ 0.45 * cos(t_w * 1.7 + inst_pos.x * 0.65 - inst_pos.z * 0.52);
		vec3 world_disp = vec3(gust, 0.0, gust * 0.55) * (flex * wind_strength);

		vec2 inst_to_p = inst_pos.xz - sgt_player_position.xz;
		float quick_r = bend_radius + 1.8;
		if (abs(inst_pos.y - sgt_player_position.y) < 3.0 && dot(inst_to_p, inst_to_p) < quick_r * quick_r) {
			vec3 world_v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
			vec2 to_v = world_v.xz - sgt_player_position.xz;
			float dist_sq = dot(to_v, to_v);
			if (dist_sq < bend_radius * bend_radius) {
				float dist_xz = sqrt(dist_sq);
				float k = 1.0 - clamp(dist_xz / max(bend_radius, 0.1), 0.0, 1.0);
				float push = k * k * flex * bend_strength;
				vec2 dir_xz = dist_xz > 0.02 ? (to_v / dist_xz) : vec2(0.7, 0.7);
				world_disp.xz += dir_xz * push;
				world_disp.y -= push * 0.30;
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
	vec3 col = mix(color_base.rgb, color_tip.rgb, v_height);
	col = mix(col, col * vec3(0.84, 0.98, 0.78), v_tint * 0.45);
	float rough = 0.72;
	if (is_cattail_reed && v_tint > 0.35 && v_height > 0.76 && v_height < 0.93) {
		col = vec3(0.24, 0.13, 0.07);
		rough = 0.88;
	} else if (is_grass_blade && v_tint > 0.91 && v_height > 0.72) {
		col = mix(col, color_flower.rgb, 0.85);
	}
	float ao = mix(0.68, 1.04, v_height);
	ALBEDO = col * ao;
	ROUGHNESS = rough;
	SPECULAR = 0.18;
	BACKLIGHT = col * (sss_strength * (0.45 + 0.55 * v_height));
}
