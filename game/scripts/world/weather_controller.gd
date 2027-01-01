class_name WeatherController
extends Node3D

signal weather_state_changed(label_uk: String)

enum WeatherType { CLEAR = 0, CLOUDY = 1, FOGGY = 2, RAIN = 3, STORM = 4 }

const WEATHER_LABELS: Array[String] = [
	"Ясно",
	"Хмарно",
	"Туман",
	"Дощ",
	"Гроза"
]

var sky3d: Sky3D
var water_material: ShaderMaterial
var foliage_materials: Array[ShaderMaterial] = []
var player_node: Node3D

var _mode: int = 0 # 0 = auto cycle, 1..5 = forced WeatherType + 1
var _current_weather: int = WeatherType.CLEAR
var _target_weather: int = WeatherType.CLEAR
var _cycle_timer: float = 0.0
var _blend: float = 1.0

var _rain_amount: float = 0.0
var _wind_strength: float = 0.35
var _cloud_cov: float = 0.45
var _fog_dens: float = 0.0008
var _lightning_timer: float = 6.0
var _lightning_flash: float = 0.0

var _rain_particles: GPUParticles3D
var _lightning_light: DirectionalLight3D
var _ferris_wheel
var _casino_room
var _road_bulb_mat: StandardMaterial3D
var _road_lanterns: Array[OmniLight3D] = []
var _sky_clouds
var _last_hud_min: int = -1
var _ug_fade: float = 0.0
var _ext_culled: bool = false
var _ug_was_active: bool = false
var _desert_night_active: bool = false
var _base_sun_e: float = 1.85
var _base_moon_e: float = 0.25
var _vis_step: int = 0
var god_rays_effect: GodRaysEffect
var _sg_singleton: Node
var _cosmic_sky: Sky
var _saved_earth_sky: Sky


func setup(p_sky: Sky3D, p_water_mat: ShaderMaterial, p_foliage_mats: Array[ShaderMaterial], p_player: Node3D) -> void:
	sky3d = p_sky
	water_material = p_water_mat
	foliage_materials = p_foliage_mats
	player_node = p_player
	if sky3d and sky3d.environment:
		sky3d.environment.fog_enabled = true
		sky3d.environment.fog_density = 0.00001
	_build_rain_particles()
	_build_lightning()
	apply_time_settings()
	set_weather_mode(int(ConfigManager.graphics.get("weather_mode", 0)), true)


func bind_world_lights(p_ferris, p_casino, p_road_bulb_mat: StandardMaterial3D, p_road_lanterns: Array[OmniLight3D] = [], p_sky_clouds = null) -> void:
	_ferris_wheel = p_ferris
	_casino_room = p_casino
	_road_bulb_mat = p_road_bulb_mat
	_road_lanterns = p_road_lanterns
	_sky_clouds = p_sky_clouds
	_sync_darkness_lights()


func apply_time_settings() -> void:
	if sky3d == null:
		return
	var dur := clampf(float(ConfigManager.graphics.get("day_duration_min", 28.0)), 1.0, 60.0)
	sky3d.minutes_per_day = dur
	sky3d.update_interval = clampf(dur / 90.0, 0.12, 0.30)
	var t_mode := clampi(int(ConfigManager.graphics.get("day_time_mode", 0)), 0, 4)
	match t_mode:
		0:
			sky3d.game_time_enabled = true
		1:
			sky3d.game_time_enabled = false
			sky3d.current_time = 6.0
		2:
			sky3d.game_time_enabled = false
			sky3d.current_time = 13.0
		3:
			sky3d.game_time_enabled = false
			sky3d.current_time = 19.6
		4:
			sky3d.game_time_enabled = false
			sky3d.current_time = 23.5
	# Keep auto-cycle timer paused while menu pause is active (update_interval setter calls resume).
	if get_tree() and get_tree().paused:
		sky3d.pause()
	sync_visuals_now(false)


func get_sun_y() -> float:
	if sky3d and sky3d.sky:
		return sky3d.sky._sun_transform.origin.y
	return 1.0


func get_darkness_factor() -> float:
	# Sunset starts glowing smoothly below ~8.5 deg above horizon (sun_y <= 0.15) into full night (<= 0.04)
	return clampf((0.15 - get_sun_y()) / 0.11, 0.0, 1.0)


func is_dark_time() -> bool:
	return get_sun_y() < 0.14


func get_time_label() -> String:
	if sky3d == null:
		return ConfigManager.t("phase_day")
	var t := sky3d.current_time
	var hh := int(floor(t)) % 24
	var mm := int(floor(fmod(t, 1.0) * 60.0)) % 60
	var sy := get_sun_y()
	var p_key := "phase_night" if sy < 0.0 else ("phase_sunset" if sy < 0.14 and t >= 12.0 else ("phase_dawn" if sy < 0.14 else ("phase_morning" if t < 10.0 else "phase_day")))
	return "%02d:%02d (%s)" % [hh, mm, ConfigManager.t(p_key)]


func _sync_darkness_lights() -> void:
	var is_dark := is_dark_time()
	var dark_k := get_darkness_factor()
	if player_node != null and player_node.global_position.y >= PlayerController.ASTEROID_MIN_Y:
		return
	if sky3d and sky3d.sun and sky3d.moon:
		var wb := get_parent()
		var bsm_culled := wb != null and bool(wb.get("_basement_ext_culled"))
		var sh_tier := int(ConfigManager.graphics.get("shadows", 3))
		var sy := get_sun_y()
		sky3d.sun.shadow_enabled = (not _ext_culled) and (not bsm_culled) and (sh_tier > 0) and (sy > -0.02)
		sky3d.moon.shadow_enabled = (not _ext_culled) and (not bsm_culled) and (sh_tier >= 3) and (sy <= -0.02)
	if is_instance_valid(_ferris_wheel) and not _ext_culled:
		_ferris_wheel.set_darkness(is_dark, dark_k)
	if is_instance_valid(_sky_clouds) and not _ext_culled and _sky_clouds.has_method("set_darkness"):
		_sky_clouds.call("set_darkness", is_dark, dark_k)
	if is_instance_valid(_casino_room):
		_casino_room.set_searchlights_active(is_dark and not _ext_culled, dark_k)
	if _road_bulb_mat:
		_road_bulb_mat.emission_energy_multiplier = 4.6 * dark_k if is_dark else 0.0
	if not _ext_culled:
		for rl: OmniLight3D in _road_lanterns:
			if is_instance_valid(rl):
				rl.visible = is_dark and dark_k > 0.02
				rl.light_energy = 5.4 * dark_k
	# SceneTree tweens pause when tree.paused is true; snap Sky3D sky contribution right away.
	if _ug_fade <= 0.001 and get_tree() and get_tree().paused and sky3d and sky3d.environment:
		var tw: Variant = sky3d.get("_contrib_tween")
		if tw is Tween:
			(tw as Tween).kill()
		var night_c: float = minf(sky3d.night_sky_contribution, sky3d.sky_contribution) if sky3d.night_ambient_boost else sky3d.sky_contribution
		sky3d.environment.ambient_light_sky_contribution = sky3d.sky_contribution if sky3d.is_day() else night_c


func set_weather_mode(mode: int, instant: bool = false) -> void:
	_mode = clampi(mode, 0, 5)
	if _mode == 0:
		_target_weather = _current_weather
	else:
		_target_weather = _mode - 1
		_current_weather = _target_weather
		_blend = 0.99
	if instant or (get_tree() != null and get_tree().paused):
		sync_visuals_now(true)
	weather_state_changed.emit(get_weather_label())


func get_weather_label() -> String:
	return ConfigManager.t("w_lbl_%d" % clampi(_target_weather, 0, 4))


func get_rain_amount() -> float:
	return _rain_amount


func get_wind_strength() -> float:
	return _wind_strength


func get_save_state() -> Dictionary:
	return {
		"sky_time": sky3d.current_time if sky3d else 15.8,
		"weather_mode": int(ConfigManager.graphics.get("weather_mode", 0)),
		"current_weather": _current_weather,
		"target_weather": _target_weather,
		"cycle_timer": _cycle_timer,
		"rain_amount": _rain_amount,
		"wind_strength": _wind_strength,
		"cloud_cov": _cloud_cov,
		"fog_dens": _fog_dens
	}


func apply_save_state(st: Dictionary) -> void:
	if st.has("weather_mode"):
		ConfigManager.graphics["weather_mode"] = clampi(int(st["weather_mode"]), 0, 5)
		_mode = int(ConfigManager.graphics["weather_mode"])
	if sky3d and st.has("sky_time"):
		sky3d.current_time = float(st["sky_time"])
	if st.has("current_weather"):
		_current_weather = clampi(int(st["current_weather"]), 0, 4)
	if st.has("target_weather"):
		_target_weather = clampi(int(st["target_weather"]), 0, 4)
	_cycle_timer = float(st.get("cycle_timer", 0.0))
	if st.has("rain_amount"): _rain_amount = float(st["rain_amount"])
	if st.has("wind_strength"): _wind_strength = float(st["wind_strength"])
	if st.has("cloud_cov"): _cloud_cov = float(st["cloud_cov"])
	if st.has("fog_dens"): _fog_dens = float(st["fog_dens"])
	_blend = 0.99
	sync_visuals_now(true)
	weather_state_changed.emit(get_weather_label())


func _build_rain_particles() -> void:
	_rain_particles = GPUParticles3D.new()
	_rain_particles.name = "RainParticles"
	_rain_particles.process_mode = Node.PROCESS_MODE_ALWAYS
	_rain_particles.amount = 1800
	_rain_particles.lifetime = 0.85
	_rain_particles.preprocess = 0.4
	_rain_particles.visibility_aabb = AABB(Vector3(-28, -20, -28), Vector3(56, 40, 56))
	_rain_particles.emitting = false

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(22.0, 1.0, 22.0)
	pmat.direction = Vector3(0.18, -1.0, 0.08)
	pmat.spread = 3.5
	pmat.initial_velocity_min = 19.0
	pmat.initial_velocity_max = 24.0
	pmat.gravity = Vector3(0.0, -9.8, 0.0)
	_rain_particles.process_material = pmat

	var drop_mesh := CylinderMesh.new()
	drop_mesh.top_radius = 0.004
	drop_mesh.bottom_radius = 0.011
	drop_mesh.height = 0.72
	drop_mesh.radial_segments = 5
	drop_mesh.rings = 1
	var drop_mat := StandardMaterial3D.new()
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.albedo_color = Color(0.78, 0.88, 0.98, 0.44)
	drop_mesh.material = drop_mat
	_rain_particles.draw_pass_1 = drop_mesh

	add_child(_rain_particles)


func _build_lightning() -> void:
	_lightning_light = DirectionalLight3D.new()
	_lightning_light.name = "LightningFlash"
	_lightning_light.light_color = Color(0.78, 0.86, 1.0)
	_lightning_light.light_energy = 0.0
	_lightning_light.shadow_enabled = false
	_lightning_light.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	add_child(_lightning_light)


func sync_visuals_now(snap_weather: bool = false) -> void:
	if sky3d == null:
		return
	_sync_darkness_lights()
	var hud_min := int(floor(sky3d.current_time * 60.0)) % 1440
	if hud_min != _last_hud_min:
		_last_hud_min = hud_min
		weather_state_changed.emit(get_weather_label())
	_apply_visual_state(1.0 if snap_weather else 0.0)


func _process(delta: float) -> void:
	if sky3d == null:
		return

	var is_paused := get_tree() != null and get_tree().paused
	if is_paused and _ug_fade <= 0.001 and int(get_meta("_last_paused_mode", -1)) == _mode:
		return
	set_meta("_last_paused_mode", _mode if is_paused else -1)
	_sync_darkness_lights()
	var hud_min := int(floor(sky3d.current_time * 60.0)) % 1440
	if hud_min != _last_hud_min:
		_last_hud_min = hud_min
		weather_state_changed.emit(get_weather_label())
	if not is_paused and _mode == 0:
		_cycle_timer += delta
		var hold_dur := 240.0
		match _target_weather:
			WeatherType.CLEAR: hold_dur = 260.0
			WeatherType.CLOUDY: hold_dur = 135.0
			WeatherType.FOGGY: hold_dur = 85.0
			WeatherType.RAIN: hold_dur = 90.0
			WeatherType.STORM: hold_dur = 65.0
		if _cycle_timer >= hold_dur:
			_cycle_timer = 0.0
			if _target_weather == WeatherType.CLEAR:
				_target_weather = WeatherType.CLOUDY if randf() < 0.72 else WeatherType.FOGGY
			elif _target_weather == WeatherType.STORM:
				_target_weather = WeatherType.RAIN
			elif _target_weather == WeatherType.RAIN:
				_target_weather = WeatherType.CLOUDY if randf() < 0.70 else WeatherType.STORM
			elif _target_weather == WeatherType.FOGGY:
				_target_weather = WeatherType.CLEAR
			else:
				_target_weather = WeatherType.CLEAR if randf() < 0.65 else WeatherType.RAIN
			weather_state_changed.emit(get_weather_label())

	_apply_visual_state(minf(delta * 0.16, 1.0))

	if not is_paused:
		# Storm lightning flashes
		if _target_weather == WeatherType.STORM and _rain_amount > 0.7:
			_lightning_timer -= delta
			if _lightning_timer <= 0.0:
				_lightning_timer = randf_range(5.0, 13.0)
				_lightning_flash = 3.2
				AudioSfx.play_thunder()
		if _lightning_flash > 0.0:
			_lightning_flash = maxf(0.0, _lightning_flash - delta * 8.5)
		_lightning_light.light_energy = _lightning_flash


func _ensure_cosmic_sky() -> Sky:
	if _cosmic_sky != null:
		return _cosmic_sky
	var sh := Shader.new()
	sh.code = """
shader_type sky;

float hash31(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p.zxy, p.yxz + 19.19);
	return fract(p.x * p.y * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p.zxy, p.yxz + 19.19);
	return fract((p.xxy + p.yxx) * p.zyx);
}

vec3 star_layer(vec3 dir, float scale, float density, float size_scale, float time_v) {
	vec3 gp = dir * scale;
	vec3 cell = floor(gp);
	vec3 f = fract(gp) - 0.5;
	vec3 rnd = hash33(cell);
	if (rnd.x < density) {
		return vec3(0.0);
	}
	vec3 center = (rnd - 0.5) * 0.62;
	float d = length(f - center);
	float core = smoothstep(size_scale, 0.0, d);
	float halo = smoothstep(size_scale * 3.0, 0.0, d) * 0.35;
	float twinkle = 0.78 + 0.22 * sin(time_v * (1.8 + rnd.y * 3.4) + rnd.z * 62.83);
	float mag = pow((rnd.x - density) / max(1.0 - density, 0.001), 1.6);
	vec3 col = mix(vec3(0.72, 0.86, 1.0), vec3(1.0, 0.90, 0.72), rnd.y);
	col = mix(col, vec3(1.0, 0.98, 1.0), 0.45);
	return col * (core * 2.4 + halo) * (0.45 + mag * 1.45) * twinkle;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	// Deep velvety cosmic space gradient
	vec3 col = mix(vec3(0.006, 0.009, 0.022), vec3(0.012, 0.016, 0.038), clamp(dir.y * 0.5 + 0.5, 0.0, 1.0));

	// Tilted Milky Way galactic band + soft cosmic nebula dust
	vec3 mw_axis = normalize(vec3(0.42, 0.76, -0.49));
	float band = exp(-pow(dot(dir, mw_axis) * 3.6, 2.0));
	float n1 = 0.5 + 0.5 * sin(dir.x * 7.0 + dir.z * 5.0 + sin(dir.y * 6.0));
	float n2 = 0.5 + 0.5 * cos(dir.z * 11.0 - dir.x * 8.0 + dir.y * 9.0);
	float dust = band * (0.45 + 0.55 * n1 * n2);
	col += vec3(0.055, 0.085, 0.165) * dust;
	col += vec3(0.080, 0.045, 0.130) * band * smoothstep(0.35, 0.85, n2) * 0.55;

	// 3 crisp multi-magnitude starfield layers (hero stars, mid stars, Milky Way powder)
	col += star_layer(dir, 58.0, 0.968, 0.145, TIME) * 1.35;
	col += star_layer(dir, 125.0, 0.955, 0.135, TIME * 0.8) * 1.05;
	col += star_layer(dir, 235.0, mix(0.955, 0.905, band), 0.155, TIME * 0.5) * (0.72 + band * 0.55);

	// Distant glowing blue Earth crescent near lower North-West cosmos
	vec3 earth_dir = normalize(vec3(-0.46, 0.12, -0.88));
	float ed = acos(clamp(dot(dir, earth_dir), -1.0, 1.0));
	if (ed < 0.095) {
		float disc = smoothstep(0.068, 0.064, ed);
		float atmo = smoothstep(0.092, 0.062, ed) * (1.0 - disc);
		vec3 loc = dir - earth_dir * dot(dir, earth_dir);
		float shade = smoothstep(-0.025, 0.045, dot(normalize(loc + vec3(0.0001)), normalize(vec3(0.7, 0.5, 0.2))) * ed + 0.015);
		vec3 e_up = normalize(vec3(0.0, 1.0, 0.0) - earth_dir * earth_dir.y);
		vec3 e_rt = normalize(cross(e_up, earth_dir));
		vec2 euv = vec2(dot(loc, e_rt), dot(loc, e_up)) / 0.068;
		float cont = sin(euv.x * 3.8 + sin(euv.y * 2.9) * 1.3) * cos(euv.y * 3.1 - euv.x * 1.7)
			+ 0.45 * sin(euv.x * 7.5 - euv.y * 6.2) * cos(euv.y * 8.1 + euv.x * 4.4);
		float cld = 0.5 + 0.28 * sin(euv.x * 5.2 + euv.y * 3.4 + sin(euv.y * 6.5) * 1.2)
			+ 0.18 * cos(euv.y * 9.8 - euv.x * 7.3)
			+ 0.10 * sin(euv.x * 15.0 + euv.y * 12.0);
		vec3 ocean = mix(vec3(0.03, 0.17, 0.48), vec3(0.13, 0.31, 0.17), smoothstep(0.18, 0.58, cont));
		ocean = mix(ocean, vec3(0.84, 0.90, 0.97), smoothstep(0.62, 0.92, cld) * 0.58);
		col = mix(col, ocean * (0.14 + 0.92 * shade), disc);
		col += vec3(0.24, 0.56, 0.96) * atmo * 0.68;
	}

	// Distant warm golden ringed gas giant in East sky
	vec3 sat_dir = normalize(vec3(0.68, 0.36, 0.63));
	float sd = acos(clamp(dot(dir, sat_dir), -1.0, 1.0));
	if (sd < 0.085) {
		float p_disc = smoothstep(0.032, 0.029, sd);
		vec3 s_up = normalize(vec3(-0.3, 0.92, 0.25));
		vec3 s_side = normalize(cross(sat_dir, s_up));
		vec3 rel = dir - sat_dir;
		float rx = dot(rel, s_side);
		float ry = dot(rel, s_up) * 3.4;
		float rr = length(vec2(rx, ry));
		float ring = smoothstep(0.038, 0.044, rr) * (1.0 - smoothstep(0.066, 0.072, rr)) * (1.0 - p_disc * step(0.0, -ry));
		col = mix(col, vec3(0.92, 0.76, 0.52), p_disc * 0.92);
		col += vec3(0.82, 0.72, 0.56) * ring * 0.58;
	}

	COLOR = col;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	_cosmic_sky = Sky.new()
	_cosmic_sky.sky_material = smat
	return _cosmic_sky


func get_cosmic_sky() -> Sky:
	return _cosmic_sky


func _apply_visual_state(rate: float) -> void:
	var t_rain := 0.0
	var t_wind := 0.25
	var t_cloud := 0.42
	var t_fog := 0.0007
	var t_sun := 1.05

	match _target_weather:
		WeatherType.CLEAR:
			t_rain = 0.0; t_wind = 0.25; t_cloud = 0.40; t_fog = 0.00012; t_sun = 1.85
		WeatherType.CLOUDY:
			t_rain = 0.0; t_wind = 0.48; t_cloud = 0.76; t_fog = 0.00045; t_sun = 1.05
		WeatherType.FOGGY:
			t_rain = 0.0; t_wind = 0.16; t_cloud = 0.65; t_fog = 0.00680; t_sun = 0.85
		WeatherType.RAIN:
			t_rain = 0.65; t_wind = 0.72; t_cloud = 0.88; t_fog = 0.00160; t_sun = 0.68
		WeatherType.STORM:
			t_rain = 1.0; t_wind = 1.20; t_cloud = 0.96; t_fog = 0.00280; t_sun = 0.52

	if rate > 0.0:
		_rain_amount = lerpf(_rain_amount, t_rain, rate)
		_wind_strength = lerpf(_wind_strength, t_wind, rate)
		_cloud_cov = lerpf(_cloud_cov, t_cloud, rate)
		_fog_dens = lerpf(_fog_dens, t_fog, rate)

	var ug_t := 0.0
	var in_shaft := false
	var on_asteroid := false
	if player_node != null:
		var pp := player_node.global_position
		on_asteroid = pp.y >= PlayerController.ASTEROID_MIN_Y
		var pp_val := DesertMath.is_in_valley_box(pp.x, pp.z)
		# Trigger smooth fade only inside enclosed East stairwell or below Valley lakebeds (never in desert!)
		in_shaft = (not on_asteroid) and pp_val and ((pp.y < -3.5) or (pp.y < 1.5 and absf(pp.x - 14.5) < 4.5 and pp.z < -2.0 and pp.z > -28.0))
		if in_shaft:
			ug_t = clampf((0.6 - pp.y) / 9.2, 0.0, 1.0)
	_ug_fade = ug_t
	var deep_underground := ug_t > 0.85

	var env: Environment = sky3d.environment if sky3d else null
	var sl := sky3d.sun if sky3d else null
	var ml := sky3d.moon if sky3d else null
	var wb := get_parent()
	if on_asteroid:
		set_meta("_asteroid_mode", true)
		if sky3d:
			sky3d.hide_sky()
			if sl:
				sl.light_energy = 0.0
				sl.shadow_enabled = false
			if ml:
				ml.light_energy = 0.0
				ml.shadow_enabled = false
			if sky3d.sky and sky3d.sky.fog_visible:
				sky3d.sky.fog_visible = false
		if env:
			if _saved_earth_sky == null and env.sky != _cosmic_sky:
				_saved_earth_sky = env.sky
			var c_sky := _ensure_cosmic_sky()
			if env.sky != c_sky:
				env.sky = c_sky
			env.background_mode = Environment.BG_SKY
			env.background_energy_multiplier = 1.15
			env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env.ambient_light_color = Color(0.32, 0.38, 0.52)
			env.ambient_light_energy = 0.66
			env.ambient_light_sky_contribution = 0.0
			env.fog_enabled = false
			env.sdfgi_enabled = false
			env.volumetric_fog_enabled = false
		if _rain_particles:
			_rain_particles.emitting = false
			_rain_particles.visible = false
		if _lightning_light:
			_lightning_light.light_energy = 0.0
		if god_rays_effect:
			god_rays_effect.ray_strength = 0.0
		if wb != null and player_node != null and wb.has_method("update_zone_visibility"):
			wb.call("update_zone_visibility", player_node.global_position)
		return
	elif bool(get_meta("_asteroid_mode", false)):
		set_meta("_asteroid_mode", false)
		if env:
			if _saved_earth_sky != null:
				env.sky = _saved_earth_sky
			env.background_mode = Environment.BG_SKY
			env.fog_enabled = true
		if sky3d and not _ext_culled:
			sky3d.show_sky()
			if sky3d.sky:
				if sky3d.sky.has_method("_update_sun_light_energy"):
					sky3d.sky.call("_update_sun_light_energy")
				if sky3d.sky.has_method("_update_moon_light_energy"):
					sky3d.sky.call("_update_moon_light_energy")
		_sync_darkness_lights()
	var in_desert_r := player_node != null and (not DesertMath.is_in_valley_box(player_node.global_position.x, player_node.global_position.z))
	var valley_edge_d := maxf(absf(player_node.global_position.x), absf(player_node.global_position.z)) if player_node != null else 0.0
	var desert_blend := clampf((valley_edge_d - 205.0) / 60.0, 0.0, 1.0)
	var sun_y := get_sun_y()
	var desert_night_k := clampf((0.12 - sun_y) / 0.18, 0.0, 1.0) * desert_blend if ug_t <= 0.001 else 0.0
	if ug_t <= 0.001:
		var restore_env := false
		if _ug_was_active:
			_ug_was_active = false
			restore_env = true
		if _desert_night_active and desert_night_k <= 0.001:
			_desert_night_active = false
			restore_env = true
		if restore_env:
			if sky3d and sky3d.sky:
				if sky3d.sky.has_method("_update_sun_light_energy"):
					sky3d.sky.call("_update_sun_light_energy")
				if sky3d.sky.has_method("_update_moon_light_energy"):
					sky3d.sky.call("_update_moon_light_energy")
			if env != null and sky3d != null:
				env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
				var ret_contrib := sky3d.sky_contribution
				if not sky3d.is_day() and sky3d.night_ambient_boost:
					ret_contrib = minf(sky3d.night_sky_contribution, sky3d.sky_contribution)
				env.ambient_light_sky_contribution = ret_contrib
				env.ambient_light_energy = float(get_meta("_base_ambient_e", 0.48))
			_sync_darkness_lights()
		if desert_night_k <= 0.001:
			if env != null and not _ug_was_active and not _desert_night_active:
				set_meta("_base_ambient_e", env.ambient_light_energy)
			if sl:
				_base_sun_e = sl.light_energy
			if ml:
				_base_moon_e = ml.light_energy
		elif not _desert_night_active:
			_desert_night_active = true
			if env != null:
				set_meta("_base_ambient_e", env.ambient_light_energy)
			if ml:
				_base_moon_e = ml.light_energy
	else:
		if not _ug_was_active:
			_ug_was_active = true
			if env != null and not _desert_night_active:
				set_meta("_base_ambient_e", env.ambient_light_energy)
			if sl:
				_base_sun_e = sl.light_energy
			if ml and not _desert_night_active:
				_base_moon_e = ml.light_energy
		_desert_night_active = false
		if sl:
			sl.light_energy = _base_sun_e * (1.0 - ug_t)
		if ml:
			ml.light_energy = _base_moon_e * (1.0 - ug_t)

	var desert_storm_target := 0.0
	if env != null and sky3d != null:
		if not env.fog_enabled:
			env.fog_enabled = true
		var base_sky_contrib := sky3d.sky_contribution
		if not sky3d.is_day() and sky3d.night_ambient_boost:
			base_sky_contrib = minf(sky3d.night_sky_contribution, sky3d.sky_contribution)
		if ug_t > 0.001:
			var tw: Variant = sky3d.get("_contrib_tween")
			if tw is Tween:
				(tw as Tween).kill()
			env.ambient_light_sky_contribution = base_sky_contrib * (1.0 - ug_t)
		elif desert_night_k > 0.001:
			var tw_d: Variant = sky3d.get("_contrib_tween")
			if tw_d is Tween:
				(tw_d as Tween).kill()
			env.ambient_light_sky_contribution = lerpf(base_sky_contrib, 0.24, desert_night_k)
		var low_gi := ConfigManager.is_compatibility_renderer() or (int(ConfigManager.graphics.get("gi_quality", 0)) == 0 and int(ConfigManager.graphics.get("ssil_quality", 0)) == 0)
		var in_val_w := player_node != null and DesertMath.is_in_valley_box(player_node.global_position.x, player_node.global_position.z)
		var in_lava := in_val_w and (player_node.global_position.y < -36.0)
		var target_ug_amb_e := (0.62 if low_gi else 0.44) if in_lava else (0.74 if low_gi else 0.48)
		var base_amb_e := float(get_meta("_base_ambient_e", 0.48))
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if ug_t >= 0.85 else Environment.AMBIENT_SOURCE_SKY
		env.background_energy_multiplier = lerpf(1.0, 0.06, ug_t)
		var ug_amb_col := Color(0.42, 0.14, 0.06) if in_lava else Color(0.28, 0.32, 0.40)
		var surf_amb_col := Color(0.10, 0.12, 0.17).lerp(Color(0.58, 0.56, 0.62), desert_night_k)
		env.ambient_light_color = surf_amb_col.lerp(ug_amb_col, ug_t)
		var target_desert_night_e := maxf(base_amb_e, 1.62 if low_gi else 1.32)
		var surf_amb_e := lerpf(base_amb_e, target_desert_night_e, desert_night_k)
		env.ambient_light_energy = lerpf(surf_amb_e, target_ug_amb_e, ug_t)
		if ml and desert_night_k > 0.001:
			ml.light_energy = lerpf(_base_moon_e, maxf(_base_moon_e, 0.62), desert_night_k)

		# Smooth distance/horizon depth fog outdoors (hides terrain rim & far LOD cleanly at high altitude),
		# transitioning seamlessly into dense exponential dungeon / volcanic ember fog underground.
		var day_w := clampf((sun_y + 0.02) / 0.26, 0.0, 1.0)
		var twi_w := clampf(1.0 - absf(sun_y - 0.05) / 0.14, 0.0, 1.0)
		var night_fog_col := Color(0.065, 0.095, 0.165).lerp(Color(0.14, 0.19, 0.30), desert_night_k)
		var surf_fog := night_fog_col.lerp(Color(0.58, 0.77, 0.95), day_w)
		surf_fog = surf_fog.lerp(Color(0.76, 0.55, 0.46), twi_w * 0.65)
		var overcast_t := clampf(_rain_amount * 0.75 + (0.45 if _target_weather == WeatherType.CLOUDY or _target_weather == WeatherType.FOGGY else 0.0), 0.0, 0.85)
		var overcast_col := Color(0.06, 0.075, 0.12).lerp(Color(0.48, 0.54, 0.61), day_w)
		surf_fog = surf_fog.lerp(overcast_col, overcast_t)
		var in_desert_sheltered := false
		if wb != null and player_node != null:
			var dm_s = wb.get("desert_manager")
			if dm_s != null and dm_s.has_method("is_player_indoors"):
				in_desert_sheltered = bool(dm_s.call("is_player_indoors", player_node.global_position))
		if in_desert_r and not in_desert_sheltered:
			match _target_weather:
				WeatherType.CLEAR: desert_storm_target = 0.08
				WeatherType.CLOUDY: desert_storm_target = 0.24
				WeatherType.FOGGY: desert_storm_target = 0.68
				WeatherType.RAIN: desert_storm_target = 0.42
				WeatherType.STORM: desert_storm_target = 0.96
		if desert_storm_target > 0.01:
			var dust_col := Color(0.18, 0.12, 0.07).lerp(Color(0.58, 0.36, 0.16), day_w)
			surf_fog = surf_fog.lerp(dust_col, minf(1.0, desert_storm_target * 0.94))
		if wb != null and not deep_underground:
			var dm_n = wb.get("desert_manager")
			if dm_n != null and dm_n.has_method("set_desert_weather"):
				dm_n.call("set_desert_weather", _wind_strength + (0.45 if _target_weather == WeatherType.RAIN else 0.0), desert_storm_target, in_desert_r and (not in_desert_sheltered) and (not deep_underground))
			elif dm_n != null and dm_n.has_method("set_sandstorm_factor"):
				dm_n.call("set_sandstorm_factor", desert_storm_target)
		var ug_fog_col := Color(0.24, 0.045, 0.015) if in_lava else Color(0.065, 0.074, 0.098)
		env.fog_light_color = surf_fog.lerp(ug_fog_col, ug_t)
		if ug_t > 0.05:
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			env.fog_aerial_perspective = 0.0
			env.fog_sky_affect = 0.0
			env.fog_density = 0.0052 if in_lava else lerpf(0.002, 0.011, ug_t)
		else:
			env.fog_mode = Environment.FOG_MODE_DEPTH
			env.fog_sky_affect = clampf(desert_storm_target * 0.85, 0.0, 0.85)
			env.fog_aerial_perspective = lerpf(0.98, 0.04, desert_storm_target)
			env.fog_light_energy = lerpf(1.0, 0.68, desert_storm_target)
			env.fog_depth_curve = 1.15
			var dist_scale := clampf(float(ConfigManager.graphics.get("view_distance", 0.65)), 0.35, 1.50)
			var py := player_node.global_position.y if player_node else 6.0
			var cur_far := WorldBuilder.compute_outdoor_far(py, dist_scale)
			var fog_scale := 0.20 if (in_desert_r and _target_weather == WeatherType.STORM) else (0.30 if _target_weather == WeatherType.FOGGY else (0.56 if (_target_weather == WeatherType.RAIN or _target_weather == WeatherType.STORM) else (0.78 if _target_weather == WeatherType.CLOUDY else 1.0)))
			var alt_haze := clampf((py - 90.0) / 210.0, 0.0, 0.16)
			var f_end := clampf(cur_far * 0.88 * fog_scale, 130.0, cur_far * 0.91)
			var clear_or_cloudy := (_target_weather == WeatherType.CLEAR or _target_weather == WeatherType.CLOUDY)
			var f_begin := clampf(f_end * lerpf(0.38 if clear_or_cloudy else 0.24, 0.28, alt_haze), 24.0, f_end - 45.0)
			env.fog_depth_begin = f_begin
			env.fog_depth_end = f_end

	if wb != null:
		var rp := wb.get("_reflection_probe") as ReflectionProbe
		if is_instance_valid(rp):
			var rp_day := clampf((get_sun_y() + 0.04) / 0.24, 0.0, 1.0)
			rp.intensity = (1.0 - ug_t) * lerpf(0.18, 1.0, rp_day)
		var ocean_mat := wb.get("_ocean_mat") as ShaderMaterial
		var ocean_op_mat := wb.get("_ocean_opaque_mat") as ShaderMaterial
		if is_instance_valid(ocean_mat) or is_instance_valid(ocean_op_mat) or water_material:
			var sun_y_now := get_sun_y()
			var day_w_now := clampf((sun_y_now + 0.02) / 0.26, 0.0, 1.0)
			var twi_w_now := clampf(1.0 - absf(sun_y_now - 0.05) / 0.14, 0.0, 1.0)
			var ov_now := clampf(_rain_amount * 0.75 + (0.45 if _target_weather == WeatherType.CLOUDY or _target_weather == WeatherType.FOGGY else 0.0), 0.0, 0.85)
			var h_col := Color(0.14, 0.24, 0.40).lerp(Color(0.44, 0.76, 0.98), day_w_now)
			h_col = h_col.lerp(Color(0.78, 0.48, 0.36), twi_w_now * 0.62)
			h_col = h_col.lerp(Color(0.38, 0.46, 0.56), ov_now * 0.55)
			var day_k_now := lerpf(0.42, 1.0, day_w_now) * lerpf(1.0, 0.78, ov_now)
			var prev_day_k := float(get_meta("_last_ocean_day_k", -1.0))
			var prev_h_col: Color = get_meta("_last_ocean_h_col", Color(-1.0, -1.0, -1.0))
			var ocean_dirty := rate >= 0.999 or absf(day_k_now - prev_day_k) > 0.004 or (absf(h_col.r - prev_h_col.r) + absf(h_col.g - prev_h_col.g) + absf(h_col.b - prev_h_col.b)) > 0.006
			if ocean_dirty:
				set_meta("_last_ocean_day_k", day_k_now)
				set_meta("_last_ocean_h_col", h_col)
				var h_vec := Vector3(h_col.r, h_col.g, h_col.b)
				if is_instance_valid(ocean_mat):
					ocean_mat.set_shader_parameter("day_k", day_k_now)
					ocean_mat.set_shader_parameter("horizon_tint", h_vec)
				if is_instance_valid(ocean_op_mat):
					ocean_op_mat.set_shader_parameter("day_k", day_k_now)
					ocean_op_mat.set_shader_parameter("horizon_tint", h_vec)
				if water_material:
					water_material.set_shader_parameter("sky_tint", h_col)
		if player_node != null and wb.has_method("set_underground_cull"):
			var want_cull := _ext_culled
			var in_val_c := DesertMath.is_in_valley_box(player_node.global_position.x, player_node.global_position.z)
			if in_val_c and player_node.global_position.y < -8.8:
				want_cull = true
			elif (not in_val_c) or player_node.global_position.y > -7.2:
				want_cull = false
			if want_cull != _ext_culled:
				_ext_culled = want_cull
				wb.call("set_underground_cull", want_cull)
		if player_node != null and wb.has_method("update_zone_visibility"):
			wb.call("update_zone_visibility", player_node.global_position)

	if sky3d.sky and ug_t <= 0.001:
		var clouds_tier := clampi(int(ConfigManager.graphics.get("clouds_quality", 1)), 0, 2)
		sky3d.clouds_enabled = clouds_tier > 0
		var want_fog := (_target_weather != WeatherType.CLEAR or _rain_amount > 0.05) and (not (in_desert_r and desert_storm_target > 0.35))
		if sky3d.sky.fog_visible != want_fog:
			sky3d.sky.fog_visible = want_fog
		if rate >= 0.999 or absf(sky3d.sky.cumulus_coverage - _cloud_cov) > 0.003:
			sky3d.sky.cumulus_coverage = _cloud_cov
			sky3d.sky.cumulus_intensity = lerpf(1.35, 0.45, _rain_amount)
		if rate >= 0.999 or absf(sky3d.sky.fog_density - _fog_dens) > 0.00003:
			sky3d.sky.fog_density = _fog_dens
		sky3d.wind_speed = 0.75 + _wind_strength * 1.6
		if rate >= 0.999:
			sky3d.sun_energy = t_sun
		elif rate > 0.0 and absf(sky3d.sun_energy - t_sun) > 0.01:
			sky3d.sun_energy = lerpf(sky3d.sun_energy, t_sun, rate)
	elif sky3d.sky and deep_underground and sky3d.sky.fog_visible:
		sky3d.sky.fog_visible = false

	if sky3d.environment and not ConfigManager.is_compatibility_renderer():
		var indoors_culled := _ext_culled or (wb != null and bool(wb.get("_basement_ext_culled")))
		var near_or_in_desert := in_desert_r or valley_edge_d >= 205.0
		var want_gi := (not indoors_culled) and (not near_or_in_desert) and (int(ConfigManager.graphics.get("gi_quality", 0)) > 0)
		if sky3d.environment.sdfgi_enabled != want_gi:
			sky3d.environment.sdfgi_enabled = want_gi
		var want_vf := (not indoors_culled) and (int(ConfigManager.graphics.get("volumetric_fog", 0)) > 0)
		if sky3d.environment.volumetric_fog_enabled != want_vf:
			sky3d.environment.volumetric_fog_enabled = want_vf
		if sky3d.environment.volumetric_fog_enabled and not deep_underground:
			var clear_vf := 0.00040 if _target_weather == WeatherType.CLEAR else clampf(_fog_dens * 2.0, 0.0010, 0.028)
			if rate >= 0.999 or absf(sky3d.environment.volumetric_fog_density - clear_vf) > 0.00005:
				sky3d.environment.volumetric_fog_density = clear_vf
	_update_god_rays()

	_vis_step = (_vis_step + 1) % 3
	if not deep_underground and (rate >= 0.999 or _vis_step == 0):
		if _sg_singleton == null:
			_sg_singleton = get_node_or_null("/root/SimpleGrass")
		if _sg_singleton:
			_sg_singleton.call("set_wind_strength", 0.03 + _wind_strength * 0.06)
		if water_material:
			water_material.set_shader_parameter("wind_strength", clampf(_wind_strength * 0.28, 0.08, 0.36))
		for fm in foliage_materials:
			if fm:
				fm.set_shader_parameter("wind_strength", 0.05 + _wind_strength * 0.08)
				fm.set_shader_parameter("wind_speed", 0.72)

	var in_casino := false
	var in_dry_desert := false
	if player_node:
		var p := player_node.global_position
		_rain_particles.global_position = Vector3(p.x, p.y + 16.0, p.z)
		var in_ground_floors := absf(p.x) < 20.5 and absf(p.z) < 9.5 and p.y < 12.8
		var in_mansard := p.x > -12.0 and p.x < 19.8 and absf(p.z) < 7.8 and p.y >= 12.8 and p.y < 18.6
		var in_desert_in := false
		if wb != null:
			var dm_i = wb.get("desert_manager")
			if dm_i != null and dm_i.has_method("is_player_indoors"):
				in_desert_in = bool(dm_i.call("is_player_indoors", p))
		in_casino = in_ground_floors or in_mansard or deep_underground or in_desert_in
		# Dry desert gets blowing sandstorms & wind squalls instead of rain (light drizzle allowed near Oasis lagoon)
		var near_oasis := Vector2(p.x - DesertMath.OASIS_CENTER.x, p.z - DesertMath.OASIS_CENTER.y).length() < 260.0
		in_dry_desert = (not DesertMath.is_in_valley_box(p.x, p.z)) and (not near_oasis)

	var should_rain := _rain_amount > 0.12 and not in_casino and not deep_underground and not in_dry_desert
	var was_emitting := _rain_particles.emitting
	_rain_particles.emitting = should_rain
	if should_rain:
		_rain_particles.visible = true
		_rain_particles.amount_ratio = clampf(_rain_amount, 0.15, 1.0)
		if not was_emitting and rate >= 0.999:
			_rain_particles.restart()
	elif rate >= 0.999 or deep_underground or (get_tree() != null and get_tree().paused):
		_rain_particles.visible = false

	if deep_underground or (rate >= 0.999 and _target_weather != WeatherType.STORM):
		_lightning_flash = 0.0
		_lightning_light.light_energy = 0.0


func _update_god_rays() -> void:
	if god_rays_effect == null or sky3d == null or sky3d.sky == null:
		return
	var compat := ConfigManager.is_compatibility_renderer()
	var rays_tier := clampi(int(ConfigManager.graphics.get("god_rays", 1)), 0, 2)
	god_rays_effect.quality_tier = rays_tier
	if compat or rays_tier <= 0:
		god_rays_effect.ray_strength = 0.0
		return
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp else null
	if cam == null or cam.global_position.y < 5.6:
		god_rays_effect.ray_strength = 0.0
		return

	var sun_dir: Vector3 = sky3d.sky._sun_transform.origin.normalized()
	if sun_dir.y <= 0.015:
		god_rays_effect.ray_strength = 0.0
		return

	var cam_fwd: Vector3 = -cam.global_transform.basis.z
	var facing: float = cam_fwd.dot(sun_dir)
	if facing <= 0.16:
		god_rays_effect.ray_strength = 0.0
		return

	var far_sun: Vector3 = cam.global_position + sun_dir * 500.0
	if cam.is_position_behind(far_sun):
		god_rays_effect.ray_strength = 0.0
		return

	var vrect := vp.get_visible_rect().size
	if vrect.x <= 8.0 or vrect.y <= 8.0:
		return
	god_rays_effect.sun_uv = cam.unproject_position(far_sun) / vrect

	var face_w := clampf((facing - 0.16) / 0.52, 0.0, 1.0)
	var alt_w := clampf((sun_dir.y - 0.015) / 0.10, 0.0, 1.0) * lerpf(1.0, 0.42, clampf((sun_dir.y - 0.35) / 0.55, 0.0, 1.0))
	var weather_w := clampf(1.0 - _rain_amount * 0.62, 0.30, 1.0) * (1.0 + clampf(_fog_dens * 55.0, 0.0, 0.35))
	var p_now := cam.global_position
	var open_desert_k := clampf((maxf(absf(p_now.x), absf(p_now.z)) - 220.0) / 80.0, 0.0, 1.0)
	god_rays_effect.ray_strength = clampf(0.95 * face_w * alt_w * weather_w * lerpf(1.0, 0.38, open_desert_k), 0.0, 1.15)
	var warm := clampf(1.0 - sun_dir.y * 1.4, 0.0, 1.0)
	god_rays_effect.ray_color = Color(1.0, lerpf(0.95, 0.78, warm), lerpf(0.86, 0.48, warm), 1.0)
