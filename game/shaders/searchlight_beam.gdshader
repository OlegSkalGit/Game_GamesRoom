shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 beam_color : source_color = vec4(1.0, 0.92, 0.68, 1.0);
uniform float intensity : hint_range(0.0, 2.0) = 0.36;

void fragment() {
	float along = clamp(1.0 - UV.y, 0.0, 1.0);
	float len_fade = pow(max(along, 0.0001), 1.65) * smoothstep(0.0, 0.07, UV.y);
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0001, 1.0);
	float edge = pow(ndv, 1.65);
	float dust = 0.90 + 0.06 * sin(UV.y * 18.0 - TIME * 1.5) + 0.04 * cos(UV.x * 25.13 + UV.y * 9.0 + TIME * 0.9);
	float core_hot = smoothstep(0.22, 0.0, UV.y) * 0.35;
	float alpha = len_fade * edge * intensity * dust;
	ALBEDO = mix(beam_color.rgb, vec3(1.0, 0.98, 0.92), core_hot);
	ALPHA = clamp(alpha, 0.0, 0.65);
}
