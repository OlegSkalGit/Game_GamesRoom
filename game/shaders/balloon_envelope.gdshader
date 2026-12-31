shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;

uniform float dark_glow : hint_range(0.0, 1.0) = 0.0;
uniform float sun_warmth : hint_range(0.0, 1.0) = 0.2;

varying vec3 v_col1;
varying vec3 v_col2;
varying float v_pat;
varying float v_state;

// Anti-aliased square wave (period 2.0, duty 0.5) using screen-space derivatives
float aa_stripe(float coord) {
	float fw = max(fwidth(coord), 0.001);
	float f = fract(coord * 0.5);
	float w = min(fw * 0.5, 0.24);
	float s = smoothstep(0.5 - w, 0.5 + w, f) * (1.0 - smoothstep(1.0 - w, 1.0, f));
	// Smooth wrap at 0.0 as well
	return mix(s, 0.5, clamp((fw - 0.5) * 1.2, 0.0, 1.0));
}

void vertex() {
	v_col1 = COLOR.rgb;
	v_pat = COLOR.a;
	v_col2 = INSTANCE_CUSTOM.rgb;
	v_state = INSTANCE_CUSTOM.a;
}

void fragment() {
	float u = fract(UV.x);
	float v = clamp(UV.y, 0.0, 1.0);

	// 16 vertical fabric gore seams with quilted pillow shading
	float gore_pos = u * 16.0;
	float gore_f = fract(gore_pos);
	float seam = smoothstep(0.0, 0.075, gore_f) * smoothstep(1.0, 0.925, gore_f);
	float pillow = sin(gore_f * 3.14159265);

	vec3 base_col = v_col1;
	if (v_pat < 0.18) {
		// Solid color with contrasting equatorial band
		float band = smoothstep(0.42, 0.44, v) * (1.0 - smoothstep(0.55, 0.57, v));
		base_col = mix(v_col1, v_col2, band * 0.85);
	} else if (v_pat < 0.52) {
		// Anti-aliased checkered ("кубиками")
		float sx = aa_stripe(UV.x * 16.0);
		float sy = aa_stripe(v * 8.0);
		float chk = sx + sy - 2.0 * sx * sy;
		base_col = mix(v_col1, v_col2, chk);
	} else if (v_pat < 0.84) {
		// Anti-aliased vertical gores striped ("у смужку")
		float sx = aa_stripe(UV.x * 16.0);
		base_col = mix(v_col1, v_col2, sx);
	} else {
		// Anti-aliased diagonal carnival spiral stripes
		float diag = aa_stripe(UV.x * 12.0 + v * 5.0);
		base_col = mix(v_col1, v_col2, diag);
	}

	float is_super = step(0.50, v_state);
	float sub_state = max(0.0, v_state - is_super * 0.60);

	// Crown bounce medallion on top (crimson red top cap on every 20th super-bounce balloon) & throat ring
	float reg_crown = smoothstep(0.89, 0.92, v);
	float super_crown = smoothstep(0.80, 0.85, v);
	float crown = mix(reg_crown, super_crown, is_super);
	float throat_ring = 1.0 - smoothstep(0.06, 0.09, v);
	vec3 reg_col = mix(v_col2, vec3(0.98, 0.86, 0.36), 0.35);
	vec3 super_col = mix(vec3(0.92, 0.06, 0.08), vec3(1.0, 0.24, 0.16), smoothstep(0.88, 0.98, v));
	base_col = mix(base_col, reg_col, throat_ring * 0.90);
	base_col = mix(base_col, mix(reg_col, super_col, is_super), crown * mix(0.90, 1.0, is_super));

	// Quilted ripstop nylon gore shading + translucent sunlit nylon backlight + fine weave micro-texture (faded past Nyquist)
	float weave_fw = max(fwidth(UV.x * 420.0), fwidth(v * 260.0));
	float weave_fade = 1.0 - smoothstep(0.8, 2.4, weave_fw);
	float weave = (weave_fade > 0.01) ? (sin(UV.x * 420.0) * sin(v * 260.0) * weave_fade) : 0.0;
	float gore_shade = mix(0.82, 1.04, seam) * mix(0.95, 1.03, pillow) * (1.0 + weave * 0.025);
	ALBEDO = clamp(base_col * gore_shade, 0.0, 1.0);
	ROUGHNESS = clamp(mix(0.74, 0.56, pillow * seam) + weave * 0.04, 0.35, 0.90);
	METALLIC = 0.04;
	SPECULAR = 0.28;
	BACKLIGHT = ALBEDO * (0.26 + sun_warmth * 0.34);

	float visited_glow = clamp(sub_state / 0.20, 0.0, 1.0);
	float burner_boost = clamp((sub_state - 0.20) / 0.20, 0.0, 1.0);
	float throat_heat = pow(max(clamp(1.0 - v * 1.12, 0.0, 1.0), 0.0001), 1.65);

	// Self-illumination in own colors at sunset/night + glowing internal burner warmth + red top highlight
	float night_e = dark_glow * mix(0.95, 1.45, visited_glow * 0.5 + burner_boost * 0.5);
	vec3 own_emit = ALBEDO * (0.04 + night_e + sun_warmth * 0.06);
	vec3 super_emit = super_col * (is_super * super_crown * (0.28 + 0.55 * dark_glow));
	vec3 burner_emit = vec3(1.0, 0.58, 0.16) * throat_heat * (0.12 + 0.55 * dark_glow + 1.35 * burner_boost);
	EMISSION = own_emit + burner_emit + super_emit;
}
