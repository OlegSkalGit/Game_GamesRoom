class_name DesertHubManager
extends Node3D

## Manages the 8 seamless Desert Hubs (+ 9th secret Golden Atoll), 8-sector Horizon meshes
## (eliminating Z-fighting with active hubs), 4 Valley Pass gates, DesertBuggy, DesertHorse,
## Caravan/Coastal road markers, shader prewarm, and hysteresis frame-budgeted streaming.

signal toast_requested(msg: String)
signal chips_awarded(amount: int)
signal enter_asteroid_requested
signal desert_hub_changed(hub_id: String, hub_name: String)

const TERRAIN_SHADER := preload("res://shaders/desert_terrain.gdshader")
const BEAM_SHADER := preload("res://shaders/searchlight_beam.gdshader")

const LOAD_MARGIN := 195.0
const UNLOAD_MARGIN := 335.0
const MAX_ACTIVE_HUBS := 3
const BUILD_BUDGET_MS := 3.5

const HUB_SCRIPT_PATHS: Dictionary = {
	"s": "res://scripts/world/hubs/hub_south_dunadrome.gd",
	"e": "res://scripts/world/hubs/hub_east_pyramid.gd",
	"n": "res://scripts/world/hubs/hub_north_canyon.gd",
	"w": "res://scripts/world/hubs/hub_west_ufo.gd",
	"se": "res://scripts/world/hubs/hub_se_oasis.gd",
	"sw": "res://scripts/world/hubs/hub_sw_corsairs.gd",
	"ne": "res://scripts/world/hubs/hub_ne_winds.gd",
	"nw": "res://scripts/world/hubs/hub_nw_glass.gd",
}

var _player: Node3D
var _quests = null
var _height_fn: Callable = Callable()
var _valley_edge_fn: Callable = Callable()
var _terrain_mat: ShaderMaterial
var _horizon_sectors: Dictionary = {} # hub_id -> MeshInstance3D
var _hubs: Dictionary = {} # hub_id -> DesertHubBase
var _active_order: Array[String] = []
var _building_queue: Array[String] = []
var _last_hub_id: String = ""
var _frozen: bool = false
var _suspended: bool = false
var _ug_desert: bool = false
var _buggy: DesertBuggy
var _horse: DesertHorse
var _atoll_root: Node3D
var _atoll_bridge: Node3D
var _atoll_claimed: bool = false
var _atoll_beams: Array[MeshInstance3D] = []
var _tick_accum: float = 0.0
var _prewarm_done: bool = false
var _prewarm_node: Node3D
var _prev_focus_pos: Vector3 = Vector3.ZERO
var _focus_vel: Vector3 = Vector3.ZERO
var _sandstorm_k: float = 0.0
var _wind_k: float = 0.25
var _gust_t: float = 0.0
var _wind_dust_fx: GPUParticles3D
var _storm_veil_fx: GPUParticles3D
var _wind_sfx: AudioStreamPlayer
var _last_weather_in_desert: bool = false


func setup(p_player: Node3D, p_height_fn: Callable, p_edge_fn: Callable, p_quests = null) -> void:
	name = "DesertHubManager"
	_player = p_player
	_height_fn = p_height_fn
	_valley_edge_fn = p_edge_fn
	_quests = p_quests
	DesertMath.bind_valley_edge_fn(p_edge_fn)
	_build_terrain_material()
	_build_horizon_sectors()
	_build_pass_arches_and_roads()
	_build_geoglyphs()
	_build_golden_atoll()
	_build_vehicles()
	_build_hubs()
	_build_desert_weather_fx()
	_prewarm_shaders()


func get_terrain_material() -> ShaderMaterial:
	return _terrain_mat


func get_buggy() -> DesertBuggy:
	return _buggy


func get_horse() -> DesertHorse:
	return _horse


func get_hub(hub_id: String):
	return _hubs.get(hub_id, null)


func get_all_hubs() -> Dictionary:
	return _hubs


func get_active_hub_count() -> int:
	var n := 0
	for id: String in _hubs.keys():
		if (_hubs[id] as DesertHubBase).is_hub_active():
			n += 1
	return n


func set_quests(p_quests) -> void:
	_quests = p_quests


func set_frozen(frozen: bool) -> void:
	_frozen = frozen
	for id: String in _hubs.keys():
		var h := _hubs[id] as DesertHubBase
		if h.is_hub_active():
			h.set_process((not frozen) and (not _suspended))


func set_desert_suspended(suspended: bool) -> void:
	if _suspended == suspended:
		return
	_suspended = suspended
	var pm := Node.PROCESS_MODE_DISABLED if suspended else Node.PROCESS_MODE_INHERIT
	for id: String in _hubs.keys():
		var h := _hubs[id] as DesertHubBase
		h.process_mode = pm
		if h.is_hub_active():
			h.set_process((not suspended) and (not _frozen))


func set_underground_desert_mode(ug: bool) -> void:
	if _ug_desert == ug:
		return
	_ug_desert = ug
	if is_instance_valid(_atoll_root):
		_atoll_root.visible = not ug
	if is_instance_valid(_wind_dust_fx) and ug:
		_wind_dust_fx.emitting = false
	if is_instance_valid(_storm_veil_fx) and ug:
		_storm_veil_fx.emitting = false


func get_wind_factor() -> float:
	return _wind_k


func get_sandstorm_factor() -> float:
	return _sandstorm_k


func set_sandstorm_factor(k: float) -> void:
	_sandstorm_k = clampf(k, 0.0, 1.0)
	if _terrain_mat:
		_terrain_mat.set_shader_parameter("sandstorm_k", _sandstorm_k)


func set_desert_weather(wind_k: float, storm_k: float, outdoors_in_desert: bool) -> void:
	var gust := 0.5 + 0.5 * sin(_gust_t * 0.42 + sin(_gust_t * 0.17) * 1.4)
	_wind_k = clampf(wind_k * (0.78 + gust * 0.42) + storm_k * 0.65, 0.10, 1.6)
	_sandstorm_k = clampf(storm_k, 0.0, 1.0)
	_last_weather_in_desert = outdoors_in_desert
	if _terrain_mat:
		_terrain_mat.set_shader_parameter("sandstorm_k", _sandstorm_k if outdoors_in_desert else 0.0)
	if is_instance_valid(_wind_dust_fx):
		_wind_dust_fx.emitting = outdoors_in_desert and (not _frozen) and (_wind_k > 0.35 or _sandstorm_k > 0.20)
		_wind_dust_fx.amount_ratio = clampf(0.12 + maxf(0.0, _wind_k - 0.3) * 0.42 + _sandstorm_k * 0.65, 0.08, 1.0)
		var pm := _wind_dust_fx.process_material as ParticleProcessMaterial
		if pm:
			var spd := 9.0 + _wind_k * 16.0 + _sandstorm_k * 18.0
			pm.initial_velocity_min = spd * 0.72
			pm.initial_velocity_max = spd * 1.18
	if is_instance_valid(_storm_veil_fx):
		var show_veil := outdoors_in_desert and _sandstorm_k > 0.25 and (not _frozen)
		_storm_veil_fx.emitting = show_veil
		_storm_veil_fx.amount_ratio = clampf((_sandstorm_k - 0.20) * 1.25, 0.1, 1.0)
	if is_instance_valid(_wind_sfx):
		var vol_k := clampf(_wind_k * 0.35 + _sandstorm_k * 0.65, 0.0, 1.0)
		if outdoors_in_desert and (not _frozen) and vol_k > 0.08:
			if not _wind_sfx.playing and DisplayServer.get_name() != "headless":
				_wind_sfx.play()
			_wind_sfx.volume_db = lerpf(-34.0, -7.0, vol_k)
			_wind_sfx.pitch_scale = lerpf(0.75, 1.32, vol_k)
		elif _wind_sfx.playing:
			_wind_sfx.stop()


func _build_desert_weather_fx() -> void:
	# 1. Ground-hugging wind-blown sand streaks / dust wisps (always gentle in desert, fierce in storms!)
	_wind_dust_fx = GPUParticles3D.new()
	_wind_dust_fx.name = "DesertWindDust"
	_wind_dust_fx.amount = 700
	_wind_dust_fx.lifetime = 1.65
	_wind_dust_fx.preprocess = 0.4
	_wind_dust_fx.visibility_aabb = AABB(Vector3(-42, -8, -42), Vector3(84, 24, 84))
	_wind_dust_fx.emitting = false
	var dpm := ParticleProcessMaterial.new()
	dpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dpm.emission_box_extents = Vector3(26.0, 4.5, 26.0)
	dpm.direction = Vector3(1.0, -0.04, 0.26).normalized()
	dpm.spread = 14.0
	dpm.initial_velocity_min = 9.0
	dpm.initial_velocity_max = 16.0
	dpm.gravity = Vector3(0.0, -0.35, 0.0)
	dpm.scale_min = 0.6
	dpm.scale_max = 1.6
	_wind_dust_fx.process_material = dpm
	var soft_tex := _make_soft_puff_texture()
	var streak := QuadMesh.new()
	streak.size = Vector2(0.42, 0.32)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.albedo_texture = soft_tex
	sm.albedo_color = Color(0.84, 0.66, 0.38, 0.18)
	streak.material = sm
	_wind_dust_fx.draw_pass_1 = streak
	add_child(_wind_dust_fx)

	# 2. Dense rolling Haboob sandstorm dust veil (visible in FOGGY haze & STORM sandstorm!)
	_storm_veil_fx = GPUParticles3D.new()
	_storm_veil_fx.name = "DesertStormVeil"
	_storm_veil_fx.amount = 280
	_storm_veil_fx.lifetime = 2.4
	_storm_veil_fx.visibility_aabb = AABB(Vector3(-50, -10, -50), Vector3(100, 32, 100))
	_storm_veil_fx.emitting = false
	var vpm := ParticleProcessMaterial.new()
	vpm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	vpm.emission_box_extents = Vector3(28.0, 7.0, 28.0)
	vpm.direction = Vector3(1.0, 0.02, 0.24).normalized()
	vpm.spread = 22.0
	vpm.initial_velocity_min = 16.0
	vpm.initial_velocity_max = 26.0
	vpm.gravity = Vector3.ZERO
	vpm.scale_min = 1.8
	vpm.scale_max = 3.8
	_storm_veil_fx.process_material = vpm
	var puff := QuadMesh.new()
	puff.size = Vector2(1.70, 1.30)
	var pm2 := StandardMaterial3D.new()
	pm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm2.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm2.albedo_texture = soft_tex
	pm2.albedo_color = Color(0.46, 0.28, 0.12, 0.075)
	puff.material = pm2
	_storm_veil_fx.draw_pass_1 = puff
	add_child(_storm_veil_fx)

	# 3. Synthesized looped desert wind howl (0 KB asset on disk!)
	_wind_sfx = AudioStreamPlayer.new()
	_wind_sfx.name = "DesertWindAudio"
	if DisplayServer.get_name() != "headless":
		var wav := AudioStreamWAV.new()
		wav.mix_rate = 16000
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		var n := 32000
		wav.loop_end = n
		var bytes := PackedByteArray()
		bytes.resize(n * 2)
		var rng := RandomNumberGenerator.new(); rng.seed = 9091
		var lp := 0.0
		var bp := 0.0
		for i in range(n):
			var raw := rng.randf_range(-1.0, 1.0)
			var mod := 0.55 + 0.45 * sin(float(i) / float(n) * TAU * 2.0)
			lp = lp * 0.96 + raw * 0.04
			bp = bp * 0.985 + lp * 0.06
			var s := clampi(int(bp * mod * 24000.0), -32767, 32767)
			bytes.encode_s16(i * 2, s)
		wav.data = bytes
		_wind_sfx.stream = wav
	_wind_sfx.volume_db = -34.0
	add_child(_wind_sfx)


func _make_soft_puff_texture() -> ImageTexture:
	var sz := 32
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in range(sz):
		for x in range(sz):
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var a := clampf(1.0 - smoothstep(0.15, 1.0, r), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a * a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_terrain_material() -> void:
	_terrain_mat = ShaderMaterial.new()
	_terrain_mat.shader = TERRAIN_SHADER
	_terrain_mat.set_shader_parameter("sand_alb", load("res://assets/textures/pbr/coast_sand_01/diff.jpg"))
	_terrain_mat.set_shader_parameter("sand_nor", load("res://assets/textures/pbr/coast_sand_01/nor.jpg"))
	_terrain_mat.set_shader_parameter("rock_alb", load("res://assets/textures/pbr/rock_cliff/diff.jpg"))
	_terrain_mat.set_shader_parameter("rock_nor", load("res://assets/textures/pbr/rock_cliff/nor.jpg"))
	_terrain_mat.set_shader_parameter("ocean_y", DesertMath.OCEAN_Y)


func _build_horizon_sectors() -> void:
	# Exact 8-sector horizon mesh (matches active hub perimeters 1:1 -> zero cracks & zero Z-fighting!)
	var h_root := Node3D.new()
	h_root.name = "HorizonSectors"
	add_child(h_root)

	for hid: String in DesertMath.HUB_IDS:
		var spec: Dictionary = DesertMath.HUB_SPECS[hid]
		var inner := bool(spec["inner"])
		var ang0 := float(spec["ang0"])
		var ang1 := float(spec["ang1"])
		var ang_segs := 64 if inner else 28
		var rad_segs := 28 if inner else 20
		var ctr := Vector2(-0.5, -0.5)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		for ri in range(rad_segs + 1):
			var u := float(ri) / float(rad_segs)
			for ai in range(ang_segs + 1):
				var v := float(ai) / float(ang_segs)
				var ang := lerpf(ang0, ang1, v)
				var dir := Vector2(cos(ang), sin(ang))
				var sq_inv := 1.0 / maxf(absf(dir.x), absf(dir.y))
				var r_in := (254.6 * sq_inv) if inner else DesertMath.HUB_RING_SPLIT_R
				var r_out := DesertMath.HUB_RING_SPLIT_R if inner else DesertMath.OUTER_HORIZON_R
				var r := lerpf(r_in, r_out, pow(u, 1.35) if not inner else u)
				var wx := (ctr.x if inner else 0.0) + dir.x * r
				var wz := (ctr.y if inner else 0.0) + dir.y * r
				var d := DesertMath.sample_desert_data(wx, wz)
				var h := float(d["h"]) + (0.04 if (inner and ri == 0) else 0.0)
				st.set_uv(Vector2(wx * 0.062, wz * 0.062))
				st.set_uv2(Vector2(float(d["basalt"]), float(d["salt_glass"])))
				st.set_color(d["col"] as Color)
				st.add_vertex(Vector3(wx, h, wz))

		var stride := ang_segs + 1
		for ri in range(rad_segs):
			for ai in range(ang_segs):
				var i00 := ri * stride + ai
				var i01 := (ri + 1) * stride + ai
				var i10 := i00 + 1
				var i11 := i01 + 1
				st.add_index(i00); st.add_index(i01); st.add_index(i10)
				st.add_index(i01); st.add_index(i11); st.add_index(i10)

		st.generate_normals()
		var mesh := st.commit()
		if mesh and mesh.get_surface_count() > 0:
			mesh.surface_set_material(0, _terrain_mat)
		var mi := MeshInstance3D.new()
		mi.name = "Horizon_%s" % hid.to_upper()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h_root.add_child(mi)
		_horizon_sectors[hid] = mi


func _build_pass_arches_and_roads() -> void:
	var root := Node3D.new(); root.name = "DesertPassesAndRoads"; add_child(root)
	var stone_mat := DesertHubBase._make_matte("travertine", Color(0.84, 0.72, 0.54), Vector3(2.0, 2.0, 1.0), 0.92)
	var wood_mat := DesertHubBase._make_matte("wood_planks_dirt", Color(0.72, 0.58, 0.42), Vector3(2.0, 2.0, 1.0), 0.90)

	# 4 monumental valley gate arches marking open desert exits beneath race_track.gd
	for p: Dictionary in DesertMath.PASSES:
		var is_z := str(p["axis"]) == "z"
		var pid := str(p["id"])
		var s_mid := lerpf(float(p["start"]), float(p["end"]), 0.78)
		var cx := float(p["coord"]) if is_z else s_mid
		var cz := s_mid if is_z else float(p["coord"])
		var gy := DesertMath.sample_desert_height(cx, cz)
		var gate := Node3D.new(); gate.name = "ValleyGate_%s" % pid.to_upper()
		gate.position = Vector3(cx, gy, cz)
		gate.rotation.y = 0.0 if is_z else PI * 0.5
		root.add_child(gate)

		for sx: float in [-11.5, 11.5]:
			var pil := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(3.2, 17.0, 3.2)
			pil.mesh = bm; pil.material_override = stone_mat; pil.position = Vector3(sx, 5.0, 0.0); gate.add_child(pil)
			var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0; sb.position = Vector3(sx, 5.0, 0.0)
			var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(3.2, 17.0, 3.2); cs.shape = bx; sb.add_child(cs); gate.add_child(sb)
		var lintel := MeshInstance3D.new(); var lm := BoxMesh.new(); lm.size = Vector3(26.5, 2.4, 3.4)
		lintel.mesh = lm; lintel.material_override = stone_mat; lintel.position = Vector3(0.0, 14.2, 0.0); gate.add_child(lintel)
		# Solid stone threshold slab bridging Terrain3D (+/-255m) <-> Desert sector seam under every ValleyGate
		var thresh := MeshInstance3D.new(); var tm := BoxMesh.new(); tm.size = Vector3(26.4, 1.2, 22.0)
		thresh.mesh = tm; thresh.material_override = stone_mat; thresh.position = Vector3(0.0, -0.52, 0.0); gate.add_child(thresh)
		var t_sb := StaticBody3D.new(); t_sb.collision_layer = 1; t_sb.collision_mask = 0; t_sb.position = Vector3(0.0, -0.52, 0.0)
		var t_cs := CollisionShape3D.new(); var t_bx := BoxShape3D.new(); t_bx.size = Vector3(26.4, 1.2, 22.0); t_cs.shape = t_bx; t_sb.add_child(t_cs); gate.add_child(t_sb)

		var spec: Dictionary = DesertMath.HUB_SPECS[str(p["hub"])]
		var lbl := Label3D.new()
		lbl.text = "▲ %s ▲" % ConfigManager.t(str(spec["name_key"]), str(spec["name_fb"]))
		lbl.font_size = 42; lbl.pixel_size = 0.032; lbl.outline_size = 8
		lbl.modulate = (spec["accent"] as Color).lightened(0.35)
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = Vector3(0.0, 18.8, 0.0)
		lbl.visibility_range_end = 260.0
		gate.add_child(lbl)

		# Buggy summon post right beside every Valley exit gate (so players can grab a buggy immediately!)
		var post := Node3D.new(); post.name = "GateBuggyPost_%s" % pid.to_upper()
		post.position = Vector3(8.2, 0.0, 0.0); gate.add_child(post)
		var p_steel := DesertHubBase._make_matte("steel_brushed", Color(0.62, 0.64, 0.68), Vector3.ONE, 0.48)
		var p_gold := DesertHubBase._make_gold()
		var pm1 := MeshInstance3D.new(); var pbm1 := BoxMesh.new(); pbm1.size = Vector3(0.45, 2.6, 0.45)
		pm1.mesh = pbm1; pm1.material_override = p_steel; pm1.position = Vector3(0.0, 0.5, 0.0); post.add_child(pm1)
		var pm2 := MeshInstance3D.new(); var pbm2 := BoxMesh.new(); pbm2.size = Vector3(1.1, 0.55, 0.16)
		pm2.mesh = pbm2; pm2.material_override = p_gold; pm2.position = Vector3(0.0, 1.85, 0.0); post.add_child(pm2)
		var psb := StaticBody3D.new(); psb.collision_layer = 2; psb.collision_mask = 0; psb.position = Vector3(0.0, 1.1, 0.0)
		var pcs := CollisionShape3D.new(); var pbx := BoxShape3D.new(); pbx.size = Vector3(1.8, 2.4, 1.8); pcs.shape = pbx; psb.add_child(pcs)
		psb.set_meta("interact_id", "desert_summon_buggy_gate_%s" % pid)
		psb.set_meta("interact_title", ConfigManager.t("d_summon_buggy"))
		post.add_child(psb)
		var ps_col := StaticBody3D.new(); ps_col.collision_layer = 1; ps_col.collision_mask = 0; ps_col.position = Vector3(0.0, 0.8, 0.0)
		var ps_cs := CollisionShape3D.new(); var ps_bx := BoxShape3D.new(); ps_bx.size = Vector3(0.58, 2.8, 0.58); ps_cs.shape = ps_bx; ps_col.add_child(ps_cs); post.add_child(ps_col)

	# Batched Caravan Ring (r=640) + Coastal Ring (r=1680) + 4 Radial road cairns (1 single MultiMesh!)
	var tfs: Array[Transform3D] = []
	for i in range(48):
		var a := float(i) * TAU / 48.0
		var px := cos(a) * 610.0; var pz := sin(a) * 610.0
		var py := DesertMath.sample_desert_height(px, pz)
		if py > DesertMath.OCEAN_Y + 1.0:
			tfs.append(Transform3D(Basis.from_euler(Vector3(0.0, a, 0.0)), Vector3(px, py + 1.6, pz)))
	for i in range(64):
		var a := float(i) * TAU / 64.0
		var dir := Vector2(cos(a), sin(a))
		var cr := DesertMath.coast_radius(dir) - 210.0
		var px := dir.x * cr; var pz := dir.y * cr
		var py := DesertMath.sample_desert_height(px, pz)
		if py > DesertMath.OCEAN_Y + 0.8:
			tfs.append(Transform3D(Basis.from_euler(Vector3(0.0, a, 0.0)), Vector3(px, py + 1.6, pz)))
	for rad_a: float in [0.0, PI * 0.5, PI, PI * 1.5]:
		for k in range(10):
			var rr := 310.0 + float(k) * 75.0
			var px := cos(rad_a) * rr; var pz := sin(rad_a) * rr
			var py := DesertMath.sample_desert_height(px, pz)
			if py > DesertMath.OCEAN_Y + 1.0:
				tfs.append(Transform3D(Basis.IDENTITY, Vector3(px, py + 1.6, pz)))

	if not tfs.is_empty():
		var post_m := CylinderMesh.new(); post_m.top_radius = 0.22; post_m.bottom_radius = 0.34; post_m.height = 3.2; post_m.radial_segments = 6; post_m.rings = 1
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = post_m; mm.instance_count = tfs.size()
		for i in range(tfs.size()):
			mm.set_instance_transform(i, tfs[i])
		var mmi := MultiMeshInstance3D.new(); mmi.name = "DesertRoadCairns"; mmi.multimesh = mm
		mmi.material_override = wood_mat; mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)
		var cairn_sb := StaticBody3D.new(); cairn_sb.name = "DesertRoadCairnCols"; cairn_sb.collision_layer = 1; cairn_sb.collision_mask = 0
		var c_sh := CylinderShape3D.new(); c_sh.radius = 0.36; c_sh.height = 3.2
		for tf: Transform3D in tfs:
			var c_cs := CollisionShape3D.new(); c_cs.shape = c_sh; c_cs.position = tf.origin; cairn_sb.add_child(c_cs)
		root.add_child(cairn_sb)

	# 4 Bedouin Caravan Waystations along the Caravan Ring (NE/SE/SW/NW diagonals at r=610m!)
	var cloth_cols := [Color(0.84, 0.30, 0.22), Color(0.18, 0.56, 0.62), Color(0.88, 0.62, 0.18), Color(0.46, 0.26, 0.58)]
	var way_root := Node3D.new(); way_root.name = "CaravanWaystations"; root.add_child(way_root)
	var b_wood := DesertHubBase._make_matte("oak_wood", Color(0.48, 0.34, 0.20), Vector3.ONE, 0.90)
	var b_water := StandardMaterial3D.new(); b_water.albedo_color = Color(0.18, 0.66, 0.78); b_water.roughness = 0.12
	for wi in range(4):
		var wa := float(wi) * PI * 0.5 + PI * 0.25
		var wx := cos(wa) * 610.0; var wz := sin(wa) * 610.0
		var wy := DesertMath.sample_desert_height(wx, wz)
		if wy < DesertMath.OCEAN_Y + 2.0: continue
		var camp := Node3D.new(); camp.position = Vector3(wx, wy, wz); camp.rotation.y = -wa; way_root.add_child(camp)
		var helper := DesertHubBase.new()
		# Trim sandstone rug plinth tucked cleanly beneath tent (no overhanging cliff slab!), props grounded individually
		helper._add_mesh_part(camp, DesertHubBase._box_mesh(Vector3(7.6, 3.6, 5.6)), stone_mat, Vector3(0.0, -1.78, 0.0))
		helper._add_static_box_col(camp, Vector3(0.0, -1.78, 0.0), Vector3(7.6, 3.6, 5.6))
		helper._add_bedouin_tent(camp, Vector3.ZERO, 0.0, cloth_cols[wi])
		var g_rel := func(lx: float, lz: float) -> Vector3:
			var wp := camp.to_global(Vector3(lx, 0.0, lz))
			return Vector3(lx, DesertMath.sample_desert_height(wp.x, wp.z) - wy, lz)
		helper._add_campfire(camp, g_rel.call(0.0, 5.2))
		helper._add_barrel(camp, g_rel.call(-4.2, 2.0), b_wood)
		helper._add_crate(camp, g_rel.call(4.2, 2.0), 1.0, b_wood, 18.0)
		var tr_p: Vector3 = g_rel.call(-5.2, -1.5)
		helper._add_mesh_part(camp, DesertHubBase._box_mesh(Vector3(3.2, 1.0, 1.0)), b_wood, tr_p + Vector3(0, 0.2, 0))
		helper._add_mesh_part(camp, DesertHubBase._box_mesh(Vector3(2.8, 0.12, 0.76)), b_water, tr_p + Vector3(0, 0.68, 0))
		var rl_p: Vector3 = g_rel.call(5.0, -1.5)
		helper._add_mesh_part(camp, DesertHubBase._box_mesh(Vector3(4.0, 0.16, 0.16)), b_wood, rl_p + Vector3(0, 1.35, 0))
		for px: float in [3.2, 6.8]:
			var pp_r: Vector3 = g_rel.call(px, -1.5)
			helper._add_mesh_part(camp, DesertHubBase._cyl_mesh(0.08, 0.10, 2.2, 6), b_wood, pp_r + Vector3(0, 0.4, 0))
		helper.free()

	# 4 Ancient Weathered Sandstone Ruin Arches framing radial roads (r=445m)
	for ai in range(4):
		var ra := float(ai) * PI * 0.5 + 0.06
		var ax := cos(ra) * 445.0; var az := sin(ra) * 445.0
		if DesertMath.is_near_pass(ax, az, 16.0): continue
		var ay := DesertMath.sample_desert_height(ax, az)
		if ay < DesertMath.OCEAN_Y + 2.0: continue
		var ar := Node3D.new(); ar.position = Vector3(ax, ay, az); ar.rotation.y = -ra + PI * 0.5; way_root.add_child(ar)
		for sx: float in [-7.5, 7.5]:
			var base_m := MeshInstance3D.new(); base_m.mesh = DesertHubBase._box_mesh(Vector3(3.4, 2.2, 3.4))
			base_m.material_override = stone_mat; base_m.position = Vector3(sx, 0.1, 0.0); ar.add_child(base_m)
			var pm := MeshInstance3D.new(); pm.mesh = DesertHubBase._box_mesh(Vector3(2.4, 9.2, 2.4))
			pm.material_override = stone_mat; pm.position = Vector3(sx, 4.1, 0.0); ar.add_child(pm)
			var cap_m := MeshInstance3D.new(); cap_m.mesh = DesertHubBase._box_mesh(Vector3(3.2, 0.85, 3.2))
			cap_m.material_override = stone_mat; cap_m.position = Vector3(sx, 8.2, 0.0); ar.add_child(cap_m)
			var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0; sb.position = Vector3(sx, 4.1, 0.0)
			var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(2.6, 9.2, 2.6); cs.shape = bx; sb.add_child(cs); ar.add_child(sb)
		var tilt_z := -2.5 if ai % 2 == 0 else 2.2
		var ln := MeshInstance3D.new(); ln.mesh = DesertHubBase._box_mesh(Vector3(17.8, 1.8, 2.6))
		ln.material_override = stone_mat; ln.position = Vector3(0.0, 9.4, 0.0); ln.rotation_degrees = Vector3(0, 0, tilt_z); ar.add_child(ln)
		var crn := MeshInstance3D.new(); crn.mesh = DesertHubBase._box_mesh(Vector3(18.6, 0.65, 3.3))
		crn.material_override = stone_mat; crn.position = Vector3(0.0, 10.5, 0.0); crn.rotation_degrees = Vector3(0, 0, tilt_z); ar.add_child(crn)
		# Fallen column drum beside pier
		var dr := MeshInstance3D.new(); dr.mesh = DesertHubBase._cyl_mesh(0.95, 0.98, 2.2, 10)
		dr.material_override = stone_mat; dr.position = Vector3(11.2, 0.72, 1.4); dr.rotation_degrees = Vector3(78, 24, 14); ar.add_child(dr)
	DesertHubBase.batch_static_meshes(way_root)


func _build_geoglyphs() -> void:
	# 8 distant ground glyphs readable through binoculars (2x-14x) from Valley Mansard & high dunes
	var g_root := Node3D.new(); g_root.name = "DesertGeoglyphs"; add_child(g_root)
	for hid: String in DesertMath.HUB_IDS:
		var spec: Dictionary = DesertMath.HUB_SPECS[hid]
		var gp: Vector3 = spec["geoglyph_pos"]
		var gy := DesertMath.sample_desert_height(gp.x, gp.z)
		var lbl := Label3D.new()
		lbl.text = str(spec["geoglyph_sym"])
		lbl.font_size = 180; lbl.pixel_size = 0.14; lbl.outline_size = 12
		lbl.modulate = (spec["accent"] as Color).lightened(0.25)
		lbl.position = Vector3(gp.x, gy + 0.65, gp.z)
		lbl.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		g_root.add_child(lbl)


func _build_golden_atoll() -> void:
	# 9th Secret Final Location: Golden Atoll in the ocean off SE Lighthouse
	_atoll_root = Node3D.new(); _atoll_root.name = "GoldenAtoll"
	var ac := DesertMath.ATOLL_CENTER
	_atoll_root.position = Vector3(ac.x, DesertMath.ATOLL_Y, ac.y)
	add_child(_atoll_root)

	var marble := PbrMat.make_shared("marble_01", Color(0.98, 0.94, 0.84), Vector3(3.0, 3.0, 1.0), 0.32, 0.08)
	var gold := PbrMat.make_shared("gold_polished", Color(1.0, 0.86, 0.34), Vector3.ONE, 0.20, 0.95)
	var floor_mi := MeshInstance3D.new(); var fc := CylinderMesh.new(); fc.top_radius = 22.0; fc.bottom_radius = 26.0; fc.height = 1.6; fc.radial_segments = 24; fc.rings = 1
	floor_mi.mesh = fc; floor_mi.material_override = marble; floor_mi.position = Vector3(0.0, 0.4, 0.0); _atoll_root.add_child(floor_mi)
	var f_sb := StaticBody3D.new(); f_sb.collision_layer = 1; f_sb.collision_mask = 0
	var f_cs := CollisionShape3D.new(); var f_cy := CylinderShape3D.new(); f_cy.radius = 22.5; f_cy.height = 1.6; f_cs.shape = f_cy; f_cs.position = Vector3(0.0, 0.4, 0.0); f_sb.add_child(f_cs); _atoll_root.add_child(f_sb)

	for i in range(8):
		var a := float(i) * TAU / 8.0
		var col := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.7; cm.bottom_radius = 0.9; cm.height = 11.0; cm.radial_segments = 10; cm.rings = 1
		col.mesh = cm; col.material_override = marble; col.position = Vector3(cos(a) * 16.0, 6.2, sin(a) * 16.0); _atoll_root.add_child(col)
		if i % 2 == 0:
			var bz := MeshInstance3D.new(); var bzm := CylinderMesh.new(); bzm.top_radius = 0.75; bzm.bottom_radius = 0.45; bzm.height = 1.6; bzm.radial_segments = 8
			bz.mesh = bzm; bz.material_override = gold; bz.position = Vector3(cos(a) * 11.5, 2.0, sin(a) * 11.5); _atoll_root.add_child(bz)
			var fl := MeshInstance3D.new(); var flm := SphereMesh.new(); flm.radius = 0.55; flm.height = 1.1
			var fm := StandardMaterial3D.new(); fm.albedo_color = Color(1.0, 0.72, 0.18); fm.emission_enabled = true; fm.emission = Color(1.0, 0.58, 0.12); fm.emission_energy_multiplier = 3.2
			fl.mesh = flm; fl.material_override = fm; fl.position = Vector3(cos(a) * 11.5, 3.2, sin(a) * 11.5); _atoll_root.add_child(fl)
	# Entablature ring uniting the 8 columns + ribbed golden dome + stepped treasure altar
	var ring_ent := MeshInstance3D.new(); var tm := TorusMesh.new(); tm.inner_radius = 15.1; tm.outer_radius = 17.0; tm.rings = 24; tm.ring_segments = 8
	ring_ent.mesh = tm; ring_ent.material_override = marble; ring_ent.position = Vector3(0.0, 11.8, 0.0); _atoll_root.add_child(ring_ent)
	var dome := MeshInstance3D.new(); var dm_m := SphereMesh.new(); dm_m.radius = 16.0; dm_m.height = 12.0; dm_m.is_hemisphere = true; dm_m.radial_segments = 20; dm_m.rings = 8
	var d_mat := PbrMat.make_shared("gold_polished", Color(1.0, 0.84, 0.30), Vector3.ONE, 0.24, 0.90); d_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dome.mesh = dm_m; dome.material_override = d_mat; dome.position = Vector3(0.0, 12.0, 0.0); _atoll_root.add_child(dome)
	var dais := MeshInstance3D.new(); var dc := CylinderMesh.new(); dc.top_radius = 4.6; dc.bottom_radius = 5.4; dc.height = 0.85; dc.radial_segments = 16
	dais.mesh = dc; dais.material_override = marble; dais.position = Vector3(0.0, 1.5, 0.0); _atoll_root.add_child(dais)
	var crown_chest := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(2.8, 1.8, 1.8)
	crown_chest.mesh = bm; crown_chest.material_override = gold; crown_chest.position = Vector3(0.0, 2.8, 0.0); _atoll_root.add_child(crown_chest)
	var cb := StaticBody3D.new(); cb.collision_layer = 2; cb.collision_mask = 0; cb.position = Vector3(0.0, 2.2, 0.0)
	var ccs := CollisionShape3D.new(); var cbx := BoxShape3D.new(); cbx.size = Vector3(3.4, 2.6, 2.6); ccs.shape = cbx; cb.add_child(ccs)
	cb.set_meta("interact_id", "desert_atoll_crown")
	cb.set_meta("interact_title", ConfigManager.t("d_crown_chest"))
	_atoll_root.add_child(cb)

	# Crystal bridge linking SE Lighthouse headland (1630, 1420) -> Golden Atoll (1840, 1620)
	_atoll_bridge = Node3D.new(); _atoll_bridge.name = "AtollCrystalBridge"; _atoll_bridge.visible = false
	add_child(_atoll_bridge)
	var p0 := Vector3(1635.0, 4.0, 1445.0)
	var p1 := Vector3(ac.x - 16.0, DesertMath.ATOLL_Y + 0.8, ac.y - 16.0)
	var br_dir := p1 - p0
	var br_len := br_dir.length()
	var br_mat := PbrMat.make_shared("crystal_gem", Color(0.45, 0.94, 1.0, 0.85), Vector3(2.0, 18.0, 1.0), 0.12, 0.25)
	var br_mi := MeshInstance3D.new(); var brm := BoxMesh.new(); brm.size = Vector3(6.5, 0.65, br_len)
	br_mi.mesh = brm; br_mi.material_override = br_mat; _atoll_bridge.add_child(br_mi)
	var br_sb := StaticBody3D.new(); br_sb.collision_layer = 0; br_sb.collision_mask = 0
	var br_cs := CollisionShape3D.new(); var br_bx := BoxShape3D.new(); br_bx.size = Vector3(6.5, 0.65, br_len); br_cs.shape = br_bx; br_sb.add_child(br_cs); _atoll_bridge.add_child(br_sb)
	var br_pos := (p0 + p1) * 0.5
	var br_yaw := atan2(br_dir.x, br_dir.z)
	br_mi.position = br_pos; br_mi.rotation.y = br_yaw
	br_sb.position = br_pos; br_sb.rotation.y = br_yaw
	_atoll_bridge.set_meta("col_body", br_sb)

	# 8 celebratory sky beams visible once unlocked
	for i in range(8):
		var hid := DesertMath.HUB_IDS[i]
		var sp: Dictionary = DesertMath.HUB_SPECS[hid]
		var b_sm := ShaderMaterial.new(); b_sm.shader = BEAM_SHADER
		b_sm.set_shader_parameter("beam_color", sp["accent"])
		b_sm.set_shader_parameter("intensity", 0.42)
		var b_mi := MeshInstance3D.new(); var bcm := CylinderMesh.new(); bcm.bottom_radius = 1.4; bcm.top_radius = 6.5; bcm.height = 180.0; bcm.radial_segments = 10; bcm.cap_top = false; bcm.cap_bottom = false
		b_mi.mesh = bcm; b_mi.material_override = b_sm; b_mi.position = Vector3(cos(float(i) * TAU / 8.0) * 16.0, 100.0, sin(float(i) * TAU / 8.0) * 16.0)
		b_mi.visible = false; _atoll_root.add_child(b_mi); _atoll_beams.append(b_mi)
	DesertHubBase.batch_static_meshes(_atoll_root, _atoll_beams)


func _sync_atoll_unlock() -> void:
	var count := get_seals_count()
	var unlocked := count >= 8
	if is_instance_valid(_atoll_bridge) and _atoll_bridge.visible != unlocked:
		_atoll_bridge.visible = unlocked
		var sb := _atoll_bridge.get_meta("col_body", null) as StaticBody3D
		if sb:
			sb.collision_layer = 1 if unlocked else 0
	for bm: MeshInstance3D in _atoll_beams:
		if is_instance_valid(bm):
			bm.visible = unlocked


func get_seals_count() -> int:
	var n := 0
	for hid: String in _hubs.keys():
		if (_hubs[hid] as DesertHubBase).is_seal_claimed():
			n += 1
	return n


func _build_vehicles() -> void:
	_buggy = DesertBuggy.new()
	_buggy.setup(_height_fn)
	add_child(_buggy)
	_buggy.summon_to(Vector3(42.0, 14.0, 268.0), PI)

	_horse = DesertHorse.new()
	_horse.setup(_height_fn)
	add_child(_horse)
	_horse.summon_to(Vector3(178.0, 12.2, 20.0), -PI * 0.5)


func is_desert_night_or_storm() -> bool:
	if _sandstorm_k >= 0.28:
		return true
	var p := get_parent()
	if p and p.get("weather") and p.weather.has_method("get_sun_y"):
		if float(p.weather.get_sun_y()) < 0.05:
			return true
	return false


func _build_hubs() -> void:
	for hid: String in DesertMath.HUB_IDS:
		var spath := str(HUB_SCRIPT_PATHS.get(hid, ""))
		if spath == "" or not ResourceLoader.exists(spath):
			continue
		var scr := load(spath) as Script
		if scr == null:
			continue
		var hub := scr.new() as DesertHubBase
		hub.setup(DesertMath.HUB_SPECS[hid], self, _terrain_mat)
		hub.hub_event.connect(_on_hub_event)
		add_child(hub)
		_hubs[hid] = hub


func _prewarm_shaders() -> void:
	# Tiny 1-frame hidden quad compiles desert shaders at boot so first hub entry never hitches
	if DisplayServer.get_name() == "headless":
		_prewarm_done = true
		return
	_prewarm_node = Node3D.new()
	_prewarm_node.name = "DesertShaderPrewarm"
	var qm := QuadMesh.new(); qm.size = Vector2(0.01, 0.01)
	var m1 := MeshInstance3D.new(); m1.mesh = qm; m1.material_override = _terrain_mat; m1.position = Vector3(0.0, 6.2, -3.5)
	_prewarm_node.add_child(m1)
	add_child(_prewarm_node)
	get_tree().create_timer(0.35).timeout.connect(func():
		if is_instance_valid(_prewarm_node):
			_prewarm_node.queue_free()
			_prewarm_node = null
		_prewarm_done = true
	)


func _on_hub_event(_hid: String, kind: String, data: Dictionary) -> void:
	if kind == "seal":
		var rw := int(data.get("reward", 500))
		chips_awarded.emit(rw)
		_sync_atoll_unlock()
		var cnt := get_seals_count()
		if cnt >= 8:
			toast_requested.emit(ConfigManager.t("toast_atoll_unlocked", "Усі 8 Печаток зібрано! Кришталевий міст до Золотого Атолу відкрито на південному сході!"))
		else:
			toast_requested.emit(ConfigManager.t("toast_seal_claimed", "Печатку Стихії здобуто (%d/8)! +%d фішок!") % [cnt, rw])


func _dist_to_hub_sector(p: Vector2, spec: Dictionary) -> float:
	var r := p.length()
	var ang := fposmod(atan2(p.y, p.x), TAU)
	var inner := bool(spec["inner"])
	var r_min := 255.0 if inner else DesertMath.HUB_RING_SPLIT_R
	var r_max := DesertMath.HUB_RING_SPLIT_R if inner else 2600.0
	var dr := 0.0 if (r >= r_min and r <= r_max) else (r_min - r if r < r_min else r - r_max)
	var a0 := fposmod(float(spec["ang0"]), TAU)
	var a1 := fposmod(float(spec["ang1"]), TAU)
	var in_ang := false
	if a0 <= a1:
		in_ang = ang >= a0 and ang <= a1
	else:
		in_ang = ang >= a0 or ang <= a1
	if in_ang:
		return dr
	var d_a := minf(absf(wrapf(ang - a0, -PI, PI)), absf(wrapf(ang - a1, -PI, PI)))
	var r_clamp := clampf(r, r_min, r_max)
	var d_arc := d_a * r_clamp
	return sqrt(dr * dr + d_arc * d_arc)


func _exit_tree() -> void:
	DesertHubBase.DesertLifeRef.clear_cache()


func _process(delta: float) -> void:
	if _frozen:
		return
	_gust_t += delta
	var focus: Node3D = _buggy if (_buggy and _buggy.active) else (_horse if (_horse and _horse.active) else _player)
	if focus == null:
		return
	var fp := focus.global_position
	if is_instance_valid(_wind_dust_fx):
		_wind_dust_fx.global_position = Vector3(fp.x - 10.0, fp.y + 1.5, fp.z - 2.0)
	if is_instance_valid(_storm_veil_fx):
		_storm_veil_fx.global_position = Vector3(fp.x - 14.0, fp.y + 4.8, fp.z - 3.0)
	if fp.y >= PlayerController.ASTEROID_MIN_Y or fp.y < -6.0:
		return

	if delta > 0.001 and _prev_focus_pos != Vector3.ZERO:
		_focus_vel = _focus_vel.lerp((fp - _prev_focus_pos) / delta, clampf(delta * 5.0, 0.0, 1.0))
	_prev_focus_pos = fp

	# Step incremental build queue inside strict per-frame budget
	if not _building_queue.is_empty():
		var next_id := _building_queue[0]
		var nh := _hubs.get(next_id, null) as DesertHubBase
		if nh == null or nh.step_build(BUILD_BUDGET_MS):
			_building_queue.pop_front()
			if nh and nh.is_built() and nh.is_hub_active():
				_set_horizon_sector_vis(next_id, false)

	_tick_accum -= delta
	if _tick_accum > 0.0:
		return
	_tick_accum = 0.25
	update_streaming(fp, false)


func update_streaming(fp: Vector3, force_sync_current: bool = false) -> void:
	var p2 := Vector2(fp.x, fp.z)
	var r := p2.length()
	var look_v := Vector2(_focus_vel.x, _focus_vel.z).limit_length(85.0) * 1.4
	var p_look := p2 + look_v

	# Force instant hub readiness when descending below Y=260m from comets over desert
	var under_id := DesertMath.hub_id_at(fp.x, fp.z) if r >= 245.0 else ""
	if (force_sync_current or (r >= 256.0 and fp.y < 260.0)) and under_id != "" and _hubs.has(under_id):
		var uh := _hubs[under_id] as DesertHubBase
		if not uh.is_built():
			uh.finish_build_sync()
		if not uh.is_hub_active():
			uh.set_hub_active(true)
			_set_horizon_sector_vis(under_id, false)

	if r >= 256.0 and under_id != _last_hub_id:
		_last_hub_id = under_id
		if DesertMath.HUB_SPECS.has(under_id):
			var sp: Dictionary = DesertMath.HUB_SPECS[under_id]
			if _quests and under_id in ["s", "e", "n", "se"]:
				_quests.record_step("desert_explorer", "biome_%s" % under_id)
			desert_hub_changed.emit(under_id, ConfigManager.t(str(sp["name_key"]), str(sp["name_fb"])))
	elif r < 238.0 and _last_hub_id != "":
		_last_hub_id = ""

	# Rank all hubs by closest distance (with lookahead for loading fast vehicles!)
	var want_load: Array[Dictionary] = []
	for hid: String in _hubs.keys():
		var h := _hubs[hid] as DesertHubBase
		var d_cur := _dist_to_hub_sector(p2, h.spec)
		var d_look := _dist_to_hub_sector(p_look, h.spec)
		var d_load := minf(d_cur, d_look)
		if d_load <= LOAD_MARGIN and r >= 150.0:
			want_load.append({"id": hid, "d": d_load})
		elif h.is_hub_active() and (d_cur >= UNLOAD_MARGIN or (r < 120.0 and fp.y > 40.0)):
			h.set_hub_active(false)
			_set_horizon_sector_vis(hid, true)
			_active_order.erase(hid)

	want_load.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d"]) < float(b["d"]))
	var keep_n := mini(MAX_ACTIVE_HUBS, want_load.size())
	var closest_active_id := str(want_load[0]["id"]) if keep_n > 0 else ""
	for i in range(keep_n):
		var hid := str(want_load[i]["id"])
		var h := _hubs[hid] as DesertHubBase
		if h.is_built():
			if not h.is_hub_active():
				h.set_hub_active(true)
				_set_horizon_sector_vis(hid, false)
		elif not (hid in _building_queue):
			h.start_build()
			_building_queue.append(hid)
		if not (hid in _active_order):
			_active_order.append(hid)
	for hid: String in _hubs.keys():
		var h := _hubs[hid] as DesertHubBase
		h.set_probe_visible(hid == closest_active_id and h.is_hub_active() and not _ug_desert)


func _set_horizon_sector_vis(hid: String, vis: bool) -> void:
	if _horizon_sectors.has(hid):
		var mi := _horizon_sectors[hid] as MeshInstance3D
		if is_instance_valid(mi):
			mi.visible = vis


func is_player_indoors(p: Vector3) -> bool:
	for hid: String in _hubs.keys():
		var h := _hubs[hid] as DesertHubBase
		if h.is_hub_active() and h.is_player_indoors(p):
			return true
	return false


func is_player_underground_desert(p: Vector3) -> bool:
	# Sub-terrain desert chambers whose roof lies below DesertMath surface height
	var in_tomb := p.x >= 728.0 and p.x <= 824.0 and absf(p.z) <= 14.5 and p.y >= 7.0 and p.y <= 21.0
	var in_grotto_n := absf(p.x) <= 22.0 and absf(p.z + 760.0) <= 16.0 and p.y >= 9.0 and p.y <= 23.0
	var in_bunker := absf(p.x + 920.0) <= 23.5 and absf(p.z - 35.0) <= 11.5 and p.y >= 6.0 and p.y <= 16.5
	var in_grotto_sw := absf(p.x + 1590.0) <= 19.5 and absf(p.z - 1340.0) <= 17.5 and p.y >= 2.0 and p.y <= 15.5
	return in_tomb or in_grotto_n or in_bunker or in_grotto_sw


func teleport_to_hub(hid: String, target_node: Node3D) -> bool:
	if not _hubs.has(hid) or target_node == null:
		return false
	var h := _hubs[hid] as DesertHubBase
	if not h.is_built():
		h.finish_build_sync()
	h.set_hub_active(true)
	_set_horizon_sector_vis(hid, false)
	var bp: Vector3 = h.spec["beacon"]
	target_node.global_position = bp + Vector3(0.0, 0.3, 4.6)
	if "velocity" in target_node:
		target_node.set("velocity", Vector3.ZERO)
	update_streaming(target_node.global_position, true)
	return true


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	if prop_id == "desert_atoll_crown":
		if get_seals_count() < 8:
			return {"toast": ConfigManager.t("toast_atoll_locked", "Потрібно зібрати всі 8 Печаток Стихій (%d/8).") % get_seals_count()}
		if _atoll_claimed:
			return {"toast": ConfigManager.t("toast_atoll_done", "Скриню Корони Пустелі вже відкрито!")}
		_atoll_claimed = true
		if quests:
			quests.record_step("desert_crown", "atoll_crown")
		AudioSfx.play_fanfare()
		return {"chips": 2000, "toast": ConfigManager.t("toast_atoll_claimed", "КОРОНА ПУСТЕЛІ! +2000 фішок!")}
	if prop_id.begins_with("desert_summon_buggy_") and _buggy and player:
		var fwd := -player.global_transform.basis.z
		var sp := player.global_position + Vector3(3.2, 0.0, 2.2)
		# Keep summoned buggy just outside central Valley so player never spawns inside blocked box
		if maxf(absf(sp.x), absf(sp.z)) < 254.0:
			var d2 := Vector2(sp.x, sp.z)
			if d2.length_squared() < 1.0:
				d2 = Vector2(0.0, 1.0)
			if absf(d2.x) > absf(d2.y):
				sp.x = signf(d2.x) * 260.0
			else:
				sp.z = signf(d2.y) * 260.0
		_buggy.summon_to(sp, atan2(-fwd.x, -fwd.z))
		AudioSfx.play_powerup()
		return {"toast": ConfigManager.t("toast_buggy_summoned", "Пустельний Багі подано поруч!")}
	for hid: String in _hubs.keys():
		var h := _hubs[hid] as DesertHubBase
		if h.is_hub_active():
			var res := h.handle_interact(prop_id, player, quests)
			if not res.is_empty():
				if int(res.get("chips", 0)) > 0:
					chips_awarded.emit(int(res["chips"]))
				if str(res.get("toast", "")) != "":
					toast_requested.emit(str(res["toast"]))
				if bool(res.get("enter_asteroid", false)):
					enter_asteroid_requested.emit()
				return res
	return {}


func get_save_state() -> Dictionary:
	var h_map: Dictionary = {}
	for hid: String in _hubs.keys():
		h_map[hid] = (_hubs[hid] as DesertHubBase).get_save_state()
	return {
		"hubs": h_map,
		"buggy": _buggy.get_save_state() if _buggy else {},
		"horse": _horse.get_save_state() if _horse else {},
		"atoll_claimed": _atoll_claimed
	}


func apply_save_state(st: Dictionary) -> void:
	_atoll_claimed = bool(st.get("atoll_claimed", false))
	var h_map: Dictionary = st.get("hubs", {}) as Dictionary if st.get("hubs", {}) is Dictionary else {}
	for hid: String in _hubs.keys():
		if h_map.has(hid) and h_map[hid] is Dictionary:
			(_hubs[hid] as DesertHubBase).apply_save_state(h_map[hid] as Dictionary)
	if _buggy and st.has("buggy") and st["buggy"] is Dictionary:
		_buggy.apply_save_state(st["buggy"] as Dictionary)
	if _horse and st.has("horse") and st["horse"] is Dictionary:
		_horse.apply_save_state(st["horse"] as Dictionary)
	_sync_atoll_unlock()
