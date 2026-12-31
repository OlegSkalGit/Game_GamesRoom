class_name WorldBuilder
extends Node3D

const RaceTrackScript := preload("res://scripts/world/race_track.gd")
const FerrisWheelScript := preload("res://scripts/world/ferris_wheel.gd")
const BasementLabyrinthScript := preload("res://scripts/world/basement_labyrinth.gd")
const LavaRealmScript := preload("res://scripts/world/lava_realm.gd")
const AsteroidRealmScript := preload("res://scripts/world/asteroid_realm.gd")
const SkyCloudsScript := preload("res://scripts/world/sky_clouds.gd")
const DesertHubManagerScript := preload("res://scripts/world/desert_hub_manager.gd")

const WATER_LEVEL := 1.6
const TERRAIN_HALF := 256.0
const FERRIS_POS := Vector2(-56.0, 32.0)
const FERRIS_HILL_H := 14.5

var sky3d: Sky3D
var terrain: Terrain3D
var weather: WeatherController
var wildlife: WildlifeController
var casino_room: CasinoRoom
var labyrinth
var lava_realm
var asteroid_realm
var race_track
var ferris_wheel
var sky_clouds
var desert_manager: DesertHubManager
var _valley_detail_culled: bool = false
var _desert_ug_culled: bool = false
var _reflection_probe: ReflectionProbe

var _noise_hills: FastNoiseLite
var _noise_detail: FastNoiseLite
var _water_mat: ShaderMaterial
var _foliage_mats: Array[ShaderMaterial] = []

var _simple_grass_chunks: Array[MultiMeshInstance3D] = []
var _grass_clump_mms: Array[MultiMeshInstance3D] = []
var _fern_mms: Array[MultiMeshInstance3D] = []
var _flower_mms: Array[MultiMeshInstance3D] = []
var _bush_mms: Array[MultiMeshInstance3D] = []
var _rock_mms: Array[MultiMeshInstance3D] = []
var _reed_mm: MultiMeshInstance3D
var _tree_mms: Array[MultiMeshInstance3D] = []
var _tree_lod1_mms: Array[MultiMeshInstance3D] = []
var _tree_sprite_mms: Array[MultiMeshInstance3D] = []
var _tree_shadow_mms: Array[MultiMeshInstance3D] = []
var _weather_orb: MeshInstance3D
var _desert_horizon: Node3D
var _ocean_horizon: MeshInstance3D
var _ocean_mat: ShaderMaterial
var _ocean_opaque_mat: ShaderMaterial
var _road_bulb_mat: StandardMaterial3D
var _road_lanterns: Array[OmniLight3D] = []
var _trail_clear_pts: PackedVector2Array = PackedVector2Array()
var _cobble_clear_pts: PackedVector2Array = PackedVector2Array()
var _god_rays_effect: GodRaysEffect
var _track_spatial: Dictionary = {}
var _baked_track_heights: PackedFloat32Array = PackedFloat32Array()
var _t3d_noise_tex: Texture2D
var _t3d_lightweight_shader: Shader
var _underground_culled: bool = false
var _basement_ext_culled: bool = false
var _labyrinth_visible: bool = true
var _lava_visible: bool = false
var _asteroid_visible: bool = false
var _casino_culled_in_maze: bool = false
var _casino_far_culled: bool = false
var _sg_singleton: Node
var _peak_sky_y: float = 0.0


static func _use_lightweight_terrain_shader() -> bool:
	var drv := RenderingServer.get_current_rendering_driver_name().to_lower()
	return drv.contains("vulkan") or int(ConfigManager.graphics.get("terrain_detail", 0)) == 0


static func _use_low_poly_bush_primary() -> bool:
	var drv := RenderingServer.get_current_rendering_driver_name().to_lower()
	return drv.contains("d3d12") or int(ConfigManager.graphics.get("shadows", 0)) == 0 or float(ConfigManager.graphics.get("foliage_density", 1.0)) <= 0.65


func build_world(player: Node3D, yield_frames: bool = false) -> void:
	var prev_vis := visible
	if yield_frames:
		visible = false
	_init_noises()
	_build_trail_cache()
	race_track = RaceTrackScript.new()
	race_track.name = "MountainRaceTrack"
	race_track.prebuild_frames()
	_index_track_spatial()

	_build_sky3d()
	_build_terrain3d(player)
	if yield_frames:
		await get_tree().process_frame

	race_track.terrain_height_fn = Callable(self, "sample_height")
	add_child(race_track)

	_build_lakes_and_rocks()
	_build_cobblestone_and_trails()
	_build_ocean_horizon(Vector2(-0.5, -0.5))
	desert_manager = DesertHubManagerScript.new()
	add_child(desert_manager)
	desert_manager.setup(player, Callable(self, "sample_height"), Callable(self, "_sample_procedural_height"))
	_desert_horizon = desert_manager.get_node_or_null("HorizonSectors") as Node3D
	if yield_frames:
		await get_tree().process_frame
	_build_cosmo_forest()
	_build_simple_grass_and_plants(player)
	if yield_frames:
		await get_tree().process_frame
	_build_outdoor_gadgets()

	ferris_wheel = FerrisWheelScript.new()
	ferris_wheel.name = "FerrisWheel"
	ferris_wheel.position = Vector3(FERRIS_POS.x, sample_height(FERRIS_POS.x, FERRIS_POS.y), FERRIS_POS.y)
	ferris_wheel.rotation.y = 0.58
	add_child(ferris_wheel)

	sky_clouds = SkyCloudsScript.new()
	sky_clouds.name = "SkyClouds"
	add_child(sky_clouds)
	sky_clouds.setup(ferris_wheel.position, ferris_wheel.rotation.y, Callable(self, "sample_height"))
	sky_clouds.set_player(player)

	casino_room = CasinoRoom.new()
	casino_room.name = "CasinoRoom"
	casino_room.position = Vector3(0.0, 6.05, 0.0)
	add_child(casino_room)
	if yield_frames:
		await get_tree().process_frame

	labyrinth = BasementLabyrinthScript.new()
	labyrinth.name = "BasementLabyrinth"
	add_child(labyrinth)
	labyrinth.prepare_lazy(player)

	lava_realm = LavaRealmScript.new()
	lava_realm.name = "LavaRealm"
	add_child(lava_realm)
	lava_realm.prepare_lazy(player)

	asteroid_realm = AsteroidRealmScript.new()
	asteroid_realm.name = "AsteroidRealm"
	add_child(asteroid_realm)
	asteroid_realm.prepare_lazy(player, casino_room)

	weather = WeatherController.new()
	weather.name = "WeatherController"
	add_child(weather)
	weather.setup(sky3d, _water_mat, _foliage_mats, player)
	weather.god_rays_effect = _god_rays_effect
	weather.bind_world_lights(ferris_wheel, casino_room, _road_bulb_mat, _road_lanterns, sky_clouds)

	wildlife = WildlifeController.new()
	wildlife.name = "WildlifeController"
	add_child(wildlife)
	wildlife.setup(Callable(self, "sample_height"), WATER_LEVEL, player)

	ConfigManager.graphics_changed.connect(_apply_graphics_settings)
	_apply_graphics_settings()
	update_zone_visibility(player.global_position if player else Vector3(0.0, 6.12, 4.4))
	if yield_frames:
		visible = prev_vis


func _exit_tree() -> void:
	if ConfigManager.graphics_changed.is_connected(_apply_graphics_settings):
		ConfigManager.graphics_changed.disconnect(_apply_graphics_settings)
	_t3d_tex_mem.clear()
	_foliage_mats.clear()
	_t3d_noise_tex = null
	_ocean_mat = null
	_ocean_opaque_mat = null
	DesertHubBase.clear_mat_cache()
	PbrMat.clear_cache()


func set_world_focus(target: Node3D, snap_now: bool = false) -> void:
	if target == null:
		return
	update_zone_visibility(target.global_position)
	if _underground_culled and not snap_now:
		if weather:
			weather.player_node = target
		return
	if terrain:
		var vp_cam := get_viewport().get_camera_3d() if get_viewport() else null
		if vp_cam:
			terrain.set_camera(vp_cam)
		if terrain.clipmap_target != target:
			terrain.clipmap_target = target
		if terrain.collision_target != target:
			terrain.collision_target = target
		if snap_now and terrain.has_method(&"snap"):
			terrain.call(&"snap")
	_peak_sky_y = target.global_position.y
	if weather:
		weather.player_node = target
	RenderingServer.global_shader_parameter_set(&"sgt_player_position", target.global_position)


func update_zone_visibility(p_pos: Vector3) -> void:
	# -1. Cosmic Asteroid Zone (Y >= 2600m): toggle 10 km AsteroidRealm and cull Earth surface/interior
	var in_asteroid := p_pos.y >= PlayerController.ASTEROID_MIN_Y
	if is_instance_valid(asteroid_realm) and (in_asteroid != _asteroid_visible or asteroid_realm.visible != in_asteroid):
		_asteroid_visible = in_asteroid
		asteroid_realm.set_zone_active(in_asteroid)
		if terrain:
			terrain.visible = not in_asteroid
		for ch in get_children():
			if ch == labyrinth or ch == lava_realm or ch == asteroid_realm or ch == casino_room or ch == weather or ch == sky3d or ch == _reflection_probe:
				continue
			if ch is Node3D:
				(ch as Node3D).visible = (not in_asteroid) and (not _underground_culled)
		_set_exterior_heavy_nodes((not in_asteroid) and (not _underground_culled) and (not _basement_ext_culled))
		if in_asteroid and is_instance_valid(casino_room):
			casino_room.visible = false
			casino_room.set_process(false)
		elif not in_asteroid and is_instance_valid(casino_room) and not _casino_culled_in_maze and not _casino_far_culled:
			casino_room.visible = true
			casino_room.set_process(true)

	var in_valley := DesertMath.is_in_valley_box(p_pos.x, p_pos.z)
	# 0. Show Volcanic Lava dimension ONLY below -36m inside the Valley and disable it everywhere else
	var in_lava := (not in_asteroid) and in_valley and p_pos.y < -36.0
	if is_instance_valid(lava_realm) and (in_lava != _lava_visible or lava_realm.visible != in_lava):
		_lava_visible = in_lava
		lava_realm.set_zone_active(in_lava)

	# 1. Show dungeon (BasementLabyrinth) + LabStairTunnel ONLY inside/descending it in the Valley
	var in_lab_or_shaft := (not in_asteroid) and (not in_lava) and in_valley and (p_pos.y < -1.5)
	var near_lab_stairs := (not in_asteroid) and (not in_lava) and in_valley and (p_pos.y < 5.6 and p_pos.x > 2.5 and p_pos.x < 21.5 and p_pos.z > -10.5 and p_pos.z < 9.5)
	var want_lab := in_lab_or_shaft or near_lab_stairs
	if is_instance_valid(labyrinth) and (want_lab != _labyrinth_visible or labyrinth.visible != want_lab):
		if want_lab and labyrinth.has_method("ensure_built"):
			labyrinth.ensure_built()
		_labyrinth_visible = want_lab
		labyrinth.visible = want_lab
		labyrinth.set_process(want_lab)
	if is_instance_valid(casino_room):
		var tun: Node3D = casino_room.get_lab_stair_tunnel()
		if is_instance_valid(tun) and tun.visible != want_lab:
			tun.visible = want_lab
		casino_room.set_upper_floor_shadows_enabled(absf(p_pos.x) < 28.0 and absf(p_pos.z) < 18.0 and p_pos.y >= 4.5 and p_pos.y < 24.0)

	# 2. When deep inside dungeon past the stair tunnel bend (or inside Lava), hide CasinoRoom so ONLY active zone renders
	#    LabStairTunnel remains visible independently so looking toward exit NEVER shows a black square!
	var want_casino_cull := _casino_culled_in_maze
	if in_asteroid or in_lava or (p_pos.y < -10.5 and (p_pos.z < -30.5 or absf(p_pos.x - 14.5) > 6.5)):
		want_casino_cull = true
	elif p_pos.y > -9.2 or (p_pos.z >= -23.5 and absf(p_pos.x - 14.5) <= 5.0):
		want_casino_cull = false
	if is_instance_valid(casino_room) and want_casino_cull != _casino_culled_in_maze:
		_casino_culled_in_maze = want_casino_cull
		var show_cas := (not _casino_culled_in_maze) and (not _casino_far_culled) and (not in_asteroid)
		casino_room.visible = show_cas
		casino_room.set_process(show_cas)

	# 3. Inside windowless Casino Basement (X:-19.6..19.6, Z:-8.6..8.6, Y<3.65) or enclosed LabStairTunnel,
	#    hide heavy outdoor trees/foliage/track/sun-shadows while leaving outdoor meadows untouched!
	var want_bsm_cull := _basement_ext_culled
	if not _underground_culled and not in_asteroid:
		var in_bsm_box := p_pos.y < 3.65 and absf(p_pos.x) < 19.6 and absf(p_pos.z) < 8.6
		var in_lab_shaft := p_pos.y < 0.5 and absf(p_pos.x - 14.5) < 2.1 and p_pos.z < -2.0 and p_pos.z > -27.5
		var in_lab_guard := p_pos.y < 1.0 and absf(p_pos.x - 14.5) < 2.5 and p_pos.z < -1.5 and p_pos.z > -28.0
		if in_bsm_box or in_lab_shaft:
			want_bsm_cull = true
		elif p_pos.y > 4.35 or ((absf(p_pos.x) >= 20.1 or absf(p_pos.z) >= 9.1) and not in_lab_guard):
			want_bsm_cull = false
		if want_bsm_cull != _basement_ext_culled:
			_set_basement_heavy_cull(want_bsm_cull)

	# 4. Snap Terrain3D clipmap back to high-detail LOD0 when descending from sky onto ground inside Valley
	if (not in_asteroid) and in_valley:
		_peak_sky_y = maxf(_peak_sky_y, p_pos.y)
		if p_pos.y < 34.0 and _peak_sky_y >= 46.0 and not _underground_culled and not _basement_ext_culled:
			_peak_sky_y = p_pos.y
			if terrain and terrain.has_method(&"snap"):
				terrain.call(&"snap")
	# 5. Distance-cull heavy small Valley flora when far out in the Desert (keeps Casino/Trees/Ferris/Sky visible!)
	if not _underground_culled and not _basement_ext_culled and not in_asteroid:
		var r_xz := Vector2(p_pos.x, p_pos.z).length()
		var want_vd_cull := r_xz > 380.0
		if want_vd_cull != _valley_detail_culled:
			_valley_detail_culled = want_vd_cull
			var fl_vis := not want_vd_cull
			for mm_arr in [_simple_grass_chunks, _grass_clump_mms, _fern_mms, _flower_mms, _bush_mms]:
				for m_n: Node3D in mm_arr:
					if is_instance_valid(m_n):
						m_n.visible = fl_vis
			if is_instance_valid(_reed_mm):
				_reed_mm.visible = fl_vis
			if is_instance_valid(wildlife):
				wildlife.visible = fl_vis
				wildlife.set_process(fl_vis)
		var want_cas_far := r_xz > 460.0 and p_pos.y < 55.0
		if want_cas_far != _casino_far_culled:
			_casino_far_culled = want_cas_far
			if is_instance_valid(casino_room):
				var show_cas_f := (not _casino_culled_in_maze) and (not _casino_far_culled)
				casino_room.visible = show_cas_f
				casino_room.set_process(show_cas_f)
		var want_dug := is_instance_valid(desert_manager) and desert_manager.is_player_underground_desert(p_pos)
		if want_dug != _desert_ug_culled:
			_desert_ug_culled = want_dug
			var ext_ok := not want_dug
			if is_instance_valid(_ocean_horizon):
				_ocean_horizon.visible = ext_ok
			if is_instance_valid(sky_clouds):
				sky_clouds.visible = ext_ok
				sky_clouds.set_process(ext_ok)
				sky_clouds.set_physics_process(ext_ok)
			if is_instance_valid(desert_manager):
				desert_manager.set_underground_desert_mode(want_dug)
			if sky3d:
				var sh_tier_d := int(ConfigManager.graphics.get("shadows", 1))
				if sky3d.sun:
					sky3d.sun.shadow_enabled = ext_ok and (sh_tier_d > 0) and (weather == null or weather.get_sun_y() > -0.02)
				if sky3d.moon:
					sky3d.moon.shadow_enabled = ext_ok and (sh_tier_d >= 3) and (weather != null and weather.get_sun_y() <= -0.02)
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam:
		var dist_scale := clampf(float(ConfigManager.graphics.get("view_distance", 0.65)), 0.35, 1.50)
		var sky_far := compute_outdoor_far(cam.global_position.y, dist_scale)
		var target_far := 6500.0 if in_asteroid else (260.0 if in_lava else (76.0 if (_underground_culled or _basement_ext_culled) else sky_far))
		if absf(cam.far - target_far) > 1.0:
			cam.far = target_far


static func compute_outdoor_far(altitude_y: float, dist_scale: float) -> float:
	var alt_bonus := clampf((altitude_y - 22.0) * 44.0, 0.0, 36000.0)
	return minf(44000.0, maxf(6500.0, 9500.0 * dist_scale) + alt_bonus)


func _set_exterior_heavy_nodes(ext_vis: bool) -> void:
	var sh_on := int(ConfigManager.graphics.get("shadows", 1)) >= 1
	for mm_arr in [_simple_grass_chunks, _grass_clump_mms, _fern_mms, _flower_mms, _bush_mms, _rock_mms, _tree_mms, _tree_lod1_mms, _tree_sprite_mms]:
		for m_n: Node3D in mm_arr:
			if is_instance_valid(m_n):
				m_n.visible = ext_vis
	for sh_n: Node3D in _tree_shadow_mms:
		if is_instance_valid(sh_n):
			sh_n.visible = ext_vis and sh_on
			sh_n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	if not ext_vis:
		if _sg_singleton == null:
			_sg_singleton = get_node_or_null("/root/SimpleGrass")
		if is_instance_valid(_sg_singleton) and bool(_sg_singleton.get("interactive")):
			_sg_singleton.call("set_interactive", false)
	if is_instance_valid(_reed_mm):
		_reed_mm.visible = ext_vis
	if is_instance_valid(_weather_orb):
		_weather_orb.visible = ext_vis
	if is_instance_valid(_desert_horizon):
		_desert_horizon.visible = ext_vis
	if is_instance_valid(desert_manager):
		desert_manager.visible = ext_vis
		desert_manager.set_process(ext_vis)
		desert_manager.set_desert_suspended(not ext_vis)
	if is_instance_valid(_ocean_horizon):
		_ocean_horizon.visible = ext_vis and not _desert_ug_culled
	if is_instance_valid(_reflection_probe):
		_reflection_probe.visible = ext_vis
	if is_instance_valid(race_track):
		race_track.visible = ext_vis
		race_track.set_process(ext_vis)
		race_track.set_physics_process(ext_vis)
	if is_instance_valid(ferris_wheel):
		ferris_wheel.visible = ext_vis
		ferris_wheel.set_process(ext_vis)
		ferris_wheel.set_physics_process(ext_vis)
	if is_instance_valid(sky_clouds):
		var sc_vis := ext_vis and not _desert_ug_culled
		sky_clouds.visible = sc_vis
		sky_clouds.set_process(sc_vis)
		sky_clouds.set_physics_process(sc_vis)
	if is_instance_valid(wildlife):
		wildlife.visible = ext_vis
		wildlife.set_process(ext_vis)


func _set_basement_heavy_cull(culled: bool) -> void:
	if _basement_ext_culled == culled:
		return
	_basement_ext_culled = culled
	_set_exterior_heavy_nodes(not culled)
	if sky3d:
		if sky3d.sun:
			var sh_tier := int(ConfigManager.graphics.get("shadows", 1))
			sky3d.sun.shadow_enabled = (not culled) and (sh_tier > 0) and (weather == null or weather.get_sun_y() > -0.02)
		if sky3d.moon:
			var sh_tier_m := int(ConfigManager.graphics.get("shadows", 1))
			sky3d.moon.shadow_enabled = (not culled) and (sh_tier_m >= 2) and (weather != null and weather.get_sun_y() <= -0.02)


func set_underground_cull(culled: bool) -> void:
	if _underground_culled == culled:
		return
	_underground_culled = culled
	var ext_vis := not culled
	if culled:
		_basement_ext_culled = false
	for ch in get_children():
		if ch == labyrinth or ch == lava_realm or ch == asteroid_realm or ch == casino_room or ch == weather or ch == sky3d or ch == _reflection_probe:
			continue
		if is_instance_valid(casino_room) and ch == casino_room.get_lab_stair_tunnel():
			continue
		if ch is Node3D:
			(ch as Node3D).visible = ext_vis
	_set_exterior_heavy_nodes(ext_vis)
	if sky3d:
		if culled:
			sky3d.hide_sky()
			if sky3d.sun:
				sky3d.sun.shadow_enabled = false
			if sky3d.moon:
				sky3d.moon.shadow_enabled = false
		else:
			sky3d.show_sky()
			var clouds_tier := clampi(int(ConfigManager.graphics.get("clouds_quality", 1)), 0, 2)
			sky3d.clouds_enabled = clouds_tier > 0
			var sh_tier := int(ConfigManager.graphics.get("shadows", 1))
			if sky3d.sun:
				sky3d.sun.shadow_enabled = (sh_tier > 0) and (weather == null or weather.get_sun_y() > -0.02)
			if sky3d.moon:
				sky3d.moon.shadow_enabled = (sh_tier >= 2) and (weather != null and weather.get_sun_y() <= -0.02)
	if ext_vis and weather and weather.player_node:
		set_world_focus(weather.player_node, true)


func _init_noises() -> void:
	_noise_hills = FastNoiseLite.new()
	_noise_hills.seed = 202604
	_noise_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_hills.frequency = 0.0075
	_noise_hills.fractal_octaves = 4

	_noise_detail = FastNoiseLite.new()
	_noise_detail.seed = 7731
	_noise_detail.noise_type = FastNoiseLite.TYPE_PERLIN
	_noise_detail.frequency = 0.026
	_noise_detail.fractal_octaves = 3


static func cobble_road_x(z: float) -> float:
	# Winding S-curve cobblestone road from Casino South entrance (0, 12.5) to Race Pit Stop (-16, 65.5)
	var u := clampf((z - 12.5) / (65.5 - 12.5), 0.0, 1.0)
	var su := u * u * (3.0 - 2.0 * u)
	return lerpf(0.0, -16.0, su) + sin(u * TAU * 1.15) * 9.5 * sin(u * PI)


static func mirror_trail_pos(u: float) -> Vector2:
	# Winding woodland trail from Cobble bend (-6, 22) -> (-26, 8) -> Mirror Lake Pier (-38, -16)
	var su := u * u * (3.0 - 2.0 * u)
	var p := Vector2(-6.0, 22.0).lerp(Vector2(-38.0, -16.0), su)
	p += Vector2(-6.5 * sin(u * PI * 1.5), 5.0 * sin(u * TAU))
	return p


static func east_trail_pos(u: float) -> Vector2:
	# Winding trail from Cobble bend (+4, 24) -> (24, 18) -> East Weather Altar (40, 22)
	var su := u * u * (3.0 - 2.0 * u)
	var p := Vector2(4.0, 24.0).lerp(Vector2(40.0, 22.0), su)
	p.y += sin(u * TAU) * 7.5
	return p


static func ferris_trail_pos(u: float) -> Vector2:
	# Winding path climbing West hill from Courtyard (-14, 22) straight to Ferris Wheel stairs (-52.9, 36.7)
	var su := u * u * (3.0 - 2.0 * u)
	var dest := FERRIS_POS + Vector2(sin(0.58), cos(0.58)) * 5.6
	var p := Vector2(-14.0, 22.0).lerp(dest, su)
	p.y += sin(u * PI) * 3.5
	return p


static func estimate_mountain_base(x: float, z: float) -> float:
	var dist := Vector2(x, z).length()
	var rim := clampf((dist - 120.0) / 110.0, 0.0, 1.0)
	return 1.5 + rim * rim * 26.0


func _build_trail_cache() -> void:
	_trail_clear_pts.clear()
	_cobble_clear_pts.clear()
	for i: int in range(140):
		var cz := lerpf(11.5, 66.5, float(i) / 139.0)
		_cobble_clear_pts.append(Vector2(cobble_road_x(cz), cz))
	for i: int in range(96):
		var u := float(i) / 95.0
		_trail_clear_pts.append(mirror_trail_pos(u))
		_trail_clear_pts.append(east_trail_pos(u))
		_trail_clear_pts.append(ferris_trail_pos(u))


func _index_track_spatial() -> void:
	_track_spatial.clear()
	if race_track == null or race_track.frames.is_empty():
		return
	for idx: int in range(race_track.frames.size()):
		var fp: Vector3 = race_track.frames[idx]["pos"]
		var cx := int(floor(fp.x / 16.0))
		var cz := int(floor(fp.z / 16.0))
		var key := Vector2i(cx, cz)
		if not _track_spatial.has(key):
			_track_spatial[key] = []
		(_track_spatial[key] as Array).append(fp)


func _is_near_road_or_track(x: float, z: float, margin: float = 4.5, clear_trails: bool = true) -> bool:
	if absf(x) < (21.5 + margin) and absf(z) < (11.0 + margin):
		return true
	if z >= 10.5 and z <= 70.0:
		if _cobble_clear_pts.is_empty():
			if absf(x - cobble_road_x(z)) < maxf(2.45, margin):
				return true
		else:
			var cob_r := 2.4 + maxf(0.95, margin * 0.45)
			var cob_r2 := cob_r * cob_r
			for cp: Vector2 in _cobble_clear_pts:
				var dx := cp.x - x
				var dz := cp.y - z
				if dx * dx + dz * dz < cob_r2:
					return true
	if clear_trails:
		var trail_r2 := pow(clampf(margin * 0.85, 1.95, 2.55), 2.0)
		for tp: Vector2 in _trail_clear_pts:
			var dx := tp.x - x
			var dz := tp.y - z
			if dx * dx + dz * dz < trail_r2:
				return true
		if Vector2(x + 42.0, z + 18.0).length() < 4.8 or Vector2(x + 30.0, z - 8.0).length() < 2.2 or Vector2(x - 40.0, z - 22.0).length() < 2.2:
			return true
	if DesertMath.is_near_pass(x, z, 3.5):
		return true
	if Vector2(x + 16.0, z - 68.0).length() < 16.0 + margin:
		return true
	if Vector2(x - FERRIS_POS.x, z - FERRIS_POS.y).length() < 15.5 + margin:
		return true
	if not _track_spatial.is_empty():
		var cx := int(floor(x / 16.0))
		var cz := int(floor(z / 16.0))
		var lim := 7.6 + margin
		var lim2 := lim * lim
		for ox: int in [-1, 0, 1]:
			for oz: int in [-1, 0, 1]:
				var key := Vector2i(cx + ox, cz + oz)
				if not _track_spatial.has(key):
					continue
				for fp: Vector3 in _track_spatial[key]:
					var dx := fp.x - x
					var dz := fp.z - z
					if dx * dx + dz * dz < lim2:
						return true
	return false


func sample_height(x: float, z: float) -> float:
	if not DesertMath.is_in_valley_box(x, z):
		return DesertMath.sample_desert_height(x, z)
	if _baked_track_heights.size() == 512 * 512:
		var fx := clampf(x + TERRAIN_HALF, 0.0, 510.999)
		var fz := clampf(z + TERRAIN_HALF, 0.0, 510.999)
		var ix := int(floor(fx))
		var iz := int(floor(fz))
		var tx := fx - float(ix)
		var tz := fz - float(iz)
		var r0 := iz * 512 + ix
		var h00 := _baked_track_heights[r0]
		var h10 := _baked_track_heights[r0 + 1]
		var h01 := _baked_track_heights[r0 + 512]
		var h11 := _baked_track_heights[r0 + 513]
		return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)
	return _sample_procedural_height(x, z)


func _sample_procedural_height(x: float, z: float) -> float:
	var h := 4.8
	h += _noise_hills.get_noise_2d(x, z) * 9.5
	h += _noise_detail.get_noise_2d(x, z) * 1.7

	var dist := Vector2(x, z).length()
	var rim := clampf((dist - 120.0) / 110.0, 0.0, 1.0)
	h += rim * rim * 30.0

	# West Mirror Lake around (-68, -28)
	var d_lake1 := Vector2(x + 68.0, z + 28.0).length()
	h = lerpf(h, -2.6, smoothstep_inv(18.0, 44.0, d_lake1) * 0.92)

	# East Forest Lake around (72, 34) with pine island at (78, 38)
	var d_lake2 := Vector2(x - 72.0, z - 34.0).length()
	h = lerpf(h, -2.8, smoothstep_inv(22.0, 50.0, d_lake2) * 0.92)
	var d_island := Vector2(x - 78.0, z - 38.0).length()
	h += smoothstep_inv(3.0, 11.0, d_island) * 5.2

	# South Scenic Pond around (25.5, 54.0) — clear of mountain race track ramp
	var d_lake3 := Vector2(x - 25.5, z - 54.0).length()
	h = lerpf(h, -1.65, smoothstep_inv(9.5, 22.0, d_lake3) * 0.88)

	# Center Casino Complex Plaza (X:-22..22, Z:-12..12), elevation 6.0m
	var d_plaza := maxf(maxf(absf(x) - 10.5, 0.0), absf(z))
	h = lerpf(h, 6.0, smoothstep_inv(12.5, 25.0, d_plaza))

	# Clean underground basin under the entire Casino complex (tucked cleanly underneath 23.2m x 12.2m travertine terrace!)
	if absf(x) < 22.8 and absf(z) < 11.4:
		var wx_in := 1.0
		if absf(x) > 20.2:
			wx_in = clampf((22.8 - absf(x)) / 2.6, 0.0, 1.0)
		var wz_in := 1.0
		if absf(z) > 9.2:
			wz_in = clampf((11.4 - absf(z)) / 2.2, 0.0, 1.0)
		var b_mask := wx_in * wz_in
		b_mask = b_mask * b_mask * (3.0 - 2.0 * b_mask)
		h = lerpf(h, 1.15, b_mask)

	# Smoothly graded Race Pit Stop Station pad around (-16.0, 66.5)
	var d_pit := Vector2(x + 16.0, z - 66.5).length()
	h = lerpf(h, 6.18, smoothstep_inv(11.0, 20.0, d_pit))

	# Winding S-curve Cobblestone Road from Casino (0, 12.5) to Pit Stop (-16, 65.5)
	if z >= 10.0 and z <= 68.0:
		var rc_x := cobble_road_x(z)
		var d_road := absf(x - rc_x)
		var u_r := clampf((z - 12.5) / (65.5 - 12.5), 0.0, 1.0)
		var road_target_h := lerpf(6.0, 6.18, u_r) - sin(u_r * PI) * 1.15
		h = lerpf(h, road_target_h, smoothstep_inv(2.2, 6.2, d_road) * 0.88)

	# Dramatic North Mountain Gorge chasm beneath the Track Canyon Jump (56, -146)
	var d_gorge := Vector2(x - 56.0, z + 146.0).length()
	h = lerpf(h, 3.2, smoothstep_inv(10.0, 22.0, d_gorge) * 0.90)

	# Scenic West Hill to the left of Casino for the climbable Ferris Wheel (-56, 32)
	var d_ferris := Vector2(x - FERRIS_POS.x, z - FERRIS_POS.y).length()
	h = lerpf(h, FERRIS_HILL_H, smoothstep_inv(8.0, 26.0, d_ferris))

	# Carve 4 open Valley exit corridors cleanly beneath elevated sections of race_track.gd
	var pass_c := DesertMath.pass_carve_sample(x, z)
	if pass_c.x > 0.001:
		h = lerpf(h, pass_c.y, pass_c.x)

	return h


static func smoothstep_inv(edge0: float, edge1: float, v: float) -> float:
	var t := clampf((v - edge0) / maxf(edge1 - edge0, 0.001), 0.0, 1.0)
	return 1.0 - (t * t * (3.0 - 2.0 * t))


func _build_sky3d() -> void:
	sky3d = Sky3D.new()
	sky3d.name = "Sky3D"
	add_child(sky3d)

	# Set golden late-afternoon summer angle for rich landscape shadows & volume
	if sky3d.tod:
		sky3d.tod.celestials_calculations = 1 # REALISTIC
		sky3d.tod.latitude = deg_to_rad(48.0)
		sky3d.tod.longitude = deg_to_rad(30.0)
		sky3d.tod.utc = 2.0
		sky3d.tod.month = 6
		sky3d.tod.day = 21

	sky3d.current_time = 15.8
	sky3d.minutes_per_day = 28.0
	sky3d.update_interval = 0.08
	sky3d.game_time_enabled = true
	sky3d.clouds_enabled = true
	sky3d.fog_enabled = true
	sky3d.sun_energy = 1.85
	sky3d.skydome_energy = 1.25
	sky3d.sky_contribution = 0.88
	sky3d.ambient_energy = 0.62

	if sky3d.sky:
		sky3d.sky.atm_darkness = 0.08
		sky3d.sky.atm_sun_intensity = 24.0
		sky3d.sky.atm_day_tint = Color(0.56, 0.82, 1.0)
		sky3d.sky.atm_thickness = 0.62
		sky3d.sky.ground_color = Color(0.20, 0.54, 0.88)
		sky3d.sky.fog_sea_level = WATER_LEVEL
		sky3d.sky.fog_start = 260.0
		sky3d.sky.fog_end = 7500.0
		sky3d.sky.fog_density = 0.00004
		sky3d.sky.fog_visible = false
		sky3d.sky.cumulus_coverage = 0.40
		sky3d.sky.cumulus_intensity = 1.45
		sky3d.sky.cirrus_coverage = 0.38
		sky3d.sky.cirrus_intensity = 2.2

	if sky3d.environment:
		ConfigManager.apply_to_environment(sky3d.environment)

	var comp := Compositor.new()
	_god_rays_effect = GodRaysEffect.new()
	comp.compositor_effects = [_god_rays_effect]
	sky3d.compositor = comp

	_reflection_probe = ReflectionProbe.new()
	_reflection_probe.name = "SkyReflectionProbe"
	_reflection_probe.size = Vector3(540.0, 140.0, 540.0)
	_reflection_probe.position = Vector3(0.0, 28.0, 0.0)
	_reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_reflection_probe.box_projection = true
	_reflection_probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	_reflection_probe.intensity = 1.0
	_reflection_probe.enable_shadows = int(ConfigManager.graphics.get("shadows", 3)) >= 2
	add_child(_reflection_probe)


var _t3d_tex_mem: Dictionary = {}


func _register_foliage_mats(mesh: Mesh) -> void:
	if mesh == null:
		return
	for s: int in range(mesh.get_surface_count()):
		var mat := mesh.surface_get_material(s)
		if mat is ShaderMaterial and not _foliage_mats.has(mat):
			_foliage_mats.append(mat as ShaderMaterial)


func _build_mesh_reg(build_fn: Callable, register_foliage: bool = false) -> ArrayMesh:
	var built := build_fn.call() as ArrayMesh
	if built != null and register_foliage:
		_register_foliage_mats(built)
	return built


func _to_bptc_t3d_tex(img: Image) -> ImageTexture:
	if img.get_format() != Image.FORMAT_RGBA8 and not img.is_compressed():
		img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	if not img.is_compressed():
		img.compress(Image.COMPRESS_BPTC)
	return ImageTexture.create_from_image(img)


func _ensure_t3d_image_tex(tex: Texture2D, mem_key: String = "", target_sz: int = 1024) -> ImageTexture:
	if tex == null:
		return null
	var full_key := "%s_%d" % [mem_key, target_sz] if mem_key != "" else ""
	if full_key != "" and _t3d_tex_mem.has(full_key):
		return _t3d_tex_mem[full_key] as ImageTexture
	var img := tex.get_image()
	if img.get_width() == target_sz and img.get_height() == target_sz and img.get_format() == Image.FORMAT_BPTC_RGBA and img.has_mipmaps():
		var cached_out := ImageTexture.create_from_image(img)
		if full_key != "":
			_t3d_tex_mem[full_key] = cached_out
		return cached_out
	img.decompress()
	if img.get_width() != target_sz or img.get_height() != target_sz:
		img.resize(target_sz, target_sz, Image.INTERPOLATE_BILINEAR)
	var out := _to_bptc_t3d_tex(img)
	if full_key != "":
		_t3d_tex_mem[full_key] = out
	return out


func _pack_polyhaven_terrain_pair(folder: String) -> Array[Texture2D]:
	var p_base := "res://assets/textures/pbr/%s" % folder
	if not ResourceLoader.exists(p_base + "/diff.jpg") or not ResourceLoader.exists(p_base + "/nor.jpg") or not ResourceLoader.exists(p_base + "/rough.jpg"):
		return []
	var diff_tex := load(p_base + "/diff.jpg") as Texture2D
	var nor_tex := load(p_base + "/nor.jpg") as Texture2D
	var rgh_tex := load(p_base + "/rough.jpg") as Texture2D
	if diff_tex == null or nor_tex == null or rgh_tex == null:
		return []

	var diff_img := diff_tex.get_image()
	var nor_img := nor_tex.get_image()
	var rgh_img := rgh_tex.get_image()
	diff_img.decompress()
	nor_img.decompress()
	rgh_img.decompress()
	diff_img.clear_mipmaps()
	nor_img.clear_mipmaps()
	rgh_img.clear_mipmaps()
	diff_img.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)
	nor_img.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)
	rgh_img.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)
	diff_img.clear_mipmaps()
	nor_img.clear_mipmaps()
	rgh_img.clear_mipmaps()
	diff_img.convert(Image.FORMAT_RGBA8)
	nor_img.convert(Image.FORMAT_RGBA8)
	rgh_img.convert(Image.FORMAT_R8)

	var d_bytes: PackedByteArray = diff_img.get_data()
	var n_bytes: PackedByteArray = nor_img.get_data()
	var r_bytes: PackedByteArray = rgh_img.get_data()
	for idx: int in range(1048576):
		var rv := r_bytes[idx]
		var a_i := idx * 4 + 3
		d_bytes[a_i] = 255 - (rv * 166) / 255
		n_bytes[a_i] = clampi(rv, 64, 250)

	var diff_out := Image.create_from_data(1024, 1024, false, Image.FORMAT_RGBA8, d_bytes)
	var nor_out := Image.create_from_data(1024, 1024, false, Image.FORMAT_RGBA8, n_bytes)
	return [_to_bptc_t3d_tex(diff_out), _to_bptc_t3d_tex(nor_out)]


func _build_terrain3d(player: Node3D) -> void:
	terrain = Terrain3D.new()
	terrain.name = "Terrain3D"
	terrain.free_editor_textures = false
	terrain.vertex_spacing = 1.0
	terrain.mesh_lods = 7
	terrain.mesh_size = 48
	terrain.collision_mode = 1
	terrain.collision_layer = 4
	terrain.collision_radius = 72
	terrain.collision_shape_size = 16
	if player:
		terrain.clipmap_target = player
		terrain.collision_target = player

	if _t3d_noise_tex == null:
		var n_img := _noise_detail.get_seamless_image(128, 128)
		n_img.generate_mipmaps()
		_t3d_noise_tex = ImageTexture.create_from_image(n_img)
	if _t3d_lightweight_shader == null:
		_t3d_lightweight_shader = load("res://addons/terrain_3d/extras/shaders/lightweight.gdshader") as Shader

	var mat := Terrain3DMaterial.new()
	mat.world_background = 0
	mat.auto_shader_enabled = true
	var use_lw := _use_lightweight_terrain_shader()
	mat.dual_scaling_enabled = not use_lw
	mat.macro_variation_enabled = true
	if use_lw and _t3d_lightweight_shader != null:
		mat.shader_override = _t3d_lightweight_shader
		mat.shader_override_enabled = true
	mat.set_shader_param("noise_texture", _t3d_noise_tex)
	mat.set_shader_param("auto_slope", 0.72)
	mat.set_shader_param("blend_sharpness", 0.42)
	terrain.material = mat

	var assets := Terrain3DAssets.new()
	var has_2k_t3d := ResourceLoader.exists("res://assets/textures/terrain_2k/meadow_alb_ht.png") and ResourceLoader.exists("res://assets/textures/terrain_2k/cliff_alb_ht.png")
	var t3d_sz := 1024
	var floor_pair: Array[Texture2D] = []
	var sand_pair: Array[Texture2D] = []

	# Slot 0: Rich Forest Meadow (pre-packed 2K forrest_ground_01 or 1K fallback)
	var ta_grass := Terrain3DTextureAsset.new()
	ta_grass.name = "MeadowGrass"
	ta_grass.id = 0
	if has_2k_t3d:
		ta_grass.albedo_texture = _ensure_t3d_image_tex(load("res://assets/textures/terrain_2k/meadow_alb_ht.png") as Texture2D, "meadow_alb_ht", t3d_sz)
		ta_grass.normal_texture = _ensure_t3d_image_tex(load("res://assets/textures/terrain_2k/meadow_nrm_rgh.png") as Texture2D, "meadow_nrm_rgh", t3d_sz)
		ta_grass.albedo_color = Color(0.64, 0.76, 0.50)
		floor_pair = [ta_grass.albedo_texture, ta_grass.normal_texture]
	else:
		floor_pair = _pack_polyhaven_terrain_pair("coast_sand_01")
		if floor_pair.size() == 2:
			ta_grass.albedo_texture = floor_pair[0]
			ta_grass.normal_texture = floor_pair[1]
			ta_grass.albedo_color = Color(0.55, 0.68, 0.42)
	ta_grass.uv_scale = 0.16
	ta_grass.normal_depth = 1.20
	ta_grass.ao_strength = 0.65
	ta_grass.detiling_rotation = 0.28
	ta_grass.detiling_shift = 0.28
	assets.set_texture_asset(0, ta_grass)

	# Slot 1: Granite Cliff Rock (2K Rock058 or 1K fallback)
	var ta_rock := Terrain3DTextureAsset.new()
	ta_rock.name = "CliffRock"
	ta_rock.id = 1
	if has_2k_t3d:
		ta_rock.albedo_texture = _ensure_t3d_image_tex(load("res://assets/textures/terrain_2k/cliff_alb_ht.png") as Texture2D, "cliff_alb_ht", t3d_sz)
		ta_rock.normal_texture = _ensure_t3d_image_tex(load("res://assets/textures/terrain_2k/cliff_nrm_rgh.png") as Texture2D, "cliff_nrm_rgh", t3d_sz)
		ta_rock.albedo_color = Color(0.76, 0.74, 0.70)
	else:
		var rock_pair := _pack_polyhaven_terrain_pair("rock_cliff")
		if rock_pair.size() == 2:
			ta_rock.albedo_texture = rock_pair[0]
			ta_rock.normal_texture = rock_pair[1]
			ta_rock.albedo_color = Color(0.76, 0.74, 0.70)
	ta_rock.uv_scale = 0.10
	ta_rock.normal_depth = 1.30
	ta_rock.ao_strength = 0.70
	ta_rock.detiling_rotation = 0.22
	ta_rock.detiling_shift = 0.22
	assets.set_texture_asset(1, ta_rock)

	# Slot 2: Coast Sand for Lake Shores (2K or 1K fallback)
	if has_2k_t3d and ResourceLoader.exists("res://assets/textures/terrain_2k/sand_alb_ht.png"):
		var ta_sand := Terrain3DTextureAsset.new()
		ta_sand.name = "LakeSand"
		ta_sand.id = 2
		ta_sand.albedo_texture = _ensure_t3d_image_tex(load("res://assets/textures/terrain_2k/sand_alb_ht.png") as Texture2D, "sand_alb_ht", t3d_sz)
		ta_sand.normal_texture = _ensure_t3d_image_tex(load("res://assets/textures/terrain_2k/sand_nrm_rgh.png") as Texture2D, "sand_nrm_rgh", t3d_sz)
		ta_sand.albedo_color = Color(0.90, 0.84, 0.72)
		ta_sand.uv_scale = 0.16
		ta_sand.normal_depth = 1.05
		ta_sand.ao_strength = 0.55
		assets.set_texture_asset(2, ta_sand)
		sand_pair = [ta_sand.albedo_texture, ta_sand.normal_texture]
	else:
		sand_pair = _pack_polyhaven_terrain_pair("coast_sand_01")
		if sand_pair.size() == 2:
			var ta_sand := Terrain3DTextureAsset.new()
			ta_sand.name = "LakeSand"
			ta_sand.id = 2
			ta_sand.albedo_texture = sand_pair[0]
			ta_sand.normal_texture = sand_pair[1]
			ta_sand.albedo_color = Color(0.86, 0.80, 0.68)
			ta_sand.uv_scale = 0.16
			ta_sand.normal_depth = 1.0
			ta_sand.ao_strength = 0.55
			assets.set_texture_asset(2, ta_sand)

	# Slot 3: Mossy Pine Floor Accent (2K Ground068 or 1K fallback)
	var ta_moss := Terrain3DTextureAsset.new()
	ta_moss.name = "MossyFloor"
	ta_moss.id = 3
	if has_2k_t3d and ResourceLoader.exists("res://assets/textures/terrain_2k/moss_alb_ht.png"):
		ta_moss.albedo_texture = _ensure_t3d_image_tex(load("res://assets/textures/terrain_2k/moss_alb_ht.png") as Texture2D, "moss_alb_ht", t3d_sz)
		ta_moss.normal_texture = _ensure_t3d_image_tex(load("res://assets/textures/terrain_2k/moss_nrm_rgh.png") as Texture2D, "moss_nrm_rgh", t3d_sz)
		ta_moss.albedo_color = Color(0.76, 0.88, 0.66)
	elif floor_pair.size() == 2:
		ta_moss.albedo_texture = floor_pair[0]
		ta_moss.normal_texture = floor_pair[1]
		ta_moss.albedo_color = Color(0.52, 0.68, 0.38)
	ta_moss.uv_scale = 0.14
	ta_moss.normal_depth = 1.20
	ta_moss.ao_strength = 0.65
	assets.set_texture_asset(3, ta_moss)

	terrain.assets = assets
	add_child(terrain)
	terrain.collision_layer = 4
	if terrain.collision:
		terrain.collision.set_layer(4)
		terrain.collision.build()

	var res := 512
	var h_img := Image.create(res, res, false, Image.FORMAT_RF)
	var c_img := Image.create(res, res, false, Image.FORMAT_RGBA8)
	var h_arr := PackedFloat32Array()
	h_arr.resize(res * res)

	for pz in range(res):
		var wz := -TERRAIN_HALF + float(pz)
		for px in range(res):
			var wx := -TERRAIN_HALF + float(px)
			var h := _sample_procedural_height(wx, wz)
			h_arr[pz * res + px] = h
			h_img.set_pixel(px, pz, Color(h, 0.0, 0.0, 1.0))

			var col := Color(0.95, 1.0, 0.90, 0.72)
			if maxf(absf(wx), absf(wz)) < 16.5:
				col = Color(0.75, 0.73, 0.68, 0.50)
			elif h < WATER_LEVEL + 0.85:
				col = Color(1.08, 0.98, 0.82, 0.85)
			elif h > 16.0:
				col = Color(0.82, 0.82, 0.80, 0.82)
			c_img.set_pixel(px, pz, col)

	_grade_terrain_under_track(h_arr, h_img, c_img, res)
	_baked_track_heights = h_arr

	var imgs: Array[Image] = [h_img, null, c_img]
	terrain.data.import_images(imgs, Vector3(-TERRAIN_HALF, 0.0, -TERRAIN_HALF), 0.0, 1.0)
	_apply_terrain_track_cleanup(res, sand_pair, floor_pair)


static func _desert_coast_radius(dir: Vector2) -> float:
	var ang := atan2(dir.y, dir.x)
	return 2260.0 + sin(ang * 3.0 + 0.65) * 195.0 + cos(ang * 5.0 - 1.1) * 115.0 + sin(ang * 7.0 + 2.2) * 58.0


func _build_desert_horizon() -> void:
	# Vast rolling desert dunes & mesas sloping down to sandy beaches surrounded by an endless blue ocean.
	const ANG_SEGS := 128
	const RAD_RINGS := 36
	const INNER_HALF := 250.5
	const EDGE_HALF := 255.2
	const OUTER_R := 3400.0
	var ctr := Vector2(-0.5, -0.5)

	var n_basin := FastNoiseLite.new()
	n_basin.seed = 91827
	n_basin.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_basin.frequency = 0.0032
	n_basin.fractal_octaves = 3

	var n_mesa := FastNoiseLite.new()
	n_mesa.seed = 44719
	n_mesa.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_mesa.frequency = 0.0022
	n_mesa.fractal_octaves = 2

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for ri in range(RAD_RINGS):
		var u := float(ri - 1) / float(RAD_RINGS - 2) if ri >= 2 else 0.0
		var r_frac := pow(u, 1.65)
		for ai in range(ANG_SEGS):
			var ang := float(ai) / float(ANG_SEGS) * TAU
			var dir := Vector2(cos(ang), sin(ang))
			var sq_inv := 1.0 / maxf(absf(dir.x), absf(dir.y))
			var r0 := INNER_HALF * sq_inv
			var r1 := EDGE_HALF * sq_inv
			var r := r0 if ri == 0 else (r1 if ri == 1 else lerpf(r1, OUTER_R, r_frac))
			var wp := ctr + dir * r
			var h := 0.0
			var col := Color(0.55, 0.52, 0.45)

			if ri == 0:
				h = sample_height(wp.x, wp.y) - 0.65
				col = Color(0.50, 0.48, 0.43)
			elif ri == 1:
				h = sample_height(wp.x, wp.y) - 0.16
			else:
				var edge_p := ctr + dir * r1
				var edge_h := sample_height(edge_p.x, edge_p.y) - 0.16
				var d_past := maxf(r - r1, 0.0)
				var foot_w := exp(-d_past / 54.0)
				var dune_mask := smoothstep(8.0, 95.0, d_past)
				var warp := n_basin.get_noise_2d(wp.x, wp.y)
				var ph1 := wp.x * 0.011 + wp.y * 0.0068 + warp * 1.65
				var ridge1 := pow(maxf(0.0, 1.0 - absf(sin(ph1))), 1.55) * 21.0 + cos(ph1) * 2.2
				var ph2 := wp.x * -0.0055 + wp.y * 0.0135 - warp * 1.25
				var ridge2 := pow(maxf(0.0, 1.0 - absf(sin(ph2))), 1.75) * 10.5
				var erg := n_basin.get_noise_2d(wp.x * 0.42 + 120.0, wp.y * 0.42 - 80.0) * 14.0
				var coast_r := _desert_coast_radius(dir)
				var mesa_band := smoothstep(460.0, 760.0, r) * (1.0 - smoothstep(coast_r - 780.0, coast_r - 400.0, r))
				var mesa_t := smoothstep(0.16, 0.33, n_mesa.get_noise_2d(wp.x, wp.y)) * mesa_band
				var dune_fade := 1.0 - smoothstep(coast_r - 480.0, coast_r - 60.0, r)
				var h_inland := maxf(5.5, 13.0 + (erg * 0.65 + (ridge1 + ridge2) * dune_mask) * dune_fade + mesa_t * 46.0)
				var shore_t := smoothstep(coast_r - 220.0, coast_r + 160.0, r)
				var h_desert := lerpf(h_inland, -5.5, shore_t)
				h = lerpf(h_desert, edge_h, foot_w)

				var crest_t := clampf((ridge1 + ridge2) / 28.0, 0.0, 1.0)
				var col_sand := Color(0.84, 0.67, 0.46).lerp(Color(1.00, 0.87, 0.62), crest_t * dune_fade)
				col = Color(0.55, 0.52, 0.44).lerp(col_sand, dune_mask)
				col = col.lerp(Color(0.77, 0.53, 0.38), mesa_t * 0.85)
				var beach_t := smoothstep(coast_r - 260.0, coast_r - 20.0, r)
				col = col.lerp(Color(0.95, 0.87, 0.68), beach_t * 0.80)
				var wet_t := smoothstep(coast_r - 20.0, coast_r + 110.0, r)
				col = col.lerp(Color(0.64, 0.56, 0.42), wet_t)

			st.set_uv(Vector2(wp.x * 0.035, wp.y * 0.035))
			st.set_color(col)
			st.add_vertex(Vector3(wp.x, h, wp.y))

	for ri in range(RAD_RINGS - 1):
		var row0 := ri * ANG_SEGS
		var row1 := (ri + 1) * ANG_SEGS
		for ai in range(ANG_SEGS):
			var ai_next := (ai + 1) % ANG_SEGS
			var i00 := row0 + ai
			var i01 := row1 + ai
			var i10 := row0 + ai_next
			var i11 := row1 + ai_next
			st.add_index(i00)
			st.add_index(i01)
			st.add_index(i10)
			st.add_index(i01)
			st.add_index(i11)
			st.add_index(i10)

	st.generate_normals()
	st.generate_tangents()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.89, 0.78)
	mat.albedo_texture = load("res://assets/textures/pbr/coast_sand_01/diff.jpg") as Texture2D
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/textures/pbr/coast_sand_01/nor.jpg") as Texture2D
	mat.normal_scale = 1.15
	mat.roughness_texture = load("res://assets/textures/pbr/coast_sand_01/rough.jpg") as Texture2D
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.roughness = 0.96
	mat.metallic = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.vertex_color_use_as_albedo = true
	var mesh := st.commit()
	if mesh and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, mat)

	_desert_horizon = MeshInstance3D.new()
	_desert_horizon.name = "DesertHorizon"
	_desert_horizon.mesh = mesh
	_desert_horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_desert_horizon)

	_build_ocean_horizon(ctr)


func _build_ocean_horizon(ctr: Vector2) -> void:
	const ANG_SEGS := 128
	const RAD_RINGS := 32
	const OCEAN_INNER_R := 1720.0
	const OCEAN_OUTER_R := 48000.0
	const OCEAN_Y := 0.25

	var st_op := SurfaceTool.new()
	st_op.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_sh := SurfaceTool.new()
	st_sh.begin(Mesh.PRIMITIVE_TRIANGLES)

	var verts: Array[Vector2] = []
	var offs: PackedFloat32Array = PackedFloat32Array()
	var foams: PackedFloat32Array = PackedFloat32Array()
	for ri in range(RAD_RINGS):
		var u := float(ri) / float(RAD_RINGS - 1)
		var r := lerpf(OCEAN_INNER_R, OCEAN_OUTER_R, pow(u, 2.55))
		for ai in range(ANG_SEGS):
			var ang := float(ai) / float(ANG_SEGS) * TAU
			var dir := Vector2(cos(ang), sin(ang))
			var wp := ctr + dir * r
			verts.append(wp)
			var coast_r := _desert_coast_radius(dir)
			offs.append(clampf((r - coast_r) / 480.0, 0.0, 1.0))
			foams.append(clampf(1.0 - absf(r - coast_r) / 55.0, 0.0, 1.0))

	var emit_ocean_tri := func(target_st: SurfaceTool, idx: int) -> void:
		var wp := verts[idx]
		target_st.set_uv(Vector2(wp.x * 0.01, wp.y * 0.01))
		target_st.set_normal(Vector3.UP)
		target_st.set_color(Color(offs[idx], foams[idx], 0.0, 1.0))
		target_st.add_vertex(Vector3(wp.x, OCEAN_Y, wp.y))

	var oasis_cut_r := DesertMath.OASIS_LAG_R + 58.0
	for ri in range(RAD_RINGS - 1):
		var row0 := ri * ANG_SEGS
		var row1 := (ri + 1) * ANG_SEGS
		for ai in range(ANG_SEGS):
			var ai_next := (ai + 1) % ANG_SEGS
			var i00 := row0 + ai
			var i01 := row1 + ai
			var i10 := row0 + ai_next
			var i11 := row1 + ai_next
			var mid := (verts[i00] + verts[i01] + verts[i10] + verts[i11]) * 0.25
			if mid.distance_to(DesertMath.OASIS_CENTER) < oasis_cut_r:
				continue
			var min_off := minf(minf(offs[i00], offs[i01]), minf(offs[i10], offs[i11]))
			var dst_st := st_op if min_off >= 0.21 else st_sh
			emit_ocean_tri.call(dst_st, i00)
			emit_ocean_tri.call(dst_st, i01)
			emit_ocean_tri.call(dst_st, i10)
			emit_ocean_tri.call(dst_st, i01)
			emit_ocean_tri.call(dst_st, i11)
			emit_ocean_tri.call(dst_st, i10)

	var w_rip := load("res://assets/textures/pbr_custom/water_ripples/nor.png") as Texture2D
	_ocean_mat = ShaderMaterial.new()
	_ocean_mat.shader = load("res://shaders/desert_water_shore.gdshader") as Shader
	_ocean_opaque_mat = ShaderMaterial.new()
	_ocean_opaque_mat.shader = load("res://shaders/desert_water_opaque.gdshader") as Shader
	if w_rip != null:
		_ocean_mat.set_shader_parameter("normal_tex", w_rip)
		_ocean_mat.set_shader_parameter("use_normal_tex", true)
		_ocean_opaque_mat.set_shader_parameter("normal_tex", w_rip)
		_ocean_opaque_mat.set_shader_parameter("use_normal_tex", true)

	_ocean_horizon = MeshInstance3D.new()
	_ocean_horizon.name = "OceanHorizon"
	var op_mesh := st_op.commit()
	if op_mesh and op_mesh.get_surface_count() > 0:
		op_mesh.surface_set_material(0, _ocean_opaque_mat)
		_ocean_horizon.mesh = op_mesh
	_ocean_horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ocean_horizon)

	var sh_mesh := st_sh.commit()
	if sh_mesh and sh_mesh.get_surface_count() > 0:
		sh_mesh.surface_set_material(0, _ocean_mat)
		var sh_mi := MeshInstance3D.new()
		sh_mi.name = "OceanHorizonShore"
		sh_mi.mesh = sh_mesh
		sh_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ocean_horizon.add_child(sh_mi)


func _grade_terrain_under_track(h_arr: PackedFloat32Array, h_img: Image, c_img: Image, res: int) -> void:
	if race_track == null or race_track.frames.is_empty():
		return
	var n: int = race_track.frames.size()
	for idx: int in range(n):
		var f: Dictionary = race_track.frames[idx]
		if bool(f.get("is_loop", false)):
			var lu := float(f.get("loop_u", 0.0))
			if lu > 0.18 and lu < 0.82:
				continue
		var fp: Vector3 = f["pos"]
		var r_vec: Vector3 = f["right"]
		var w_half := float(f.get("width", 10.6)) * 0.5
		var edge_drop := absf(r_vec.y) * w_half
		var clear_y := fp.y - edge_drop - 1.15
		var min_px := clampi(int(floor(fp.x + TERRAIN_HALF - 14.0)), 1, res - 2)
		var max_px := clampi(int(ceil(fp.x + TERRAIN_HALF + 14.0)), 1, res - 2)
		var min_pz := clampi(int(floor(fp.z + TERRAIN_HALF - 14.0)), 1, res - 2)
		var max_pz := clampi(int(ceil(fp.z + TERRAIN_HALF + 14.0)), 1, res - 2)
		for pz: int in range(min_pz, max_pz + 1):
			var wz := -TERRAIN_HALF + float(pz)
			var dz := wz - fp.z
			for px: int in range(min_px, max_px + 1):
				var wx := -TERRAIN_HALF + float(px)
				var dx := wx - fp.x
				var d := sqrt(dx * dx + dz * dz)
				if d > 14.0:
					continue
				var cell_i := pz * res + px
				var cur_h := h_arr[cell_i]
				if cur_h <= clear_y:
					continue
				var blend := clampf((d - 6.6) / 7.4, 0.0, 1.0)
				var sb := blend * blend * (3.0 - 2.0 * blend)
				var cap_h := lerpf(clear_y, cur_h, sb)
				if cap_h < cur_h:
					var safe_h := maxf(cap_h, WATER_LEVEL + 0.15) if cur_h > WATER_LEVEL + 0.15 else cap_h
					h_arr[cell_i] = safe_h
					h_img.set_pixel(px, pz, Color(safe_h, 0.0, 0.0, 1.0))
					if d < 9.5:
						c_img.set_pixel(px, pz, Color(0.68, 0.66, 0.62, 0.85))


func _apply_terrain_track_cleanup(res: int, sand_pair: Array[Texture2D], floor_pair: Array[Texture2D]) -> void:
	# Paint EVERY control texel continuously (step = 1) so no grid-aligned circles form from skipped odd texels!
	if sand_pair.size() == 2 or floor_pair.size() == 2:
		for pz in range(4, res - 4):
			var wz := -TERRAIN_HALF + float(pz)
			var near_cobble := (wz >= 12.0 and wz <= 66.0)
			var near_trails_box := absf(wz) < 120.0
			for px in range(4, res - 4):
				var wx := -TERRAIN_HALF + float(px)
				if absf(wx) < 23.0 and absf(wz) < 13.0:
					continue
				var h := sample_height(wx, wz)
				var pos := Vector3(wx, 0.0, wz)
				if h < WATER_LEVEL + 0.75 and sand_pair.size() == 2:
					terrain.data.set_control_auto(pos, false)
					terrain.data.set_control_base_id(pos, 2)
					terrain.data.set_control_overlay_id(pos, 0)
					var blend := clampf((h - (WATER_LEVEL - 0.3)) / 1.05, 0.0, 1.0)
					terrain.data.set_control_blend(pos, blend * 0.85)
					continue

				var on_trail := near_cobble and absf(wx - cobble_road_x(wz)) < 3.0
				if (not on_trail) and near_trails_box and absf(wx) < 120.0:
					for t_i: int in range(28):
						var u := float(t_i) / 27.0
						if Vector2(wx, wz).distance_to(mirror_trail_pos(u)) < 2.2 or Vector2(wx, wz).distance_to(east_trail_pos(u)) < 2.2:
							on_trail = true; break
				if on_trail and sand_pair.size() == 2:
					terrain.data.set_control_auto(pos, false)
					terrain.data.set_control_base_id(pos, 2)
					terrain.data.set_control_overlay_id(pos, 0)
					terrain.data.set_control_blend(pos, 0.25)
				elif floor_pair.size() == 2 and h > WATER_LEVEL + 0.75:
					var sx := absf(sample_height(wx + 1.0, wz) - sample_height(wx - 1.0, wz)) * 0.5
					var sz := absf(sample_height(wx, wz + 1.0) - sample_height(wx, wz - 1.0)) * 0.5
					var slope := maxf(sx, sz)
					if slope < 0.72:
						var warp_x := wx + sin(wz * 0.085) * 4.5
						var warp_z := wz + cos(wx * 0.085) * 4.5
						var n_val := _noise_detail.get_noise_2d(warp_x * 0.24, warp_z * 0.24) + _noise_hills.get_noise_2d(wx * 0.55, wz * 0.55) * 0.45
						terrain.data.set_control_auto(pos, false)
						terrain.data.set_control_base_id(pos, 0)
						terrain.data.set_control_overlay_id(pos, 3)
						terrain.data.set_control_blend(pos, clampf(0.42 + n_val * 0.85, 0.0, 0.92))
					elif slope < 1.15:
						terrain.data.set_control_auto(pos, false)
						terrain.data.set_control_base_id(pos, 0)
						terrain.data.set_control_overlay_id(pos, 1)
						terrain.data.set_control_blend(pos, clampf((slope - 0.72) / 0.43, 0.0, 1.0))
					else:
						terrain.data.set_control_auto(pos, true)
	# Cut Terrain3D stairwell hole cleanly underneath East Casino basement & tunnel mouth (hidden under building/North terrace)
	for hx: int in range(13, 17):
		for hz: int in range(-9, -2):
			terrain.data.set_control_hole(Vector3(float(hx), 0.0, float(hz)), true)
	terrain.data.update_maps(Terrain3DRegion.TYPE_MAX, true, false)


func _extract_merged_mesh(scene_path: String) -> ArrayMesh:
	var ps := load(scene_path) as PackedScene
	if ps == null:
		return null
	var root := ps.instantiate()
	var mat_groups: Dictionary = {}
	_collect_mesh_surfaces(root, Transform3D.IDENTITY, mat_groups)
	root.free()

	if mat_groups.is_empty():
		return null
	var out_mesh := ArrayMesh.new()
	for mat_key in mat_groups.keys():
		var group: Dictionary = mat_groups[mat_key]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var chunks: Array = group["chunks"]
		for ch in chunks:
			var src_mesh: Mesh = ch["mesh"]
			var surf_idx: int = int(ch["surf"])
			var tf: Transform3D = ch["tf"]
			if src_mesh and surf_idx >= 0 and surf_idx < src_mesh.get_surface_count():
				var arr := src_mesh.surface_get_arrays(surf_idx)
				if arr.size() <= Mesh.ARRAY_VERTEX or arr[Mesh.ARRAY_VERTEX] == null:
					continue
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr.size() > Mesh.ARRAY_NORMAL and arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
				var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr.size() > Mesh.ARRAY_TEX_UV and arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
				var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				var nrm_basis := tf.basis.inverse().transposed()
				if indices.size() > 0:
					for idx in indices:
						if uvs.size() > idx: st.set_uv(uvs[idx])
						if norms.size() > idx: st.set_normal((nrm_basis * norms[idx]).normalized())
						st.add_vertex(tf * verts[idx])
				else:
					for idx in range(verts.size()):
						if uvs.size() > idx: st.set_uv(uvs[idx])
						if norms.size() > idx: st.set_normal((nrm_basis * norms[idx]).normalized())
						st.add_vertex(tf * verts[idx])
		var built := st.commit()
		if built and built.get_surface_count() > 0:
			out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, built.surface_get_arrays(0))
			if group["mat"] != null:
				out_mesh.surface_set_material(out_mesh.get_surface_count() - 1, group["mat"])
	return out_mesh


func _collect_mesh_surfaces(node: Node, parent_tf: Transform3D, groups: Dictionary) -> void:
	var tf := parent_tf
	if node is Node3D:
		tf = parent_tf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(s)
				var key := mat.get_instance_id() if mat != null else 0
				if not groups.has(key):
					groups[key] = {"mat": mat, "chunks": []}
				(groups[key]["chunks"] as Array).append({"mesh": mi.mesh, "surf": s, "tf": tf})
	for c in node.get_children():
		_collect_mesh_surfaces(c, tf, groups)


func _extract_named_mesh(scene_path: String, mesh_name: String) -> ArrayMesh:
	var ps := load(scene_path) as PackedScene
	if ps == null:
		return null
	var root := ps.instantiate()
	var found: MeshInstance3D = null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and n.name == mesh_name:
			found = n as MeshInstance3D
			break
		for c in n.get_children():
			stack.append(c)

	var out_mesh: ArrayMesh = null
	if found and found.mesh:
		out_mesh = ArrayMesh.new()
		var aabb: AABB = found.mesh.get_aabb()
		var center_xz := Vector3(aabb.position.x + aabb.size.x * 0.5, aabb.position.y, aabb.position.z + aabb.size.z * 0.5)
		for s in range(found.mesh.get_surface_count()):
			var arr := found.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for vi in range(verts.size()):
				verts[vi] = verts[vi] - center_xz
			arr[Mesh.ARRAY_VERTEX] = verts
			out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var mat := found.get_active_material(s)
			if mat:
				out_mesh.surface_set_material(out_mesh.get_surface_count() - 1, mat)
	root.free()
	return out_mesh


func _decimate_mesh_grid(src: ArrayMesh, cell_size: float) -> ArrayMesh:
	if src == null:
		return null
	var out_mesh := ArrayMesh.new()
	var inv_cell := 1.0 / maxf(cell_size, 0.02)
	for s in range(src.get_surface_count()):
		var st_src := SurfaceTool.new()
		st_src.create_from(src, s)
		var arr := st_src.commit_to_arrays()
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()

		var cell_map: Dictionary = {}
		var new_verts := PackedVector3Array()
		var new_uvs := PackedVector2Array()
		var old_to_new := PackedInt32Array()
		old_to_new.resize(verts.size())

		for i in range(verts.size()):
			var v: Vector3 = verts[i]
			var key := Vector3i(floori(v.x * inv_cell), floori(v.y * inv_cell), floori(v.z * inv_cell))
			if cell_map.has(key):
				old_to_new[i] = int(cell_map[key])
			else:
				var idx_new := new_verts.size()
				cell_map[key] = idx_new
				new_verts.append(v)
				if uvs.size() > i:
					new_uvs.append(uvs[i])
				else:
					new_uvs.append(Vector2.ZERO)
				old_to_new[i] = idx_new

		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tri_count := (indices.size() / 3) if indices.size() > 0 else (verts.size() / 3)
		for t in range(tri_count):
			var i0 := indices[t * 3] if indices.size() > 0 else t * 3
			var i1 := indices[t * 3 + 1] if indices.size() > 0 else t * 3 + 1
			var i2 := indices[t * 3 + 2] if indices.size() > 0 else t * 3 + 2
			var n0 := old_to_new[i0]
			var n1 := old_to_new[i1]
			var n2 := old_to_new[i2]
			if n0 == n1 or n1 == n2 or n0 == n2:
				continue
			st.set_uv(new_uvs[n0]); st.add_vertex(new_verts[n0])
			st.set_uv(new_uvs[n1]); st.add_vertex(new_verts[n1])
			st.set_uv(new_uvs[n2]); st.add_vertex(new_verts[n2])
		st.generate_normals()
		st.index()
		var built := st.commit()
		if built and built.get_surface_count() > 0:
			out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, built.surface_get_arrays(0))
			var mat := src.surface_get_material(s)
			if mat:
				out_mesh.surface_set_material(out_mesh.get_surface_count() - 1, mat)
	return out_mesh


func _enforce_solid_cull_back(mesh: Mesh) -> void:
	if mesh == null:
		return
	for s: int in range(mesh.get_surface_count()):
		var mat := mesh.surface_get_material(s)
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			if sm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and sm.cull_mode != BaseMaterial3D.CULL_BACK:
				sm.cull_mode = BaseMaterial3D.CULL_BACK


func _load_generated_flora(gen_path: String, node_name: String, fallback_path: String, max_tris: int, cell_sz: float) -> ArrayMesh:
	if ResourceLoader.exists(gen_path):
		var m := _extract_named_mesh(gen_path, node_name) if node_name != "" else _extract_merged_mesh(gen_path)
		if m and m.get_surface_count() > 0:
			return m
	return _extract_decimated_flora_mesh(fallback_path, node_name, max_tris, cell_sz) if node_name != "" else _extract_merged_mesh(fallback_path)


func _extract_decimated_flora_mesh(scene_path: String, node_name: String, max_face_verts: int, cell_size: float) -> ArrayMesh:
	var m := _extract_named_mesh(scene_path, node_name)
	if m and m.get_faces().size() > max_face_verts:
		var dm := _decimate_mesh_grid(m, cell_size)
		if dm and dm.get_surface_count() > 0:
			m = dm
	return m


func _build_lakes_and_rocks() -> void:
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://shaders/water_lake.gdshader")
	_water_mat.set_shader_parameter("sky_tint", Color(0.45, 0.72, 0.96, 1.0))
	var w_nor := load("res://assets/textures/pbr_custom/water_ripples/nor.png") as Texture2D
	var w_foam := load("res://assets/textures/pbr_custom/water_ripples/diff.png") as Texture2D
	if w_nor and w_foam:
		_water_mat.set_shader_parameter("normal_tex", w_nor)
		_water_mat.set_shader_parameter("foam_tex", w_foam)
		_water_mat.set_shader_parameter("use_tex_maps", true)

	var water_root := Node3D.new()
	water_root.name = "LakesWater"
	water_root.position = Vector3(0.0, WATER_LEVEL, 0.0)
	add_child(water_root)

	# Build tight chunked water surface meshes strictly over actual lake basins (zero geometry under hills/casino!)
	const W_HALF := 144.0
	const W_STEP := 2.4
	const W_CHUNK := 44.0
	var cols := int(round((W_HALF * 2.0) / W_STEP))
	var hs := PackedFloat32Array()
	hs.resize((cols + 1) * (cols + 1))
	for gz in range(cols + 1):
		var wz := -W_HALF + float(gz) * W_STEP
		for gx in range(cols + 1):
			var wx := -W_HALF + float(gx) * W_STEP
			hs[gz * (cols + 1) + gx] = sample_height(wx, wz)

	var chunk_quads: Dictionary = {}
	for gz in range(cols):
		var z0 := -W_HALF + float(gz) * W_STEP
		var cz := z0 + W_STEP * 0.5
		for gx in range(cols):
			var x0 := -W_HALF + float(gx) * W_STEP
			var cx := x0 + W_STEP * 0.5
			if absf(cx) < 24.5 and absf(cz) < 13.5:
				continue
			var i00 := gz * (cols + 1) + gx
			var min_h := minf(minf(hs[i00], hs[i00 + 1]), minf(hs[i00 + cols + 1], hs[i00 + cols + 2]))
			if min_h > WATER_LEVEL + 0.35:
				continue
			var ck := Vector2i(int(floor((cx + W_HALF) / W_CHUNK)), int(floor((cz + W_HALF) / W_CHUNK)))
			if not chunk_quads.has(ck):
				chunk_quads[ck] = []
			(chunk_quads[ck] as Array).append(Vector2(x0, z0))

	for ck in chunk_quads.keys():
		var st_w := SurfaceTool.new()
		st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
		for qp: Vector2 in (chunk_quads[ck] as Array):
			var x0 := qp.x; var x1 := qp.x + W_STEP
			var z0 := qp.y; var z1 := qp.y + W_STEP
			var p00 := Vector3(x0, 0.0, z0)
			var p10 := Vector3(x1, 0.0, z0)
			var p11 := Vector3(x1, 0.0, z1)
			var p01 := Vector3(x0, 0.0, z1)
			st_w.set_normal(Vector3.UP)
			st_w.set_uv(Vector2((x0 + W_HALF) / (W_HALF * 2.0), (z0 + W_HALF) / (W_HALF * 2.0))); st_w.add_vertex(p00)
			st_w.set_uv(Vector2((x1 + W_HALF) / (W_HALF * 2.0), (z0 + W_HALF) / (W_HALF * 2.0))); st_w.add_vertex(p10)
			st_w.set_uv(Vector2((x1 + W_HALF) / (W_HALF * 2.0), (z1 + W_HALF) / (W_HALF * 2.0))); st_w.add_vertex(p11)
			st_w.set_uv(Vector2((x0 + W_HALF) / (W_HALF * 2.0), (z0 + W_HALF) / (W_HALF * 2.0))); st_w.add_vertex(p00)
			st_w.set_uv(Vector2((x1 + W_HALF) / (W_HALF * 2.0), (z1 + W_HALF) / (W_HALF * 2.0))); st_w.add_vertex(p11)
			st_w.set_uv(Vector2((x0 + W_HALF) / (W_HALF * 2.0), (z1 + W_HALF) / (W_HALF * 2.0))); st_w.add_vertex(p01)
		var w_mi := MeshInstance3D.new()
		w_mi.name = "WaterPatch_%d_%d" % [ck.x, ck.y]
		w_mi.mesh = st_w.commit()
		w_mi.material_override = _water_mat
		w_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		w_mi.visibility_range_end = 250.0
		water_root.add_child(w_mi)

	# Pre-decimated Blender Photogrammetry Boulders & Textured PBR Rocks along lakes & hillsides
	var rng := RandomNumberGenerator.new()
	rng.seed = 8801
	var boulder_mesh := _extract_merged_mesh("res://assets/models/generated/boulder_01.glb")
	if boulder_mesh == null:
		var boulder_raw := _extract_merged_mesh("res://assets/models/boulder_01/boulder_01.gltf")
		boulder_mesh = _decimate_mesh_grid(boulder_raw, 0.14) if boulder_raw else null
	var rock_a_mesh := _extract_merged_mesh("res://assets/models/generated/RockA.glb")
	if rock_a_mesh == null: rock_a_mesh = _extract_merged_mesh("res://assets/models/RockA.glb")
	var rock_b_mesh := _extract_merged_mesh("res://assets/models/generated/RockB.glb")
	if rock_b_mesh == null: rock_b_mesh = _extract_merged_mesh("res://assets/models/RockB.glb")
	var rock_c_mesh := _extract_merged_mesh("res://assets/models/generated/RockC.glb")
	if rock_c_mesh == null: rock_c_mesh = _extract_merged_mesh("res://assets/models/RockC.glb")
	_enforce_solid_cull_back(boulder_mesh)
	_enforce_solid_cull_back(rock_a_mesh)
	_enforce_solid_cull_back(rock_b_mesh)
	_enforce_solid_cull_back(rock_c_mesh)

	var b_tfs: Array[Transform3D] = []
	var ra_tfs: Array[Transform3D] = []
	var rb_tfs: Array[Transform3D] = []
	var rc_tfs: Array[Transform3D] = []

	for i in range(340):
		var wx := rng.randf_range(-145.0, 145.0)
		var wz := rng.randf_range(-145.0, 145.0)
		if (absf(wx) < 25.0 and absf(wz) < 15.0) or _is_near_road_or_track(wx, wz, 5.0):
			continue
		var h := sample_height(wx, wz)
		if h > WATER_LEVEL - 2.6 and h < WATER_LEVEL + 1.4:
			var r_pick := i % 4
			if r_pick == 0 and rock_a_mesh:
				var sc := rng.randf_range(0.18, 0.44)
				ra_tfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.25, wz)))
			elif r_pick == 1 and rock_b_mesh:
				var sc := rng.randf_range(0.20, 0.46)
				rb_tfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.25, wz)))
			elif r_pick == 2 and rock_c_mesh:
				var sc := rng.randf_range(0.22, 0.50)
				rc_tfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.4, rng.randf() * TAU, rng.randf() * 0.4)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.22, wz)))
			elif boulder_mesh:
				var sc := rng.randf_range(0.85, 2.2)
				b_tfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.2, rng.randf() * TAU, rng.randf() * 0.2)).scaled(Vector3(sc, sc * 0.85, sc)), Vector3(wx, h - 0.12, wz)))

	if boulder_mesh and b_tfs.size() > 0:
		_rock_mms.append_array(_populate_chunked_mm("Boulder", boulder_mesh, null, b_tfs, true, 100.0, 135.0, 6, true))
	if rock_a_mesh and ra_tfs.size() > 0:
		_rock_mms.append_array(_populate_chunked_mm("RockA", rock_a_mesh, null, ra_tfs, true, 100.0, 135.0, 6, true))
	if rock_b_mesh and rb_tfs.size() > 0:
		_rock_mms.append_array(_populate_chunked_mm("RockB", rock_b_mesh, null, rb_tfs, true, 100.0, 135.0, 6, true))
	if rock_c_mesh and rc_tfs.size() > 0:
		_rock_mms.append_array(_populate_chunked_mm("RockC", rock_c_mesh, null, rc_tfs, true, 100.0, 135.0, 6, true))

	# Fallen mossy dead tree trunks (weld dense vertices safely while preserving bark UVs & normals)
	var trunk_mesh := _extract_merged_mesh("res://assets/models/generated/dead_tree_trunk.glb")
	if trunk_mesh:
		trunk_mesh = _decimate_mesh_grid(trunk_mesh, 0.08)
	else:
		var trunk_raw := _extract_merged_mesh("res://assets/models/dead_tree_trunk/dead_tree_trunk.gltf")
		trunk_mesh = _decimate_mesh_grid(trunk_raw, 0.16) if trunk_raw else null
	_enforce_solid_cull_back(trunk_mesh)
	var log_tfs: Array[Transform3D] = []
	if trunk_mesh:
		for _i in range(36):
			var wx := rng.randf_range(-125.0, 125.0)
			var wz := rng.randf_range(-125.0, 125.0)
			if maxf(absf(wx), absf(wz)) < 22.0 or _is_near_road_or_track(wx, wz, 4.5): continue
			var h := sample_height(wx, wz)
			if h < WATER_LEVEL + 0.8: continue
			var sc := rng.randf_range(0.95, 1.45)
			log_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, rng.randf_range(-0.08, 0.08))).scaled(Vector3(sc, sc, sc)), Vector3(wx, h + 0.05, wz)))
		_rock_mms.append_array(_populate_chunked_mm("DeadLog", trunk_mesh, null, log_tfs, true, 95.0, 125.0, 3, true))


func _build_spruce_preset(seed_offset: int, height_val: float) -> CosmoTreePreset:
	var preset := CosmoTreePreset.new()
	var tp := CosmoTrunkParams.new()
	tp.height = height_val
	tp.radius_bottom = 0.28 + float(seed_offset) * 0.04
	tp.radius_top = 0.03
	tp.lean = 0.08
	tp.flare = 0.65
	tp.flare_height = 0.28
	tp.sink_depth = 0.20
	preset.trunk_params = tp

	var lvl := CosmoBranchLevel.new()
	lvl.count = 40
	lvl.terminal = true
	lvl.start = 0.12
	lvl.end = 0.97
	lvl.angle = 68.0
	lvl.length = 0.44
	lvl.radius = 0.48
	lvl.gnarl = 0.16
	lvl.up_force = -0.32
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(0.55, 0.64))
	curve.add_point(Vector2(1.0, 0.16))
	lvl.length_curve = curve
	preset.branch_levels = [lvl]

	var fp := CosmoFoliageParams.new()
	fp.type = 2 # Card leaves
	fp.leaf_count = 13
	fp.leaf_tip = true
	fp.leaf_size = 1.92
	fp.leaf_size_variance = 0.28
	fp.leaf_start = 0.06
	fp.leaf_angle = 52.0
	preset.foliage_params = fp

	preset.trunk_material = load("res://addons/cosmo_tree_gen/materials/bark.tres") as Material
	var lmat := (load("res://addons/cosmo_tree_gen/materials/leaves_03.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	var pine_col := Color(0.56, 0.86, 0.50) if seed_offset % 2 == 0 else Color(0.64, 0.92, 0.56)
	lmat.set_shader_parameter("albedo", pine_col)
	preset.foliage_material = lmat
	return preset


func _make_cosmo_tree_mesh(preset: CosmoTreePreset, seed_val: int) -> ArrayMesh:
	var tg := CosmoTreeGen.new()
	tg.auto_generate = false
	tg.noise_seed = seed_val
	tg.apply_preset(preset)
	tg.generate()
	var mesh_out: ArrayMesh = null
	var child := tg.get_node_or_null("CosmoTree") as MeshInstance3D
	if child and child.mesh:
		mesh_out = child.mesh.duplicate() as ArrayMesh
	tg.free()
	return mesh_out


func _make_cosmo_tree_bundle(preset: CosmoTreePreset, seed_val: int, leaf_col: Color, bark_col: Color, shape_style: int = 0) -> Dictionary:
	var tg := CosmoTreeGen.new()
	tg.auto_generate = false
	tg.noise_seed = seed_val
	tg.generate_lod = true
	tg.apply_preset(preset)
	tg.generate()
	var mesh_lod0: ArrayMesh = null
	var mesh_lod1: ArrayMesh = null
	var c0 := tg.get_node_or_null("CosmoTree_LOD0") as MeshInstance3D
	var c1 := tg.get_node_or_null("CosmoTree_LOD1") as MeshInstance3D
	var c_base := tg.get_node_or_null("CosmoTree") as MeshInstance3D
	if c0 and c0.mesh:
		mesh_lod0 = c0.mesh.duplicate() as ArrayMesh
	elif c_base and c_base.mesh:
		mesh_lod0 = c_base.mesh.duplicate() as ArrayMesh
	if c1 and c1.mesh:
		mesh_lod1 = c1.mesh.duplicate() as ArrayMesh
	elif mesh_lod0:
		mesh_lod1 = mesh_lod0
	tg.free()
	var sprite_mesh := _make_tree_sprite_mesh(mesh_lod0, leaf_col, bark_col, shape_style, seed_val)
	return {"lod0": mesh_lod0, "lod1": mesh_lod1, "sprite": sprite_mesh}


func _make_tree_sprite_mesh(src_mesh: ArrayMesh, leaf_col: Color, bark_col: Color, shape_style: int, seed_val: int) -> ArrayMesh:
	var aabb := src_mesh.get_aabb() if src_mesh else AABB(Vector3(-3, 0, -3), Vector3(6, 10, 6))
	var half_w := clampf(maxf(aabb.size.x, aabb.size.z) * 0.56, 2.2, 6.2)
	var top_y := maxf(aabb.position.y + aabb.size.y, 4.0)
	var bot_y := minf(aabb.position.y, -0.1)

	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 9000 + seed_val
	var trunk_x0 := sz / 2 - 3
	var trunk_x1 := sz / 2 + 3
	var trunk_top := int(float(sz) * (0.28 if shape_style == 1 else 0.42))
	for y in range(trunk_top, sz):
		for x in range(trunk_x0, trunk_x1):
			img.set_pixel(x, y, bark_col)
	# Organic crown clusters in silhouette
	var crown_cy := float(sz) * (0.34 if shape_style != 1 else 0.25)
	var crown_rx := float(sz) * (0.38 if shape_style == 2 else 0.34)
	var crown_ry := float(sz) * (0.28 if shape_style == 2 else 0.34)
	var base_leaf := leaf_col * 0.86
	for _c in range(96):
		var u := rng.randf_range(-1.0, 1.0)
		var v := rng.randf_range(-1.0, 1.0)
		if shape_style == 1: # Pine cone/triangle
			u *= clampf((v + 1.0) * 0.62, 0.12, 1.0)
		elif u * u + v * v > 1.02:
			continue
		var px := int(clampf(float(sz) * 0.5 + u * crown_rx, 6.0, float(sz - 7)))
		var py := int(clampf(crown_cy + v * crown_ry, 6.0, float(sz - 22)))
		var cr := rng.randi_range(4, 9)
		var shade := clampf(0.62 + (1.0 - (v * 0.5 + 0.5)) * 0.42 + rng.randf_range(-0.14, 0.10), 0.38, 1.02)
		var col := Color(clampf(base_leaf.r * shade, 0.0, 1.0), clampf(base_leaf.g * shade, 0.0, 1.0), clampf(base_leaf.b * shade, 0.0, 1.0), 1.0)
		for dy in range(-cr, cr + 1):
			for dx in range(-cr, cr + 1):
				var r2 := dx * dx + dy * dy
				if r2 <= cr * cr and (r2 <= int(float(cr * cr) * 0.65) or rng.randf() < 0.72):
					var ix := clampi(px + dx, 0, sz - 1)
					var iy := clampi(py + dy, 0, sz - 1)
					img.set_pixel(ix, iy, col)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.45
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.90
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ang_i in range(3):
		var ang := float(ang_i) * PI / 3.0
		var dx := cos(ang) * half_w
		var dz := sin(ang) * half_w
		var n_left := Vector3(-cos(ang) * 0.25, 0.94, -sin(ang) * 0.25).normalized()
		var n_right := Vector3(cos(ang) * 0.25, 0.94, sin(ang) * 0.25).normalized()
		st.set_normal(n_left); st.set_uv(Vector2(0, 1)); st.add_vertex(Vector3(-dx, bot_y, -dz))
		st.set_normal(n_right); st.set_uv(Vector2(1, 1)); st.add_vertex(Vector3(dx, bot_y, dz))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1, 0)); st.add_vertex(Vector3(dx, top_y, dz))
		st.set_normal(n_left); st.set_uv(Vector2(0, 1)); st.add_vertex(Vector3(-dx, bot_y, -dz))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(1, 0)); st.add_vertex(Vector3(dx, top_y, dz))
		st.set_normal(Vector3.UP); st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(-dx, top_y, -dz))
	var sp_mesh := st.commit()
	if sp_mesh and sp_mesh.get_surface_count() > 0:
		sp_mesh.surface_set_material(0, mat)
	return sp_mesh


func _build_birch_or_autumn_preset(is_birch: bool) -> CosmoTreePreset:
	var preset := _build_spruce_preset(1 if is_birch else 0, 10.6 if is_birch else 9.8)
	var tp := preset.trunk_params as CosmoTrunkParams
	tp.height = 11.4 if is_birch else 9.6
	tp.radius_bottom = 0.21 if is_birch else 0.30
	tp.lean = 0.16
	var lvl: CosmoBranchLevel = preset.branch_levels[0]
	lvl.count = 24
	lvl.start = 0.32
	lvl.angle = 52.0
	lvl.up_force = 0.24
	var fp_b: CosmoFoliageParams = preset.foliage_params as CosmoFoliageParams
	if fp_b:
		fp_b.leaf_count = 10
		fp_b.leaf_size = 1.80
	if is_birch:
		preset.trunk_material = PbrMat.make("bark_birch", Color(0.96, 0.96, 0.94), Vector3(1.0, 3.0, 1.0), 0.88, 0.0, false, 0.9)
	var lmat := (load("res://addons/cosmo_tree_gen/materials/leaves_03.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	lmat.set_shader_parameter("albedo", Color(0.46, 0.64, 0.24) if is_birch else Color(0.76, 0.42, 0.14))
	preset.foliage_material = lmat
	return preset


func _build_linden_preset() -> CosmoTreePreset:
	var preset := _build_spruce_preset(0, 8.8)
	var tp := preset.trunk_params as CosmoTrunkParams
	tp.radius_bottom = 0.30
	tp.radius_top = 0.06
	tp.lean = 0.14
	var lvl: CosmoBranchLevel = preset.branch_levels[0]
	lvl.count = 24
	lvl.start = 0.34
	lvl.end = 0.96
	lvl.angle = 58.0
	lvl.length = 0.46
	lvl.gnarl = 0.22
	lvl.up_force = 0.20
	var fp_l := preset.foliage_params as CosmoFoliageParams
	fp_l.leaf_count = 13
	fp_l.leaf_size = 2.05
	var lmat := (load("res://addons/cosmo_tree_gen/materials/leaves_01.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	lmat.set_shader_parameter("albedo", Color(0.84, 0.96, 0.78))
	preset.foliage_material = lmat
	return preset


func _build_natural_bush_preset(variant: int, lite: bool) -> CosmoTreePreset:
	var preset := CosmoTreePreset.new()
	preset.create_trunk = false
	var tp := CosmoTrunkParams.new()
	tp.height = 0.22 if variant == 0 else 0.26
	tp.radius_bottom = 0.04
	tp.radius_top = 0.0
	tp.lean = 0.0
	tp.wobble = 0.0
	preset.trunk_params = tp

	var lvl := CosmoBranchLevel.new()
	lvl.count = (7 if lite else 10) if variant == 0 else (6 if lite else 9)
	lvl.terminal = true
	lvl.start = 0.0
	lvl.end = 1.0
	lvl.angle = 54.0 if variant == 0 else 62.0
	lvl.length = 0.45 if variant == 0 else 0.50
	lvl.radius = 1.0
	lvl.segments = 1
	lvl.gnarl = 0.16 if variant == 0 else 0.22
	lvl.up_force = 0.12 if variant == 0 else 0.08
	preset.branch_levels = [lvl]

	var fp := CosmoFoliageParams.new()
	fp.type = 2
	fp.leaf_count = (10 if lite else 14) if variant == 0 else (9 if lite else 13)
	fp.leaf_tip = true
	fp.leaf_size = 0.70 if variant == 0 else 0.65
	fp.leaf_size_variance = 0.30
	fp.leaf_start = 0.0
	fp.leaf_inner_ao = 0.0
	preset.foliage_params = fp

	var mat_path := "res://addons/cosmo_tree_gen/materials/leaves_03.tres" if variant == 0 else "res://addons/cosmo_tree_gen/materials/leaves_01.tres"
	var lmat := (load(mat_path) as ShaderMaterial).duplicate() as ShaderMaterial
	lmat.set_shader_parameter("albedo", Color(0.88, 0.98, 0.80) if variant == 0 else Color(0.95, 1.00, 0.78))
	preset.foliage_material = lmat
	return preset


func _build_tall_pine_preset() -> CosmoTreePreset:
	var preset := _build_spruce_preset(0, 15.2)
	var tp := preset.trunk_params as CosmoTrunkParams
	tp.radius_bottom = 0.32
	tp.radius_top = 0.06
	tp.lean = 0.12
	var lvl: CosmoBranchLevel = preset.branch_levels[0]
	lvl.count = 22
	lvl.start = 0.56
	lvl.end = 0.98
	lvl.angle = 72.0
	lvl.length = 0.36
	lvl.up_force = 0.18
	preset.trunk_material = PbrMat.make("bark_pine", Color(0.96, 0.88, 0.84), Vector3(1.0, 3.5, 1.0), 0.94, 0.0, false, 0.95)
	var fp_p := preset.foliage_params as CosmoFoliageParams
	fp_p.leaf_count = 12
	fp_p.leaf_size = 2.15
	var lmat := (load("res://addons/cosmo_tree_gen/materials/leaves_03.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	lmat.set_shader_parameter("albedo", Color(0.50, 0.84, 0.52))
	preset.foliage_material = lmat
	return preset


func _build_oak_preset() -> CosmoTreePreset:
	var preset := _build_spruce_preset(1, 10.4)
	var tp := preset.trunk_params as CosmoTrunkParams
	tp.radius_bottom = 0.44
	tp.radius_top = 0.12
	tp.flare = 0.95
	var lvl: CosmoBranchLevel = preset.branch_levels[0]
	lvl.count = 28
	lvl.start = 0.36
	lvl.end = 0.94
	lvl.angle = 62.0
	lvl.length = 0.56
	lvl.gnarl = 0.28
	lvl.up_force = 0.20
	var fp_o := preset.foliage_params as CosmoFoliageParams
	fp_o.leaf_count = 15
	fp_o.leaf_size = 2.35
	var lmat := (load("res://addons/cosmo_tree_gen/materials/leaves_03.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	lmat.set_shader_parameter("albedo", Color(0.62, 0.96, 0.52))
	preset.foliage_material = lmat
	return preset


func _build_blossom_preset() -> CosmoTreePreset:
	var preset := _build_spruce_preset(0, 8.6)
	var tp := preset.trunk_params as CosmoTrunkParams
	tp.radius_bottom = 0.24
	tp.lean = 0.22
	var lvl: CosmoBranchLevel = preset.branch_levels[0]
	lvl.count = 24
	lvl.start = 0.34
	lvl.angle = 55.0
	lvl.length = 0.50
	lvl.up_force = 0.22
	var fp_c := preset.foliage_params as CosmoFoliageParams
	fp_c.leaf_count = 14
	fp_c.leaf_size = 1.95
	var lmat := (load("res://addons/cosmo_tree_gen/materials/leaves_03.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	lmat.set_shader_parameter("albedo", Color(0.92, 0.62, 0.72))
	preset.foliage_material = lmat
	return preset


func _build_willow_preset() -> CosmoTreePreset:
	var preset := _build_spruce_preset(1, 9.8)
	var tp := preset.trunk_params as CosmoTrunkParams
	tp.radius_bottom = 0.36
	tp.lean = 0.20
	var lvl: CosmoBranchLevel = preset.branch_levels[0]
	lvl.count = 30
	lvl.start = 0.40
	lvl.end = 0.96
	lvl.angle = 68.0
	lvl.length = 0.58
	lvl.gnarl = 0.24
	lvl.up_force = -0.68
	preset.trunk_material = PbrMat.make("bark_willow", Color.WHITE, Vector3(1.0, 2.5, 1.0), 0.94, 0.0, false, 0.90)
	var fp_w := preset.foliage_params as CosmoFoliageParams
	fp_w.leaf_count = 14
	fp_w.leaf_size = 2.10
	var lmat := (load("res://addons/cosmo_tree_gen/materials/leaves_03.tres") as ShaderMaterial).duplicate() as ShaderMaterial
	lmat.set_shader_parameter("albedo", Color(0.36, 0.56, 0.20))
	preset.foliage_material = lmat
	return preset


func _build_cobblestone_and_trails() -> void:
	# Winding S-curve 3D Cobblestone Road ("бруківка з вигинами") + Basalt Curbs + Lanterns from Casino (0,12.5) to Pit Stop (-16,65.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cobble_mat := StandardMaterial3D.new()
	cobble_mat.vertex_color_use_as_albedo = true
	cobble_mat.roughness = 0.78
	var tex_stone := load("res://assets/textures/pbr/marble_01/diff.jpg") as Texture2D
	if tex_stone:
		cobble_mat.albedo_texture = tex_stone
	var tex_norm := load("res://assets/textures/pbr/marble_01/nor.jpg") as Texture2D
	if tex_norm:
		cobble_mat.normal_enabled = true
		cobble_mat.normal_texture = tex_norm
		cobble_mat.normal_scale = 0.8
	var tex_rough := load("res://assets/textures/pbr/marble_01/rough.jpg") as Texture2D
	if tex_rough:
		cobble_mat.roughness_texture = tex_rough
		cobble_mat.roughness = 0.95

	var steps := 92
	var road_half_w := 2.3
	var lantern_mat := StandardMaterial3D.new(); lantern_mat.albedo_color = Color(0.18, 0.17, 0.16); lantern_mat.metallic = 0.65
	_road_bulb_mat = StandardMaterial3D.new(); _road_bulb_mat.albedo_color = Color(1.0, 0.86, 0.50); _road_bulb_mat.emission_enabled = true; _road_bulb_mat.emission = Color(1.0, 0.78, 0.35); _road_bulb_mat.emission_energy_multiplier = 0.0
	var glow_bulb := _road_bulb_mat
	var rng := RandomNumberGenerator.new(); rng.seed = 4421

	var lantern_pts: Array[Vector3] = []
	var stone_tfs: Array[Transform3D] = []
	for i: int in range(steps):
		var z0 := lerpf(12.2, 65.8, float(i) / float(steps))
		var z1 := lerpf(12.2, 65.8, float(i + 1) / float(steps))
		var edge0 := clampf(minf(float(i) / 4.0, float(steps - i) / 4.0), 0.0, 1.0)
		var edge1 := clampf(minf(float(i + 1) / 4.0, float(steps - (i + 1)) / 4.0), 0.0, 1.0)
		var lift0 := lerpf(0.04, 0.18, edge0)
		var lift1 := lerpf(0.04, 0.18, edge1)
		var c0 := Vector3(cobble_road_x(z0), sample_height(cobble_road_x(z0), z0) + lift0, z0)
		var c1 := Vector3(cobble_road_x(z1), sample_height(cobble_road_x(z1), z1) + lift1, z1)
		var fwd := Vector3(c1.x - c0.x, 0.0, c1.z - c0.z).normalized()
		var rt := Vector3(fwd.z, 0.0, -fwd.x).normalized() * road_half_w
		var uv0 := Vector2(0.0, float(i) * 0.55)
		var uv1 := Vector2(1.0, float(i) * 0.55)
		var uv2 := Vector2(1.0, float(i + 1) * 0.55)
		var uv3 := Vector2(0.0, float(i + 1) * 0.55)

		var shade := Color(0.56, 0.54, 0.50) if (i % 2 == 0) else Color(0.48, 0.46, 0.44)
		var curb_col := Color(0.32, 0.31, 0.30)
		var r_in := rt * 0.86
		for tri: Array in [[c0 - r_in, uv0, c0 + r_in, uv1, c1 + r_in, uv2], [c0 - r_in, uv0, c1 + r_in, uv2, c1 - r_in, uv3]]:
			st.set_color(shade); st.set_normal(Vector3.UP)
			st.set_uv(tri[1]); st.add_vertex(tri[0])
			st.set_uv(tri[3]); st.add_vertex(tri[2])
			st.set_uv(tri[5]); st.add_vertex(tri[4])
		for side: float in [-1.0, 1.0]:
			var a := c0 + r_in * side; var b := c0 + rt * side - Vector3(0, 0.42, 0)
			var c := c1 + rt * side - Vector3(0, 0.42, 0); var d := c1 + r_in * side
			st.set_color(curb_col); st.set_normal(Vector3.UP)
			st.set_uv(uv0); st.add_vertex(a); st.set_uv(uv1); st.add_vertex(b); st.set_uv(uv2); st.add_vertex(c)
			st.set_uv(uv0); st.add_vertex(a); st.set_uv(uv2); st.add_vertex(c); st.set_uv(uv3); st.add_vertex(d)

		if i % 7 == 3:
			var side_s := 1.0 if ((i / 7) % 2 == 0) else -1.0
			var lpos := c0 + rt * side_s * 1.18
			lpos.y = sample_height(lpos.x, lpos.z) - 0.12
			# Keep road lantern posts out of the Race Pit Stop bay & parked car area
			if not (absf(lpos.x - (-16.0)) < 9.2 and lpos.z > 57.5):
				lantern_pts.append(lpos)

	var road_mesh := st.commit()
	for ti: int in range(26):
		var u := float(ti) / 25.0
		for p2: Vector2 in [mirror_trail_pos(u), east_trail_pos(u), ferris_trail_pos(u)]:
			var jx := p2.x + rng.randf_range(-0.35, 0.35)
			var jz := p2.y + rng.randf_range(-0.35, 0.35)
			var hy := sample_height(jx, jz)
			if hy > WATER_LEVEL + 0.15:
				var sc := rng.randf_range(0.75, 1.25)
				stone_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, 1.0, sc * 0.8)), Vector3(jx, hy - 0.018, jz)))

	var post_pm := CylinderMesh.new(); post_pm.top_radius = 0.06; post_pm.bottom_radius = 0.09; post_pm.height = 2.52; post_pm.radial_segments = 10; post_pm.rings = 1
	var bulb_bm := SphereMesh.new(); bulb_bm.radius = 0.15; bulb_bm.height = 0.30; bulb_bm.radial_segments = 12; bulb_bm.rings = 6
	for lp: Vector3 in lantern_pts:
		var post := MeshInstance3D.new()
		post.mesh = post_pm; post.material_override = lantern_mat; post.position = lp + Vector3(0, 1.26, 0)
		add_child(post)
		var bulb := MeshInstance3D.new()
		bulb.mesh = bulb_bm; bulb.material_override = glow_bulb; bulb.position = lp + Vector3(0, 2.60, 0)
		add_child(bulb)
		var r_light := OmniLight3D.new()
		r_light.position = lp + Vector3(0, 2.64, 0)
		r_light.light_color = Color(1.0, 0.80, 0.44)
		r_light.light_energy = 0.0
		r_light.omni_range = 15.5
		r_light.omni_attenuation = 1.15
		r_light.shadow_enabled = false
		r_light.distance_fade_enabled = true
		r_light.distance_fade_begin = 52.0
		r_light.distance_fade_length = 18.0
		r_light.visible = false
		add_child(r_light)
		_road_lanterns.append(r_light)

	var rmi := MeshInstance3D.new()
	rmi.name = "CobblestoneRoadMesh"
	rmi.mesh = road_mesh
	rmi.material_override = cobble_mat
	add_child(rmi)

	var road_col := StaticBody3D.new()
	road_col.name = "CobblestoneRoadCollider"
	road_col.collision_layer = 1
	road_col.collision_mask = 0
	var road_cs := CollisionShape3D.new()
	road_cs.shape = road_mesh.create_trimesh_shape()
	road_col.add_child(road_cs)
	rmi.add_child(road_col)

	var step_mat := PbrMat.make("rock_cliff", Color(0.82, 0.80, 0.76), Vector3(1.0, 1.0, 1.0), 0.90, 0.0, true)
	var step_mesh := CylinderMesh.new(); step_mesh.top_radius = 0.65; step_mesh.bottom_radius = 0.72; step_mesh.height = 0.06; step_mesh.radial_segments = 7
	if stone_tfs.size() > 0:
		_populate_mm(MultiMeshInstance3D.new(), step_mesh, step_mat, stone_tfs, false)


func _build_outdoor_gadgets() -> void:
	# 1. Mirror Lake Wooden Dock Pier + Interactive Brass Duck Horn at (-39.0, 1.92, -16.0)
	var wood_mat := PbrMat.make("wood_planks_dirt", Color(0.76, 0.64, 0.50), Vector3(2.2, 2.2, 1.0), 0.86, 0.0, true)
	var pier := StaticBody3D.new(); pier.name = "MirrorLakePier"; pier.position = Vector3(-42.0, WATER_LEVEL + 0.35, -18.0); pier.rotation.y = 0.45
	add_child(pier)
	var pmesh := BoxMesh.new(); pmesh.size = Vector3(2.8, 0.22, 7.6)
	var pmi := MeshInstance3D.new(); pmi.mesh = pmesh; pmi.material_override = wood_mat; pier.add_child(pmi)
	var pcs := CollisionShape3D.new(); var pb := BoxShape3D.new(); pb.size = Vector3(2.8, 0.22, 7.6); pcs.shape = pb; pier.add_child(pcs)
	for px: float in [-1.15, 1.15]:
		for pz: float in [-2.8, 0.2, 3.0]:
			var post := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.12; pm.bottom_radius = 0.14; pm.height = 1.6; pm.radial_segments = 10; pm.rings = 1
			post.mesh = pm; post.material_override = wood_mat; post.position = Vector3(px, -0.35, pz); pier.add_child(post)

	var brass := PbrMat.make("brass_aged", Color(1.0, 0.94, 0.76), Vector3.ONE, 0.28, 0.92)
	var horn := MeshInstance3D.new(); var hm := CylinderMesh.new(); hm.top_radius = 0.22; hm.bottom_radius = 0.05; hm.height = 0.55; hm.radial_segments = 12; hm.rings = 1
	horn.mesh = hm; horn.material_override = brass; horn.position = Vector3(1.15, 0.68, -2.8); horn.rotation_degrees = Vector3(72.0, 0.0, 0.0)
	pier.add_child(horn)
	var horn_body := StaticBody3D.new(); horn_body.collision_layer = 2; horn_body.collision_mask = 0; horn_body.position = Vector3(1.15, 0.72, -2.8)
	var hcs := CollisionShape3D.new(); var hbox := BoxShape3D.new(); hbox.size = Vector3(1.4, 1.6, 1.4); hcs.shape = hbox; horn_body.add_child(hcs)
	horn_body.set_meta("interact_id", "duck_horn"); horn_body.set_meta("interact_title", "Подути в качину манку (покликати птахів)")
	pier.add_child(horn_body)

	# 2. Giant Bouncy Forest Mushroom Trampoline along Mirror Lake Trail (-30.0, h, 8.0)
	var sy := sample_height(-30.0, 8.0)
	var shroom := Node3D.new(); shroom.position = Vector3(-30.0, sy, 8.0)
	add_child(shroom)
	var stem_m := CylinderMesh.new(); stem_m.top_radius = 0.42; stem_m.bottom_radius = 0.56; stem_m.height = 0.9; stem_m.radial_segments = 14; stem_m.rings = 1
	var smi := MeshInstance3D.new(); smi.mesh = stem_m; smi.material_override = StandardMaterial3D.new()
	(smi.material_override as StandardMaterial3D).albedo_color = Color(0.92, 0.88, 0.78); smi.position = Vector3(0, 0.45, 0); shroom.add_child(smi)
	var cap_m := SphereMesh.new(); cap_m.radius = 1.45; cap_m.height = 0.95; cap_m.radial_segments = 20; cap_m.rings = 10
	var cap_mat := StandardMaterial3D.new(); cap_mat.albedo_color = Color(0.98, 0.84, 0.84); cap_mat.roughness = 0.45
	var mcap_tex := load("res://assets/textures/pbr_custom/flora_aquatic/mushroom_diff.png") as Texture2D
	if mcap_tex:
		cap_mat.albedo_texture = mcap_tex
		cap_mat.emission_texture = mcap_tex
	else:
		cap_mat.albedo_color = Color(0.92, 0.22, 0.28)
	cap_mat.emission_enabled = true; cap_mat.emission = Color(0.75, 0.14, 0.24); cap_mat.emission_energy_multiplier = 0.55
	var cmi := MeshInstance3D.new(); cmi.mesh = cap_m; cmi.material_override = cap_mat; cmi.position = Vector3(0, 0.95, 0); shroom.add_child(cmi)
	var sh_body := StaticBody3D.new(); sh_body.collision_layer = 2; sh_body.collision_mask = 0; sh_body.position = Vector3(0, 1.0, 0)
	var scs := CollisionShape3D.new(); var scyl := CylinderShape3D.new(); scyl.radius = 1.5; scyl.height = 1.6; scs.shape = scyl; sh_body.add_child(scs)
	sh_body.set_meta("interact_id", "bounce_shroom"); sh_body.set_meta("interact_title", "Стрибнути на грибі-батуті (Політ над долиною!)")
	shroom.add_child(sh_body)

	# 3. Ancient Weather Altar on East Overlook (40.0, h, 22.0)
	var wy := sample_height(40.0, 22.0)
	var altar := Node3D.new(); altar.position = Vector3(40.0, wy, 22.0)
	add_child(altar)
	var stone_m := BoxMesh.new(); stone_m.size = Vector3(1.4, 1.35, 1.4)
	var am := MeshInstance3D.new(); am.mesh = stone_m; am.material_override = PbrMat.make("travertine", Color(0.84, 0.86, 0.92), Vector3.ONE, 0.72, 0.0, true); am.position = Vector3(0, 0.68, 0); altar.add_child(am)
	var orb_mat := StandardMaterial3D.new(); orb_mat.albedo_color = Color(0.32, 0.88, 1.0); orb_mat.emission_enabled = true; orb_mat.emission = Color(0.32, 0.88, 1.0); orb_mat.emission_energy_multiplier = 2.2
	_weather_orb = MeshInstance3D.new(); var om := SphereMesh.new(); om.radius = 0.42; om.height = 0.84; om.radial_segments = 18; om.rings = 9
	_weather_orb.mesh = om; _weather_orb.material_override = orb_mat; _weather_orb.position = Vector3(0, 1.85, 0); altar.add_child(_weather_orb)
	var ab := StaticBody3D.new(); ab.collision_layer = 2; ab.collision_mask = 0; ab.position = Vector3(0, 1.35, 0)
	var acs := CollisionShape3D.new(); var abox := BoxShape3D.new(); abox.size = Vector3(1.8, 2.4, 1.8); acs.shape = abox; ab.add_child(acs)
	ab.set_meta("interact_id", "weather_altar"); ab.set_meta("interact_title", "Вівтар погоди (змінити погоду миттєво)")
	altar.add_child(ab)


func _make_tree_shadow_proxy(aabb: AABB) -> ArrayMesh:
	var h := maxf(aabb.size.y, 3.0)
	var r_crown := clampf(maxf(aabb.size.x, aabb.size.z) * 0.39, 0.9, 4.4)
	var c_xz := Vector2(aabb.get_center().x, aabb.get_center().z)

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.22
	trunk.bottom_radius = 0.34
	trunk.height = h * 0.48
	trunk.radial_segments = 6
	trunk.rings = 1

	var crown := SphereMesh.new()
	crown.radius = 1.0
	crown.height = 2.0
	crown.radial_segments = 6
	crown.rings = 2

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(trunk, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, aabb.position.y + h * 0.24, 0.0)))
	var crown_basis := Basis.from_scale(Vector3(r_crown, h * 0.34, r_crown))
	st.append_from(crown, 0, Transform3D(crown_basis, Vector3(c_xz.x * 0.65, aabb.position.y + h * 0.64, c_xz.y * 0.65)))
	return st.commit()


func _build_cosmo_forest() -> void:
	var ash_preset := load("res://addons/cosmo_tree_gen/presets/ash.tres") as CosmoTreePreset

	var tree_bundles: Array[Dictionary] = []
	var bundle_specs := [
		[func(): return _build_spruce_preset(0, 11.2), 101, Color(0.16, 0.30, 0.14), Color(0.28, 0.18, 0.12), 1],
		[func(): return _build_spruce_preset(1, 14.2), 202, Color(0.20, 0.34, 0.17), Color(0.26, 0.17, 0.12), 1],
		[func(): return ash_preset, 303, Color(0.24, 0.44, 0.18), Color(0.32, 0.24, 0.18), 0],
		[func(): return _build_birch_or_autumn_preset(true), 404, Color(0.46, 0.64, 0.24), Color(0.58, 0.56, 0.52), 0],
		[func(): return _build_birch_or_autumn_preset(false), 505, Color(0.76, 0.42, 0.14), Color(0.32, 0.21, 0.14), 0],
		[func(): return _build_linden_preset(), 606, Color(0.26, 0.48, 0.20), Color(0.30, 0.20, 0.14), 0],
		[func(): return _build_tall_pine_preset(), 617, Color(0.14, 0.31, 0.16), Color(0.44, 0.26, 0.17), 1],
		[func(): return _build_oak_preset(), 628, Color(0.18, 0.42, 0.15), Color(0.28, 0.20, 0.14), 2],
		[func(): return _build_blossom_preset(), 639, Color(0.92, 0.62, 0.72), Color(0.30, 0.20, 0.16), 2],
		[func(): return _build_willow_preset(), 650, Color(0.36, 0.56, 0.20), Color(0.30, 0.22, 0.15), 2]
	]
	for vi in range(bundle_specs.size()):
		var spc: Array = bundle_specs[vi]
		tree_bundles.append(_make_cosmo_tree_bundle((spc[0] as Callable).call(), int(spc[1]), spc[2] as Color, spc[3] as Color, int(spc[4])))
	var lite_bush := _use_low_poly_bush_primary()
	var bush_meshes: Array[ArrayMesh] = [
		_build_mesh_reg(func(): return _make_cosmo_tree_mesh(_build_natural_bush_preset(0, lite_bush), 707)),
		_build_mesh_reg(func(): return _make_cosmo_tree_mesh(_build_natural_bush_preset(1, lite_bush), 808))
	]

	var tree_buckets: Array[Array] = [[], [], [], [], [], [], [], [], [], []]
	var bush_buckets: Array[Array] = [[], []]
	var tree_collider_pts: Array[Vector3] = []
	var ph_tfs: Array[Transform3D] = []
	var shrub_mesh: ArrayMesh = _build_mesh_reg(func():
		var sm := _load_generated_flora("res://assets/models/generated/shrub_01.glb", "", "res://assets/models/shrub_01/shrub_01.gltf", 2200, 0.055)
		if sm:
			_wrap_mesh_interactive(sm, Color(0.92, 1.0, 0.88), 2.4, 0.72, 0.14, 0.42, "bush")
		return sm
	, true)

	var tree_collider_parent := StaticBody3D.new()
	tree_collider_parent.name = "TreeColliders"
	add_child(tree_collider_parent)
	var trunk_shape := CylinderShape3D.new()
	trunk_shape.radius = 0.34
	trunk_shape.height = 5.5

	var rng := RandomNumberGenerator.new()
	rng.seed = 202612
	for i in range(2400):
		var outskirt_bias := (i % 5 >= 2)
		var wx := rng.randf_range(-236.0, 236.0)
		var wz := rng.randf_range(-236.0, 236.0)
		if outskirt_bias and maxf(absf(wx), absf(wz)) < 105.0:
			var ang := rng.randf() * TAU
			var rad := rng.randf_range(115.0, 236.0)
			wx = clampf(cos(ang) * rad, -236.0, 236.0)
			wz = clampf(sin(ang) * rad, -236.0, 236.0)
		if absf(wx) < 30.0 and absf(wz) < 20.5:
			continue
		if _is_near_road_or_track(wx, wz, 5.2):
			continue
		var h := sample_height(wx, wz)
		if h < WATER_LEVEL + 0.85 or h > 48.0:
			continue
		var sc := rng.randf_range(0.75, 1.44)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.04, 0.04), rng.randf() * TAU, rng.randf_range(-0.04, 0.04))).scaled(Vector3(sc, sc, sc))
		var r_pick := rng.randf()
		var variant := 0
		if h < WATER_LEVEL + 3.8 and r_pick < 0.34:
			variant = 9
		elif r_pick < 0.17: variant = 0
		elif r_pick < 0.31: variant = 1
		elif r_pick < 0.43: variant = 2
		elif r_pick < 0.56: variant = 3
		elif r_pick < 0.65: variant = 4
		elif r_pick < 0.72: variant = 5
		elif r_pick < 0.83: variant = 6
		elif r_pick < 0.93: variant = 7
		else: variant = 8
		tree_buckets[variant].append(Transform3D(b, Vector3(wx, h - 0.12, wz)))
		if Vector2(wx, wz).length() < 185.0:
			tree_collider_pts.append(Vector3(wx, h + 2.6, wz))

	for bi: int in range(bush_meshes.size()):
		var bm := bush_meshes[bi]
		if bm == null:
			continue
		_wrap_mesh_interactive(bm, Color(0.95, 1.0, 0.90), 2.5, 0.72, 0.14, 0.45, "bush")
		for _i in range(1250):
			var wx := rng.randf_range(-228.0, 228.0)
			var wz := rng.randf_range(-228.0, 228.0)
			if absf(wx) < 25.0 and absf(wz) < 15.0: continue
			if _is_near_road_or_track(wx, wz, 2.8): continue
			var h := sample_height(wx, wz)
			if h < WATER_LEVEL + 0.55 or h > 47.0: continue
			var sc := rng.randf_range(1.11, 1.95)
			bush_buckets[bi].append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.05, wz)))

	if shrub_mesh:
		var s_h := maxf(shrub_mesh.get_aabb().size.y, 0.30)
		var norm_s := clampf(1.88 / s_h, 0.52, 3.3)
		for _i in range(720):
			var wx := rng.randf_range(-225.0, 225.0)
			var wz := rng.randf_range(-225.0, 225.0)
			if absf(wx) < 25.0 and absf(wz) < 15.0: continue
			if _is_near_road_or_track(wx, wz, 2.8): continue
			var h := sample_height(wx, wz)
			if h < WATER_LEVEL + 0.55 or h > 47.0: continue
			var sc := norm_s * rng.randf_range(0.82, 1.35)
			ph_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.06, wz)))

	for cp: Vector3 in tree_collider_pts:
		var cs := CollisionShape3D.new()
		cs.shape = trunk_shape
		cs.position = cp
		tree_collider_parent.add_child(cs)

	for v in range(tree_bundles.size()):
		var bun: Dictionary = tree_bundles[v]
		var tm0: ArrayMesh = bun["lod0"]
		var tm1: ArrayMesh = bun["lod1"]
		var tspr: ArrayMesh = bun["sprite"]
		var list: Array = tree_buckets[v]
		if tm0 and list.size() > 0:
			var tfs: Array[Transform3D] = []
			for tf in list:
				tfs.append(tf)
			_tree_mms.append_array(_populate_chunked_mm("TreeV" + str(v), tm0, null, tfs, false, 0.0, 240.0, 12, true))
			var sh_list := _populate_chunked_mm("TreeSh" + str(v), _make_tree_shadow_proxy(tm0.get_aabb()), null, tfs, true, 0.0, 240.0, 12, true)
			var init_sh := int(ConfigManager.graphics.get("shadows", 1)) >= 1
			for sn in sh_list:
				sn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				sn.visible = init_sh
			_tree_shadow_mms.append_array(sh_list)
			if tm1:
				var lod1_list := _populate_chunked_mm("TreeLOD1_" + str(v), tm1, null, tfs, false, 0.0, 240.0, 12, true)
				for n in lod1_list:
					n.visibility_range_begin = 32.0
					n.visibility_range_end = 78.0
				_tree_lod1_mms.append_array(lod1_list)
			if tspr:
				var spr_list := _populate_chunked_mm("TreeSpr_" + str(v), tspr, null, tfs, false, 0.0, 240.0, 12, true)
				for n in spr_list:
					n.visibility_range_begin = 76.0
					n.visibility_range_end = 250.0
				_tree_sprite_mms.append_array(spr_list)

	for bi: int in range(bush_meshes.size()):
		var bm := bush_meshes[bi]
		if bm == null:
			continue
		var btfs: Array[Transform3D] = []
		for tf in bush_buckets[bi]:
			btfs.append(tf)
		if btfs.size() > 0:
			_bush_mms.append_array(_populate_chunked_mm("Bush" + str(bi), bm, null, btfs, true, 92.0, 232.0, 18, true))

	if shrub_mesh and ph_tfs.size() > 0:
		_bush_mms.append_array(_populate_chunked_mm("PolyShrub", shrub_mesh, null, ph_tfs, true, 92.0, 230.0, 18, true))


func _build_simple_grass_and_plants(player: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 202613

	# 1. Chunked Grass across entire valley & outer foothills (-224..224, strictly off all roads & trails!)
	var sgt_script := load("res://addons/simplegrasstextured/grass.gd") as GDScript
	var grass_cells: Dictionary = {}
	if sgt_script:
		var sgt_mesh: Mesh = _extract_merged_mesh("res://assets/models/generated/grass_tuft.glb")
		if sgt_mesh == null:
			sgt_mesh = load("res://addons/simplegrasstextured/default_mesh.tres") as Mesh
		var using_3d_tuft := (sgt_mesh != load("res://addons/simplegrasstextured/default_mesh.tres"))
		var grass_mat := ShaderMaterial.new()
		grass_mat.shader = load("res://shaders/interactive_plant_opaque.gdshader" if using_3d_tuft else "res://shaders/interactive_plant.gdshader") as Shader
		grass_mat.set_shader_parameter("use_albedo_tex", true)
		var tuft_diff := load("res://assets/textures/pbr_custom/grass_tuft/diff.png") as Texture2D
		var tuft_nor := load("res://assets/textures/pbr_custom/grass_tuft/nor.png") as Texture2D
		if tuft_diff:
			grass_mat.set_shader_parameter("albedo_tex", tuft_diff)
			grass_mat.set_shader_parameter("albedo_tint", Color(0.84, 0.92, 0.78))
		else:
			grass_mat.set_shader_parameter("albedo_tex", load("res://addons/simplegrasstextured/textures/grassbushcc008.png") as Texture2D)
			grass_mat.set_shader_parameter("albedo_tint", Color(0.46, 0.76, 0.30))
		if tuft_nor:
			grass_mat.set_shader_parameter("use_normal_tex", true)
			grass_mat.set_shader_parameter("normal_tex", tuft_nor)
		if not using_3d_tuft:
			grass_mat.set_shader_parameter("alpha_cutoff", 0.44)
		grass_mat.set_shader_parameter("mesh_height", 1.0)
		grass_mat.set_shader_parameter("roughness_val", 0.74)
		grass_mat.set_shader_parameter("bend_radius", 1.9)
		grass_mat.set_shader_parameter("bend_strength", 0.65)
		grass_mat.set_shader_parameter("wind_strength", 0.07)
		grass_mat.set_shader_parameter("sss_strength", 0.48)
		grass_mat.set_meta("fol_group", "grass")
		_foliage_mats.append(grass_mat)

		for i: int in range(148000):
			var wx := rng.randf_range(-224.0, 224.0)
			var wz := rng.randf_range(-224.0, 224.0)
			if (i % 5 >= 3) and maxf(absf(wx), absf(wz)) < 98.0:
				var ang := rng.randf() * TAU
				var rad := rng.randf_range(102.0, 224.0)
				wx = clampf(cos(ang) * rad, -224.0, 224.0)
				wz = clampf(sin(ang) * rad, -224.0, 224.0)
			if _is_near_road_or_track(wx, wz, 2.45): continue
			var h := sample_height(wx, wz)
			if h < WATER_LEVEL + 0.45 or h > 48.0: continue
			if absf(sample_height(wx + 1.0, wz) - h) > 1.65 or absf(sample_height(wx, wz + 1.0) - h) > 1.65:
				continue
			var sc := rng.randf_range(0.64, 1.16)
			var rot := rng.randf() * TAU
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.08, 0.08), rot, rng.randf_range(-0.08, 0.08))).scaled(Vector3(1.12 * sc, 0.42 * sc, 1.12 * sc))
			var sgx := clampi(int((wx + 224.0) / 18.667), 0, 23)
			var sgz := clampi(int((wz + 224.0) / 18.667), 0, 23)
			var gk := Vector2i(sgx, sgz)
			if not grass_cells.has(gk):
				grass_cells[gk] = [] as Array[Transform3D]
			(grass_cells[gk] as Array[Transform3D]).append(Transform3D(b, Vector3(wx, h - 0.03, wz)))

		for gk_var in grass_cells.keys():
			var gk: Vector2i = gk_var
			var cell_tfs: Array[Transform3D] = []
			cell_tfs.assign(grass_cells[gk])
			var gx: int = gk.x / 2
			var gz: int = gk.y / 2
			var sub_i: int = (gk.x % 2) * 2 + (gk.y % 2)
			var sg_node: MultiMeshInstance3D = sgt_script.new()
			sg_node.name = "SimpleGrassChunk_%d_%d_%d" % [gx, gz, sub_i]
			sg_node.set("interactive", false)
			sg_node.set("optimization_by_distance", false)
			add_child(sg_node)

			sg_node.multimesh = MultiMesh.new()
			sg_node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			sg_node.multimesh.mesh = sgt_mesh
			sg_node.multimesh.instance_count = cell_tfs.size()
			for idx in range(cell_tfs.size()):
				sg_node.multimesh.set_instance_transform(idx, cell_tfs[idx])

			sg_node.material_override = grass_mat
			sg_node.visibility_range_end = 96.0
			sg_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sg_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			_simple_grass_chunks.append(sg_node)

		var sg_singleton := get_node_or_null("/root/SimpleGrass")
		if sg_singleton:
			sg_singleton.call("set_interactive", false)

	# 2. ALL 4 PolyHaven 3D Fern Variants across valley & outskirts
	var fern_tints := [
		Color(0.92, 1.02, 0.88),
		Color(0.84, 0.98, 0.78),
		Color(1.00, 0.96, 0.80),
		Color(0.88, 1.00, 0.94)
	]
	var fern_idx := 0
	for f_name: String in ["fern_02_a", "fern_02_b", "fern_02_c", "fern_02_d"]:
		var f_tint: Color = fern_tints[fern_idx % fern_tints.size()]
		fern_idx += 1
		var fmesh := _build_mesh_reg(func():
			var fm := _load_generated_flora("res://assets/models/generated/fern_02.glb", f_name, "res://assets/models/fern_02/fern_02.gltf", 1350, 0.035)
			if fm: _wrap_mesh_interactive(fm, f_tint, 2.1, 0.68, 0.14, 0.45)
			return fm
		, true)
		if fmesh == null:
			continue
		var fern_tfs: Array[Transform3D] = []
		for _i in range(1150):
			var wx := rng.randf_range(-222.0, 222.0)
			var wz := rng.randf_range(-222.0, 222.0)
			if _is_near_road_or_track(wx, wz, 2.6): continue
			var h := sample_height(wx, wz)
			if h < WATER_LEVEL + 0.50 or h > 47.0: continue
			var sc := rng.randf_range(0.95, 1.95)
			fern_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.02, wz)))
		_fern_mms.append_array(_populate_chunked_mm("Fern_" + f_name, fmesh, null, fern_tfs, false, 64.0, 225.0, 18, true))

	# 3. Diverse Meadow Flora (Poly Haven Photogrammetry Scans + Upgraded Botanical Wildflowers)
	for fl_name: String in ["flower_gazania_b_LOD0", "flower_gazania_c_LOD0", "flower_gazania_d_LOD0", "flower_gazania_e_LOD0", "flower_gazania_f_LOD0", "flower_gazania_g_LOD0"]:
		var flm := _build_mesh_reg(func():
			var m := _load_generated_flora("res://assets/models/generated/flower_gazania.glb", fl_name, "res://assets/models/flower_gazania/flower_gazania.gltf", 1200, 0.020)
			if m: _wrap_mesh_interactive(m, Color(0.98, 0.94, 0.88), 1.95, 0.68, 0.16, 0.0)
			return m
		, true)
		if flm == null:
			continue
		var fl_tfs: Array[Transform3D] = []
		for _c in range(62):
			var cx := rng.randf_range(-216.0, 216.0)
			var cz := rng.randf_range(-216.0, 216.0)
			for _k in range(4):
				var wx := cx + rng.randf_range(-3.4, 3.4)
				var wz := cz + rng.randf_range(-3.4, 3.4)
				if _is_near_road_or_track(wx, wz, 2.5): continue
				var h := sample_height(wx, wz)
				if h < WATER_LEVEL + 0.50 or h > 46.0: continue
				var sc := rng.randf_range(0.62, 1.05)
				fl_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.01, wz)))
		if fl_tfs.size() > 0:
			_flower_mms.append_array(_populate_chunked_mm("Flower_" + fl_name, flm, null, fl_tfs, false, 58.0, 220.0, 18, true))

	var ph_flower_specs := [
		["dandelion_01", ["dandelion_01_a_LOD1", "dandelion_01_b_LOD1", "dandelion_01_c_LOD0", "dandelion_01_d_LOD0"], 75, 5, Vector2(1.00, 1.60)],
		["flower_empodium", ["flower_empodium_a_LOD0", "flower_empodium_b_LOD0", "flower_empodium_c_LOD0"], 70, 5, Vector2(0.78, 1.25)],
		["celandine_01", ["celandine_01_a_LOD0", "celandine_01_b_LOD0", "celandine_01_c_LOD0", "celandine_01_d_LOD0"], 68, 5, Vector2(0.85, 1.35)],
		["periwinkle_plant", ["periwinkle_plant_01_LOD0", "periwinkle_plant_02_LOD0", "periwinkle_plant_03_LOD0"], 58, 4, Vector2(0.55, 0.92)],
		["shrub_sorrel_01", ["shrub_sorrel_01_b", "shrub_sorrel_01_d", "shrub_sorrel_01_e"], 65, 5, Vector2(1.20, 1.85)],
	]
	for phs: Array in ph_flower_specs:
		var glb_path := "res://assets/models/generated/%s.glb" % str(phs[0])
		if not ResourceLoader.exists(glb_path):
			continue
		for node_nm: String in (phs[1] as Array):
			var phm := _build_mesh_reg(func():
				var m := _extract_named_mesh(glb_path, node_nm)
				if m: _wrap_mesh_interactive(m, Color(0.96, 0.98, 0.92), 1.9, 0.65, 0.16, 0.0, "flora")
				return m
			, true)
			if phm == null:
				continue
			var p_tfs: Array[Transform3D] = []
			for _c in range(int(phs[2])):
				var cx := rng.randf_range(-216.0, 216.0)
				var cz := rng.randf_range(-216.0, 216.0)
				for _k in range(int(phs[3])):
					var wx := cx + rng.randf_range(-3.6, 3.6)
					var wz := cz + rng.randf_range(-3.6, 3.6)
					if _is_near_road_or_track(wx, wz, 2.5): continue
					var h := sample_height(wx, wz)
					if h < WATER_LEVEL + 0.48 or h > 46.0: continue
					var sr_ph: Vector2 = phs[4]
					var sc := rng.randf_range(sr_ph.x, sr_ph.y)
					p_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.01, wz)))
			if p_tfs.size() > 0:
				_flower_mms.append_array(_populate_chunked_mm("PHFlower_" + node_nm, phm, null, p_tfs, false, 58.0, 220.0, 18, true))

	var wild_specs := [
		["BlueLupine", 0, Color(0.44, 0.56, 1.00), 135, 6, Vector2(0.62, 1.02)],
		["WhiteChamomile", 1, Color(0.99, 0.98, 0.94), 140, 7, Vector2(0.65, 1.05)],
		["CrimsonPoppy", 2, Color(0.96, 0.24, 0.28), 115, 5, Vector2(0.65, 1.02)],
		["WildLavender", 0, Color(0.72, 0.48, 0.98), 120, 6, Vector2(0.60, 0.98)],
		["MeadowButtercup", 1, Color(1.00, 0.86, 0.18), 125, 6, Vector2(0.62, 1.00)],
		["PinkFireweed", 0, Color(0.98, 0.48, 0.76), 108, 5, Vector2(0.68, 1.08)],
		["BlueForgetMeNot", 1, Color(0.48, 0.80, 1.00), 115, 7, Vector2(0.62, 0.98)]
	]
	for ws_def: Array in wild_specs:
		var w_name := str(ws_def[0])
		var wm := _build_mesh_reg(func():
			var glb_p := "res://assets/models/generated/flora/%s.glb" % w_name
			if ResourceLoader.exists(glb_p):
				var gm := _extract_merged_mesh(glb_p)
				if gm and gm.get_surface_count() > 0:
					_wrap_mesh_interactive(gm, Color.WHITE, 2.0, 0.68, 0.16, 0.0, "flora")
					return gm
			return _make_wildflower_mesh(ws_def[2] as Color, int(ws_def[1]))
		, true)
		var wtfs: Array[Transform3D] = []
		for _c in range(int(ws_def[3])):
			var cx := rng.randf_range(-216.0, 216.0)
			var cz := rng.randf_range(-216.0, 216.0)
			for _k in range(int(ws_def[4])):
				var wx := cx + rng.randf_range(-3.8, 3.8)
				var wz := cz + rng.randf_range(-3.8, 3.8)
				if _is_near_road_or_track(wx, wz, 2.4): continue
				var h := sample_height(wx, wz)
				if h < WATER_LEVEL + 0.45 or h > 46.0: continue
				var sr: Vector2 = ws_def[5]
				var sc := rng.randf_range(sr.x, sr.y)
				wtfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.01, wz)))
		if wtfs.size() > 0:
			_flower_mms.append_array(_populate_chunked_mm(w_name, wm, null, wtfs, false, 60.0, 220.0, 18, true))

	# 4. Varied Poly Haven Meadow Grass Clumps + Moss Clusters
	for cl_name: String in ["grass_medium_01_tall_a_LOD0", "grass_medium_01_tall_b_LOD0", "grass_medium_01_mid_a_LOD0", "grass_medium_01_small_a_LOD0"]:
		var clm := _build_mesh_reg(func():
			var m := _load_generated_flora("res://assets/models/generated/grass_medium_01.glb", cl_name, "res://assets/models/grass_medium_01/grass_medium_01.gltf", 1350, 0.032)
			if m: _wrap_mesh_interactive(m, Color(0.88, 0.96, 0.82), 2.0, 0.65, 0.16, 0.36)
			return m
		, true)
		if clm == null: continue
		var cl_tfs: Array[Transform3D] = []
		for _i in range(2100):
			var wx := rng.randf_range(-220.0, 220.0)
			var wz := rng.randf_range(-220.0, 220.0)
			if _is_near_road_or_track(wx, wz, 2.4): continue
			var h := sample_height(wx, wz)
			if h < WATER_LEVEL + 0.42 or h > 47.0: continue
			var sc := rng.randf_range(1.25, 2.15)
			cl_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.02, wz)))
		_grass_clump_mms.append_array(_populate_chunked_mm("GrassClump_" + cl_name, clm, null, cl_tfs, false, 62.0, 222.0, 18, true))

	if ResourceLoader.exists("res://assets/models/generated/grass_medium_02.glb"):
		for g2_name: String in ["grass_medium_02_b", "grass_medium_02_c", "grass_medium_02_d", "grass_medium_02_e"]:
			var g2m := _build_mesh_reg(func():
				var m := _extract_named_mesh("res://assets/models/generated/grass_medium_02.glb", g2_name)
				if m: _wrap_mesh_interactive(m, Color(0.88, 0.96, 0.80), 2.0, 0.65, 0.16, 0.0, "grass")
				return m
			, true)
			if g2m == null: continue
			var g2_tfs: Array[Transform3D] = []
			for _i in range(2400):
				var wx := rng.randf_range(-220.0, 220.0)
				var wz := rng.randf_range(-220.0, 220.0)
				if _is_near_road_or_track(wx, wz, 2.4): continue
				var h := sample_height(wx, wz)
				if h < WATER_LEVEL + 0.42 or h > 47.0: continue
				var sc := rng.randf_range(1.15, 2.10)
				g2_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.02, wz)))
			_grass_clump_mms.append_array(_populate_chunked_mm("GrassMeadow02_" + g2_name, g2m, null, g2_tfs, false, 62.0, 222.0, 18, true))

	for extra_g: Array in [["GoldenOatGrass", Color(0.68, 0.56, 0.24), 0.72, 0, 1400], ["ForestCloverTurf", Color(0.16, 0.42, 0.18), 0.24, 1, 1500]]:
		var eg_name := str(extra_g[0])
		var eg_mesh := _build_mesh_reg(func():
			var glb_p := "res://assets/models/generated/flora/%s.glb" % eg_name
			if ResourceLoader.exists(glb_p):
				var gm := _extract_merged_mesh(glb_p)
				if gm and gm.get_surface_count() > 0:
					_wrap_mesh_interactive(gm, Color.WHITE, 2.0, 0.72, 0.22, 0.0, "flora")
					return gm
			return _make_grass_variety_mesh(extra_g[1] as Color, float(extra_g[2]), int(extra_g[3]))
		, true)
		var eg_tfs: Array[Transform3D] = []
		for _i in range(int(extra_g[4])):
			var wx := rng.randf_range(-218.0, 218.0)
			var wz := rng.randf_range(-218.0, 218.0)
			if _is_near_road_or_track(wx, wz, 2.4): continue
			var h := sample_height(wx, wz)
			if h < WATER_LEVEL + 0.42 or h > 47.0: continue
			var sc := rng.randf_range(0.85, 1.55)
			eg_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h - 0.01, wz)))
		if eg_tfs.size() > 0:
			_grass_clump_mms.append_array(_populate_chunked_mm(eg_name, eg_mesh, null, eg_tfs, false, 58.0, 220.0, 18, true))

	var moss_mesh := _build_mesh_reg(func():
		var mm := _load_generated_flora("res://assets/models/generated/moss_01.glb", "", "res://assets/models/moss_01/moss_01.gltf", 2400, 0.03)
		if mm == null: return null
		_wrap_mesh_interactive(mm, Color(0.84, 0.98, 0.78), 1.6, 0.25, 0.04, 0.0)
		return mm
	, true)
	var moss_tfs: Array[Transform3D] = []
	if moss_mesh:
		var mw := maxf(moss_mesh.get_aabb().size.x, 0.25)
		var norm_m := clampf(0.85 / mw, 0.4, 2.5)
		for _c in range(135):
			var cx := rng.randf_range(-218.0, 218.0)
			var cz := rng.randf_range(-218.0, 218.0)
			for _k in range(5):
				var wx := cx + rng.randf_range(-3.2, 3.2)
				var wz := cz + rng.randf_range(-3.2, 3.2)
				if _is_near_road_or_track(wx, wz, 2.6): continue
				var h := sample_height(wx, wz)
				if h < WATER_LEVEL + 0.15 or h > 46.0: continue
				var sc := norm_m * rng.randf_range(0.75, 1.45)
				moss_tfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.1, 0.1), rng.randf() * TAU, rng.randf_range(-0.1, 0.1))).scaled(Vector3(sc, sc * 0.85, sc)), Vector3(wx, h - 0.02, wz)))
		if moss_tfs.size() > 0:
			_fern_mms.append_array(_populate_chunked_mm("PolyMoss", moss_mesh, null, moss_tfs, false, 58.0, 220.0, 18, true))

	# 5. Floating Lake Water Lilies & Organic Marsh Reed Clusters
	var lily_mesh: Mesh = _extract_merged_mesh("res://assets/models/generated/flora/water_lily.glb")
	var lily_mat: Material = null
	var lily_y := WATER_LEVEL + 0.008
	if lily_mesh == null:
		var lily_pad := CylinderMesh.new(); lily_pad.top_radius = 0.42; lily_pad.bottom_radius = 0.42; lily_pad.height = 0.03; lily_pad.radial_segments = 9
		lily_mesh = lily_pad
		var lm := StandardMaterial3D.new(); lm.albedo_color = Color(0.14, 0.44, 0.16); lm.roughness = 0.55
		lily_mat = lm
		lily_y = WATER_LEVEL + 0.03
	var lily_tfs: Array[Transform3D] = []
	for lake_c: Vector2 in [Vector2(-68.0, -28.0), Vector2(72.0, 34.0), Vector2(25.5, 54.0)]:
		for _k in range(28):
			var ang := rng.randf() * TAU
			var rad := rng.randf_range(8.0, 28.0)
			var lx := lake_c.x + cos(ang) * rad
			var lz := lake_c.y + sin(ang) * rad
			if sample_height(lx, lz) < WATER_LEVEL - 0.25:
				var sc := rng.randf_range(0.65, 1.45)
				lily_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, sc, sc)), Vector3(lx, lily_y, lz)))
	if lily_tfs.size() > 0:
		_flower_mms.append_array(_populate_chunked_mm("WaterLily", lily_mesh, lily_mat, lily_tfs, false, 65.0, 120.0, 3, true))

	# 5b. Swaying Underwater Lake Algae / Kelp Tufts
	var algae_gen := _extract_merged_mesh("res://assets/models/generated/flora/underwater_algae.glb")
	var algae_mesh: Mesh = null
	var algae_mat: Material = null
	var algae_pivot_k := 0.0
	if algae_gen and algae_gen.get_surface_count() > 0:
		_wrap_mesh_interactive(algae_gen, Color(0.75, 0.96, 0.80), 1.6, 0.45, 0.20, 0.0, "flora")
		algae_mesh = algae_gen
	else:
		var algae_blade := CylinderMesh.new()
		algae_blade.top_radius = 0.010; algae_blade.bottom_radius = 0.055; algae_blade.height = 1.0; algae_blade.radial_segments = 4
		algae_mesh = algae_blade
		var am := ShaderMaterial.new()
		am.shader = load("res://shaders/foliage_wind.gdshader")
		am.set_shader_parameter("color_base", Color(0.06, 0.26, 0.12))
		am.set_shader_parameter("color_tip", Color(0.24, 0.66, 0.30))
		am.set_shader_parameter("wind_speed", 0.62)
		am.set_shader_parameter("wind_strength", 0.07)
		am.set_shader_parameter("is_grass_blade", true)
		am.set_meta("fol_group", "flora")
		_foliage_mats.append(am)
		algae_mat = am
		algae_pivot_k = 0.45

	var algae_tfs: Array[Transform3D] = []
	var algae_zones := [
		[Vector2(-49.0, -21.0), 36, 2.0, 11.0],
		[Vector2(-68.0, -28.0), 85, 4.0, 28.0],
		[Vector2(72.0, 34.0), 90, 5.0, 32.0],
		[Vector2(25.5, 54.0), 45, 3.0, 15.0]
	]
	for az in algae_zones:
		var center: Vector2 = az[0]
		for _a in range(int(az[1])):
			var ang := rng.randf() * TAU
			var rad := rng.randf_range(float(az[2]), float(az[3]))
			var cx := center.x + cos(ang) * rad
			var cz := center.y + sin(ang) * rad
			if absf(cx) < 25.0 and absf(cz) < 15.0: continue
			var h := sample_height(cx, cz)
			if h < WATER_LEVEL - 0.35:
				var max_h := maxf(0.28, WATER_LEVEL - h - 0.18)
				for _b in range(rng.randi_range(4, 7)):
					var bx := cx + rng.randf_range(-0.45, 0.45)
					var bz := cz + rng.randf_range(-0.45, 0.45)
					var bh := sample_height(bx, bz)
					if bh < WATER_LEVEL - 0.30:
						var sy := minf(rng.randf_range(0.45, 1.35), max_h)
						var sx := rng.randf_range(0.8, 1.4)
						algae_tfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.18, 0.18), rng.randf() * TAU, rng.randf_range(-0.18, 0.18))).scaled(Vector3(sx, sy, sx)), Vector3(bx, bh + (sy * algae_pivot_k if algae_pivot_k > 0.0 else -0.02), bz)))
	if algae_tfs.size() > 0:
		_flower_mms.append_array(_populate_chunked_mm("UnderwaterAlgae", algae_mesh, algae_mat, algae_tfs, false, 70.0, 120.0, 3, true))

	# Forest Red-Cap Mushrooms
	var sh_mesh: Mesh = _extract_merged_mesh("res://assets/models/generated/flora/forest_mushroom.glb")
	var sh_mat: Material = null
	var sh_pivot_k := -0.02
	if sh_mesh == null:
		var sh_cap := SphereMesh.new(); sh_cap.radius = 0.18; sh_cap.height = 0.16; sh_cap.radial_segments = 8; sh_cap.rings = 5
		sh_mesh = sh_cap
		var sm := StandardMaterial3D.new(); sm.albedo_color = Color(0.82, 0.16, 0.14); sm.roughness = 0.55
		sh_mat = sm
		sh_pivot_k = 0.08
	var sh_tfs: Array[Transform3D] = []
	for _m in range(140):
		var wx := rng.randf_range(-90.0, 90.0)
		var wz := rng.randf_range(-90.0, 90.0)
		if _is_near_road_or_track(wx, wz, 2.8): continue
		var h := sample_height(wx, wz)
		if h > WATER_LEVEL + 1.1:
			var sc := rng.randf_range(0.6, 1.5)
			sh_tfs.append(Transform3D(Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0)).scaled(Vector3(sc, sc, sc)), Vector3(wx, h + (sh_pivot_k * sc if sh_pivot_k > 0.0 else sh_pivot_k), wz)))
	if sh_tfs.size() > 0:
		_flower_mms.append_array(_populate_chunked_mm("ForestMushroom", sh_mesh, sh_mat, sh_tfs, false, 45.0, 95.0, 3, true))

	# 6. Clustered Organic Lakeside Reeds
	var reed_gen := _extract_merged_mesh("res://assets/models/generated/flora/cattail_reed.glb")
	var reed_mesh: Mesh = null
	var reed_mat: Material = null
	var reed_pivot_k := 0.0
	if reed_gen and reed_gen.get_surface_count() > 0:
		_wrap_mesh_interactive(reed_gen, Color.WHITE, 2.2, 0.65, 0.20, 0.0, "reed")
		reed_mesh = reed_gen
	else:
		var rm := CylinderMesh.new()
		rm.top_radius = 0.014; rm.bottom_radius = 0.042; rm.height = 1.65; rm.radial_segments = 5
		reed_mesh = rm
		var rmat := ShaderMaterial.new()
		rmat.shader = load("res://shaders/foliage_wind.gdshader")
		rmat.set_shader_parameter("color_base", Color(0.16, 0.28, 0.09))
		rmat.set_shader_parameter("color_tip", Color(0.45, 0.38, 0.16))
		rmat.set_shader_parameter("is_grass_blade", false)
		rmat.set_shader_parameter("is_cattail_reed", true)
		rmat.set_meta("fol_group", "reed")
		_foliage_mats.append(rmat)
		reed_mat = rmat
		reed_pivot_k = 0.60

	var reed_tfs: Array[Transform3D] = []
	for _c in range(95):
		var anchor_x := rng.randf_range(-115.0, 115.0)
		var anchor_z := rng.randf_range(-115.0, 115.0)
		if absf(anchor_x) < 25.0 and absf(anchor_z) < 15.0: continue
		var ah := sample_height(anchor_x, anchor_z)
		if ah < WATER_LEVEL - 0.35 or ah > WATER_LEVEL + 0.65: continue
		var blades := rng.randi_range(4, 11)
		for _b in range(blades):
			var wx := anchor_x + rng.randf_range(-1.9, 1.9)
			var wz := anchor_z + rng.randf_range(-1.9, 1.9)
			if _is_near_road_or_track(wx, wz, 2.5): continue
			var h := sample_height(wx, wz)
			if h >= WATER_LEVEL - 0.45 and h <= WATER_LEVEL + 0.65:
				var sc := rng.randf_range(0.55, 1.38)
				reed_tfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.14, 0.14), rng.randf() * TAU, rng.randf_range(-0.14, 0.14))).scaled(Vector3(sc, sc, sc)), Vector3(wx, h + (reed_pivot_k * sc if reed_pivot_k > 0.0 else -0.04), wz)))
	_reed_mm = _populate_mm(MultiMeshInstance3D.new(), reed_mesh, reed_mat, reed_tfs, false, true)
	_reed_mm.visibility_range_end = 95.0


func _populate_chunked_mm(prefix: String, mesh: Mesh, mat: Material, transforms: Array[Transform3D], shadow: bool, vis_end: float, bounds_half: float, grid_n: int, disable_gi: bool = false) -> Array[MultiMeshInstance3D]:
	var cells: Dictionary = {}
	var step := (bounds_half * 2.0) / float(grid_n)
	for tf in transforms:
		var gx := clampi(int((tf.origin.x + bounds_half) / step), 0, grid_n - 1)
		var gz := clampi(int((tf.origin.z + bounds_half) / step), 0, grid_n - 1)
		var k := Vector2i(gx, gz)
		if not cells.has(k):
			cells[k] = [] as Array[Transform3D]
		(cells[k] as Array[Transform3D]).append(tf)

	var out: Array[MultiMeshInstance3D] = []
	for k in cells.keys():
		var c_tfs: Array[Transform3D] = cells[k]
		var inst := _populate_mm(MultiMeshInstance3D.new(), mesh, mat, c_tfs, shadow, disable_gi)
		inst.name = "%s_%d_%d" % [prefix, k.x, k.y]
		if vis_end > 0.0:
			inst.visibility_range_end = vis_end
		out.append(inst)
	return out


func _populate_mm(mm_inst: MultiMeshInstance3D, mesh: Mesh, mat: Material, transforms: Array[Transform3D], shadow: bool, disable_gi: bool = false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	mm_inst.multimesh = mm
	if mat:
		mm_inst.material_override = mat
	mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if disable_gi:
		mm_inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mm_inst)
	return mm_inst


func _wrap_mesh_interactive(mesh: ArrayMesh, tint: Color, bend_radius: float, bend_strength: float, wind_strength: float, force_cutoff: float, fol_group: String = "flora") -> void:
	if mesh == null:
		return
	var plant_shader := load("res://shaders/interactive_plant.gdshader") as Shader
	if plant_shader == null:
		return
	var mesh_h := maxf(mesh.get_aabb().size.y, 0.25)
	for s: int in range(mesh.get_surface_count()):
		var src_mat: Material = mesh.surface_get_material(s)
		var sh_mat := ShaderMaterial.new()
		sh_mat.shader = plant_shader
		var final_tint := tint
		var cutoff := force_cutoff
		if src_mat is StandardMaterial3D:
			var sm := src_mat as StandardMaterial3D
			final_tint = sm.albedo_color * tint
			sh_mat.set_shader_parameter("roughness_val", sm.roughness)
			if sm.albedo_texture:
				sh_mat.set_shader_parameter("use_albedo_tex", true)
				sh_mat.set_shader_parameter("albedo_tex", sm.albedo_texture)
			if sm.normal_enabled and sm.normal_texture:
				sh_mat.set_shader_parameter("use_normal_tex", true)
				sh_mat.set_shader_parameter("normal_tex", sm.normal_texture)
			if cutoff <= 0.01 and (sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_HASH):
				cutoff = sm.alpha_scissor_threshold if sm.alpha_scissor_threshold > 0.05 else 0.40
		elif src_mat is ShaderMaterial:
			var ssm := src_mat as ShaderMaterial
			var alb = ssm.get_shader_parameter("albedo")
			if alb is Color:
				final_tint = (alb as Color) * tint
			var atex = ssm.get_shader_parameter("albedo_texture")
			if atex is Texture2D:
				sh_mat.set_shader_parameter("use_albedo_tex", true)
				sh_mat.set_shader_parameter("albedo_tex", atex)
			var ath = ssm.get_shader_parameter("alpha_scissor_threshold")
			if cutoff <= 0.01 and ath != null:
				cutoff = float(ath)
		sh_mat.set_shader_parameter("albedo_tint", final_tint)
		sh_mat.set_shader_parameter("alpha_cutoff", cutoff)
		sh_mat.set_shader_parameter("mesh_height", mesh_h)
		sh_mat.set_shader_parameter("bend_radius", bend_radius)
		sh_mat.set_shader_parameter("bend_strength", bend_strength)
		sh_mat.set_shader_parameter("wind_strength", wind_strength)
		sh_mat.set_meta("fol_group", fol_group)
		mesh.surface_set_material(s, sh_mat)
		_foliage_mats.append(sh_mat)


func _make_grass_variety_mesh(tint_col: Color, blade_h: float, style: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bi: int in range(6 if style == 0 else 5):
		var ang := float(bi) * TAU / float(6 if style == 0 else 5)
		var ox := cos(ang) * (0.09 if style == 0 else 0.14)
		var oz := sin(ang) * (0.09 if style == 0 else 0.14)
		if style == 0:
			var tip_x := ox * 1.9
			var tip_z := oz * 1.9
			var h := blade_h * (0.78 + fmod(float(bi) * 0.37, 0.44))
			var side := Vector3(-sin(ang), 0.0, cos(ang)) * 0.024
			st.add_vertex(Vector3(ox, 0.0, oz) - side)
			st.add_vertex(Vector3(ox, 0.0, oz) + side)
			st.add_vertex(Vector3(tip_x, h, tip_z))
		else:
			for li: int in range(3):
				var la := ang + float(li) * 2.094
				var c := Vector3(ox + cos(la) * 0.075, blade_h, oz + sin(la) * 0.075)
				st.add_vertex(Vector3(ox, blade_h * 0.45, oz))
				st.add_vertex(c + Vector3(cos(la + 0.5) * 0.06, 0.0, sin(la + 0.5) * 0.06))
				st.add_vertex(c + Vector3(cos(la - 0.5) * 0.06, 0.0, sin(la - 0.5) * 0.06))
	st.generate_normals()
	var m := st.commit()
	var plant_shader := load("res://shaders/interactive_plant_opaque.gdshader") as Shader
	if plant_shader and m.get_surface_count() > 0:
		var sm := ShaderMaterial.new()
		sm.shader = plant_shader
		sm.set_shader_parameter("albedo_tint", tint_col)
		sm.set_shader_parameter("mesh_height", maxf(blade_h, 0.25))
		sm.set_shader_parameter("bend_radius", 2.0)
		sm.set_shader_parameter("bend_strength", 0.72)
		sm.set_shader_parameter("wind_strength", 0.09)
		sm.set_meta("fol_group", "flora")
		m.surface_set_material(0, sm)
		_foliage_mats.append(sm)
	return m


func _make_wildflower_mesh(bloom_col: Color, style: int) -> ArrayMesh:
	var plant_shader := load("res://shaders/interactive_plant_opaque.gdshader") as Shader
	var stem_st := SurfaceTool.new()
	stem_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bloom_st := SurfaceTool.new()
	bloom_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var offsets := [Vector2(0.0, 0.0), Vector2(0.11, 0.07), Vector2(-0.10, 0.08)]
	var max_h := 0.58 if style == 0 else 0.42
	for si: int in range(offsets.size()):
		var ox: float = offsets[si].x
		var oz: float = offsets[si].y
		var h: float = max_h * (1.0 if si == 0 else (0.82 if si == 1 else 0.72))
		var tilt_x := ox * 0.45
		var tilt_z := oz * 0.45
		# Tapered quad-prism stem + 2 crossed basal leaves
		for a_i: int in range(2):
			var ang := float(a_i) * PI * 0.5
			var rx := cos(ang) * 0.016
			var rz := sin(ang) * 0.016
			var p0 := Vector3(ox - rx, 0.0, oz - rz)
			var p1 := Vector3(ox + rx, 0.0, oz + rz)
			var p2 := Vector3(ox + tilt_x + rx * 0.5, h, oz + tilt_z + rz * 0.5)
			var p3 := Vector3(ox + tilt_x - rx * 0.5, h, oz + tilt_z - rz * 0.5)
			stem_st.add_vertex(p0); stem_st.add_vertex(p1); stem_st.add_vertex(p2)
			stem_st.add_vertex(p0); stem_st.add_vertex(p2); stem_st.add_vertex(p3)
		for l_i: int in range(2):
			var la := float(l_i) * 2.1 + float(si)
			var ld := Vector3(cos(la), 0.25, sin(la)).normalized()
			var lr := Vector3(-ld.z, 0.0, ld.x) * 0.045
			var b0 := Vector3(ox, 0.04, oz)
			stem_st.add_vertex(b0); stem_st.add_vertex(b0 + ld * 0.14 + lr); stem_st.add_vertex(b0 + ld * 0.24)
			stem_st.add_vertex(b0); stem_st.add_vertex(b0 + ld * 0.24); stem_st.add_vertex(b0 + ld * 0.14 - lr)

		var top_p := Vector3(ox + tilt_x, h, oz + tilt_z)
		if style == 0:
			# Lupine / delphinium vertical floret spike
			for f_i: int in range(5):
				var fy := float(f_i) * 0.055
				var fa := float(f_i) * 1.45 + float(si)
				var fc := top_p - Vector3(0.0, fy, 0.0) + Vector3(cos(fa), 0.0, sin(fa)) * 0.032
				var fr := 0.042 * (1.0 - float(f_i) * 0.08)
				bloom_st.add_vertex(fc + Vector3(-fr, -fr * 0.6, 0.0))
				bloom_st.add_vertex(fc + Vector3(fr, -fr * 0.6, 0.0))
				bloom_st.add_vertex(fc + Vector3(0.0, fr, fr * 0.4))
				bloom_st.add_vertex(fc + Vector3(0.0, -fr * 0.6, -fr))
				bloom_st.add_vertex(fc + Vector3(0.0, -fr * 0.6, fr))
				bloom_st.add_vertex(fc + Vector3(fr * 0.4, fr, 0.0))
		elif style == 1:
			# White chamomile star petals
			for p_i: int in range(6):
				var pa := float(p_i) * TAU / 6.0 + float(si)
				var pd := Vector3(cos(pa), 0.04, sin(pa))
				var pr := Vector3(-pd.z, 0.0, pd.x) * 0.028
				bloom_st.add_vertex(top_p); bloom_st.add_vertex(top_p + pd * 0.085 + pr); bloom_st.add_vertex(top_p + pd * 0.11)
				bloom_st.add_vertex(top_p); bloom_st.add_vertex(top_p + pd * 0.11); bloom_st.add_vertex(top_p + pd * 0.085 - pr)
		else:
			# Crimson poppy cup petals
			for p_i: int in range(4):
				var pa := float(p_i) * TAU / 4.0 + float(si)
				var pd := Vector3(cos(pa), 0.55, sin(pa)).normalized()
				var pr := Vector3(-pd.z, 0.0, pd.x) * 0.055
				bloom_st.add_vertex(top_p); bloom_st.add_vertex(top_p + pd * 0.09 + pr); bloom_st.add_vertex(top_p + pd * 0.10 - pr)

	stem_st.generate_normals()
	bloom_st.generate_normals()
	var mesh := stem_st.commit()
	var bloom_arr := bloom_st.commit_to_arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bloom_arr)

	if plant_shader:
		var stem_m := ShaderMaterial.new()
		stem_m.shader = plant_shader
		stem_m.set_shader_parameter("albedo_tint", Color(0.18, 0.40, 0.14))
		stem_m.set_shader_parameter("mesh_height", max_h)
		stem_m.set_shader_parameter("bend_radius", 2.0)
		stem_m.set_shader_parameter("bend_strength", 0.72)
		stem_m.set_shader_parameter("wind_strength", 0.07)
		stem_m.set_meta("fol_group", "flora")
		mesh.surface_set_material(0, stem_m)
		_foliage_mats.append(stem_m)

		var bloom_m := ShaderMaterial.new()
		bloom_m.shader = plant_shader
		bloom_m.set_shader_parameter("albedo_tint", bloom_col)
		bloom_m.set_shader_parameter("mesh_height", max_h)
		bloom_m.set_shader_parameter("bend_radius", 2.0)
		bloom_m.set_shader_parameter("bend_strength", 0.74)
		bloom_m.set_shader_parameter("wind_strength", 0.07)
		bloom_m.set_shader_parameter("sss_strength", 0.65)
		bloom_m.set_meta("fol_group", "flora")
		mesh.surface_set_material(1, bloom_m)
		_foliage_mats.append(bloom_m)
	return mesh


func _apply_ratio_to_mm_list(mm_list: Array, ratio: float, vis_end: float, fade_margin: float = -1.0, vis_begin: float = 0.0) -> void:
	var acc := 0.0
	for mm_item in mm_list:
		var mm_node := mm_item as MultiMeshInstance3D
		if mm_node and mm_node.multimesh:
			var tot: int = mm_node.multimesh.instance_count
			var keep := 0
			if ratio >= 0.999:
				keep = tot
			elif ratio <= 0.001:
				keep = 0
			else:
				acc += float(tot) * ratio
				keep = clampi(int(floor(acc)), 0, tot)
				acc -= float(keep)
			mm_node.multimesh.visible_instance_count = keep
			mm_node.visibility_range_begin = vis_begin
			mm_node.visibility_range_end = vis_end
			if fade_margin >= 0.0:
				mm_node.visibility_range_end_margin = fade_margin
				mm_node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _apply_graphics_settings() -> void:
	var tree_density := clampf(float(ConfigManager.graphics.get("tree_density", 1.0)), 0.40, 1.60)
	var fol_density := clampf(float(ConfigManager.graphics.get("foliage_density", 1.0)), 0.40, 1.60)
	var dist_scale := clampf(float(ConfigManager.graphics.get("view_distance", 0.65)), 0.35, 1.50)
	var lod_detail := clampf(float(ConfigManager.graphics.get("lod_detail", 0.55)), 0.25, 1.50)
	var terrain_detail := clampi(int(ConfigManager.graphics.get("terrain_detail", 0)), 0, 2)
	var shadow_tier := clampi(int(ConfigManager.graphics.get("shadows", 1)), 0, 4)
	var clouds_tier := clampi(int(ConfigManager.graphics.get("clouds_quality", 1)), 0, 2)

	var fol_t := clampf((fol_density - 0.40) / 1.20, 0.0, 1.0)
	var grass_ratio := clampf((fol_density - 0.10) / 1.45, 0.16, 1.0)
	var bush_ratio := clampf((fol_density - 0.18) / 1.40, 0.10, 1.0)
	var tree_ratio := clampf(tree_density / 1.48, 0.24, 1.0)
	var lod_t := clampf((lod_detail - 0.25) / 1.25, 0.0, 1.0)
	var fol_dist_k := lerpf(0.72, 1.15, fol_t)
	var grass_dist := minf(102.0, maxf(18.0, lerpf(32.0, 84.0, lod_t) * dist_scale * fol_dist_k))
	var flora_dist := minf(90.0, maxf(16.0, lerpf(26.0, 72.0, lod_t) * dist_scale * fol_dist_k))
	var bush_dist := minf(98.0, maxf(18.0, lerpf(26.0, 76.0, lod_t) * dist_scale * fol_dist_k))
	var tree_lod0_end := minf(132.0, maxf(42.0, lerpf(56.0, 130.0, lod_t) * dist_scale))
	var tree_lod1_end := maxf(122.0, lerpf(135.0, 310.0, lod_t) * dist_scale)
	var tree_far_end := maxf(145.0, 275.0 * dist_scale)

	for mat: ShaderMaterial in _foliage_mats:
		if not is_instance_valid(mat):
			continue
		var fg := str(mat.get_meta("fol_group", ""))
		match fg:
			"grass":
				mat.set_shader_parameter("max_draw_dist", grass_dist)
				mat.set_shader_parameter("fade_span", maxf(grass_dist * 0.22, 6.0))
			"flora":
				mat.set_shader_parameter("max_draw_dist", flora_dist)
				mat.set_shader_parameter("fade_span", maxf(flora_dist * 0.22, 5.0))
			"bush":
				mat.set_shader_parameter("max_draw_dist", bush_dist)
				mat.set_shader_parameter("fade_span", maxf(bush_dist * 0.22, 6.0))
			"reed":
				var reed_dist := flora_dist + 20.0
				mat.set_shader_parameter("max_draw_dist", reed_dist)
				mat.set_shader_parameter("fade_span", 10.0)

	_apply_ratio_to_mm_list(_simple_grass_chunks, grass_ratio, grass_dist + 24.0)
	for sg in _simple_grass_chunks:
		if sg:
			sg.set("optimization_by_distance", false)

	for mm_list in [_fern_mms, _flower_mms, _grass_clump_mms]:
		_apply_ratio_to_mm_list(mm_list, grass_ratio, flora_dist + 22.0, 5.0)

	_apply_ratio_to_mm_list(_bush_mms, bush_ratio, bush_dist + 22.0, 6.0)
	for mm_node in _bush_mms:
		if mm_node:
			mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if is_instance_valid(_reed_mm) and _reed_mm.multimesh:
		_reed_mm.multimesh.visible_instance_count = mini(_reed_mm.multimesh.instance_count, maxi(1, int(round(float(_reed_mm.multimesh.instance_count) * grass_ratio))))
		_reed_mm.visibility_range_end = flora_dist + 38.0

	var tree_acc := 0.0
	var spr_enabled := tree_lod1_end < tree_far_end - 10.0
	for ti: int in range(_tree_mms.size()):
		var tm_node := _tree_mms[ti]
		if tm_node == null or tm_node.multimesh == null:
			continue
		var tot := tm_node.multimesh.instance_count
		var keep := 0
		if tree_ratio >= 0.999:
			keep = tot
		else:
			tree_acc += float(tot) * tree_ratio
			keep = clampi(int(floor(tree_acc)), 0, tot)
			tree_acc -= float(keep)
		tm_node.multimesh.visible_instance_count = keep
		tm_node.visibility_range_begin = 0.0
		tm_node.visibility_range_end = tree_lod0_end
		tm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if ti < _tree_shadow_mms.size() and is_instance_valid(_tree_shadow_mms[ti]) and _tree_shadow_mms[ti].multimesh:
			var tm_sh := _tree_shadow_mms[ti]
			var want_tree_sh := shadow_tier >= 1
			tm_sh.multimesh.visible_instance_count = mini(keep, tm_sh.multimesh.instance_count) if want_tree_sh else 0
			tm_sh.visible = (not _underground_culled) and (not _basement_ext_culled) and want_tree_sh
			tm_sh.visibility_range_begin = 0.0
			tm_sh.visibility_range_end = tree_lod1_end
			tm_sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if ti < _tree_lod1_mms.size() and is_instance_valid(_tree_lod1_mms[ti]) and _tree_lod1_mms[ti].multimesh:
			var tm_lod1 := _tree_lod1_mms[ti]
			tm_lod1.multimesh.visible_instance_count = mini(keep, tm_lod1.multimesh.instance_count)
			tm_lod1.visibility_range_begin = maxf(0.0, tree_lod0_end - 2.0)
			tm_lod1.visibility_range_end = tree_lod1_end
			tm_lod1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if ti < _tree_sprite_mms.size() and is_instance_valid(_tree_sprite_mms[ti]) and _tree_sprite_mms[ti].multimesh:
			var tm_spr := _tree_sprite_mms[ti]
			tm_spr.multimesh.visible_instance_count = mini(keep, tm_spr.multimesh.instance_count) if spr_enabled else 0
			tm_spr.visible = spr_enabled
			tm_spr.visibility_range_begin = maxf(0.0, tree_lod1_end - 2.0)
			tm_spr.visibility_range_end = tree_far_end
			tm_spr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	for rm_node in _rock_mms:
		if rm_node:
			rm_node.visibility_range_end = lerpf(48.0, 115.0, lod_t) * dist_scale
			rm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow_tier >= 3 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if terrain:
		terrain.mesh_lods = 5 if terrain_detail == 0 else 6
		if terrain.material:
			var use_lw := _use_lightweight_terrain_shader()
			if use_lw and _t3d_lightweight_shader != null:
				terrain.material.set("shader_override", _t3d_lightweight_shader)
			terrain.material.set("shader_override_enabled", use_lw)
			terrain.material.set("dual_scaling_enabled", (not use_lw) and terrain_detail >= 2)
			terrain.material.set("macro_variation_enabled", terrain_detail >= 1)
			terrain.material.set_shader_param("macro_variation_enabled", terrain_detail >= 1)

	if sky3d:
		var allow_ext_sh := (not _underground_culled) and (not _basement_ext_culled)
		if sky3d.sun:
			sky3d.sun.shadow_enabled = allow_ext_sh and (shadow_tier > 0)
			sky3d.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if shadow_tier >= 3 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sky3d.sun.directional_shadow_blend_splits = false
			sky3d.sun.directional_shadow_max_distance = 205.0 * dist_scale
			sky3d.sun.directional_shadow_fade_start = 0.85
			sky3d.sun.shadow_bias = 0.055
			sky3d.sun.shadow_normal_bias = 1.65
		if sky3d.moon:
			sky3d.moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sky3d.moon.shadow_enabled = allow_ext_sh and (shadow_tier >= 3) and (weather != null and weather.get_sun_y() <= -0.02)
		if sky3d.sky:
			sky3d.clouds_enabled = (not _underground_culled) and (clouds_tier > 0)
		if sky3d.environment:
			ConfigManager.apply_to_environment(sky3d.environment)
	if is_instance_valid(_reflection_probe):
		_reflection_probe.enable_shadows = shadow_tier >= 3
	if is_instance_valid(sky_clouds) and sky_clouds.has_method("set_shadow_quality"):
		sky_clouds.set_shadow_quality(shadow_tier)
	if weather:
		weather.sync_visuals_now(false)
