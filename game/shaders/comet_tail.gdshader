shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

varying vec4 v_col;
varying float v_along;
varying float v_layer;
varying float v_phase;
varying float v_glow;

void vertex() {
	v_col = COLOR;
	v_along = clamp(VERTEX.y, 0.0, 1.0);
	v_layer = UV2.x;
	v_glow = INSTANCE_CUSTOM.b;
	v_phase = INSTANCE_CUSTOM.a;

	// Bend the long tail softly along the curved elliptical orbit (custom.r / .g store local XZ bend offsets)
	float bend_t = v_along * v_along;
	vec2 curve = (INSTANCE_CUSTOM.rg - vec2(0.5)) * 2.0 * 6.5;
	float mist_drift = sin(TIME * 2.7 - v_along * 6.2 + v_phase * 6.283) * 0.22 * v_along * (0.6 + v_layer);
	float mist_drift_z = cos(TIME * 2.1 - v_along * 5.4 + v_phase * 4.1) * 0.22 * v_along * (0.6 + v_layer);
	VERTEX.x += curve.x * bend_t + mist_drift;
	VERTEX.z += curve.y * bend_t + mist_drift_z;
}

void fragment() {
	float along = v_along;
	// Soft entry near comet core + long smooth taper to full transparency into mist wake
	float head_fade = smoothstep(0.0, 0.04, along);
	float tail_fade = pow(max(1.0 - along, 0.0001), mix(1.25, 1.85, v_layer));
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0001, 1.0);
	float fresnel = pow(ndv, mix(0.95, 1.45, v_layer));

	// Flowing wispy mist waves dispersing backwards along the trail
	float u_ang = UV.x * 6.283185;
	float wave1 = sin(along * 11.0 - TIME * 4.4 + v_phase * 6.283 + cos(u_ang * 2.0 + along * 4.5));
	float wave2 = cos(along * 17.0 - TIME * 5.8 - sin(u_ang * 3.0 - along * 6.5));
	float wisp = mix(0.74, 1.0, 0.5 + 0.25 * wave1 + 0.25 * wave2);
	float dissolve = mix(1.0, smoothstep(-0.22, 0.72, wave1 * 0.55 + wave2 * 0.45 + (1.0 - along) * 1.15), mix(0.35, 1.0, v_layer) * smoothstep(0.20, 0.92, along));

	float base_alpha = v_col.a * head_fade * tail_fade * fresnel * wisp * dissolve;
	float hot_head = smoothstep(0.22, 0.0, along) * (1.0 - v_layer * 0.65);
	vec3 core_tint = mix(v_col.rgb, vec3(1.0), (1.0 - along) * (1.0 - v_layer) * 0.24 + hot_head * 0.28);
	vec3 mist_tint = mix(v_col.rgb, vec3(0.92, 0.96, 1.0), 0.28 * along);
	vec3 out_col = mix(core_tint, mist_tint, v_layer) * (mix(1.30, 0.94, v_layer) * (0.90 + v_glow * 0.65));

	ALBEDO = out_col;
	ALPHA = clamp(base_alpha * mix(0.96, 0.58, v_layer), 0.0, 0.90);
}
