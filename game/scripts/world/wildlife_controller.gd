class_name WildlifeController
extends Node3D

var _height_fn: Callable
var _water_level: float = 1.6
var _player: Node3D

var _ground_animals: Array[Dictionary] = []
var _water_birds: Array[Dictionary] = []
var _fish: Array[Dictionary] = []
var _flying_birds: Array[Dictionary] = []
var _bird_sound_t: float = 2.4
var _duck_sound_t: float = 4.5
var _rustle_cd: float = 0.0
var _frame_tick: int = 0
var _initial_save_st: Dictionary = {}
var _fixed_mesh_cache: Dictionary = {}
var _coat_tex_cache: Dictionary = {}


func setup(height_fn: Callable, water_level: float, player: Node3D) -> void:
	_height_fn = height_fn
	_water_level = water_level
	_player = player
	_spawn_foxes()
	_spawn_horses()
	_spawn_stags()
	_spawn_waterbirds()
	_spawn_fish()
	_spawn_flying_birds()
	apply_graphics_lod()
	if not ConfigManager.graphics_changed.is_connected(apply_graphics_lod):
		ConfigManager.graphics_changed.connect(apply_graphics_lod)
	_initial_save_st = get_save_state()


func _exit_tree() -> void:
	if ConfigManager.graphics_changed.is_connected(apply_graphics_lod):
		ConfigManager.graphics_changed.disconnect(apply_graphics_lod)
	_fixed_mesh_cache.clear()
	_coat_tex_cache.clear()


func get_save_state() -> Dictionary:
	var g_arr: Array = []
	for a: Dictionary in _ground_animals:
		var n := a["node"] as Node3D
		g_arr.append({
			"pos": n.position if is_instance_valid(n) else Vector3.ZERO,
			"rot_y": n.rotation.y if is_instance_valid(n) else 0.0,
			"dir": a["dir"],
			"pause_t": float(a.get("pause_t", 0.0))
		})
	var w_arr: Array = []
	for wb: Dictionary in _water_birds:
		var n := wb["node"] as Node3D
		w_arr.append({
			"angle": float(wb["angle"]),
			"pos": n.position if is_instance_valid(n) else Vector3.ZERO,
			"rot_y": n.rotation.y if is_instance_valid(n) else 0.0
		})
	var f_arr: Array = []
	for fk: Dictionary in _fish:
		var n := fk["node"] as Node3D
		f_arr.append({
			"pos": n.position if is_instance_valid(n) else Vector3.ZERO,
			"yaw": float(fk["yaw"]),
			"turn_t": float(fk["turn_t"]),
			"turn_bias": float(fk["turn_bias"])
		})
	var b_arr: Array = []
	for fb: Dictionary in _flying_birds:
		var n := fb["node"] as Node3D
		b_arr.append({
			"angle": float(fb["angle"]),
			"pos": n.position if is_instance_valid(n) else Vector3.ZERO,
			"rot_y": n.rotation.y if is_instance_valid(n) else 0.0
		})
	return {"ground": g_arr, "water_birds": w_arr, "fish": f_arr, "flying_birds": b_arr}


func apply_save_state(st: Dictionary) -> void:
	if st.is_empty():
		if not _initial_save_st.is_empty():
			st = _initial_save_st
		else:
			return
	var g_arr: Array = st.get("ground", []) as Array
	for i: int in range(mini(_ground_animals.size(), g_arr.size())):
		var sv: Dictionary = g_arr[i] as Dictionary
		var a: Dictionary = _ground_animals[i]
		var n := a["node"] as Node3D
		if is_instance_valid(n):
			n.position = sv.get("pos", n.position) as Vector3
			n.rotation.y = float(sv.get("rot_y", n.rotation.y))
			n.reset_physics_interpolation()
		a["dir"] = sv.get("dir", a["dir"]) as Vector3
		a["pause_t"] = float(sv.get("pause_t", 0.0))
	var w_arr: Array = st.get("water_birds", []) as Array
	for i: int in range(mini(_water_birds.size(), w_arr.size())):
		var sv: Dictionary = w_arr[i] as Dictionary
		var wb: Dictionary = _water_birds[i]
		wb["angle"] = float(sv.get("angle", wb["angle"]))
		var n := wb["node"] as Node3D
		if is_instance_valid(n):
			n.position = sv.get("pos", n.position) as Vector3
			n.rotation.y = float(sv.get("rot_y", n.rotation.y))
			n.reset_physics_interpolation()
	var f_arr: Array = st.get("fish", []) as Array
	for i: int in range(mini(_fish.size(), f_arr.size())):
		var sv: Dictionary = f_arr[i] as Dictionary
		var fk: Dictionary = _fish[i]
		fk["yaw"] = float(sv.get("yaw", fk["yaw"]))
		fk["turn_t"] = float(sv.get("turn_t", fk["turn_t"]))
		fk["turn_bias"] = float(sv.get("turn_bias", fk["turn_bias"]))
		var n := fk["node"] as Node3D
		if is_instance_valid(n):
			n.position = sv.get("pos", n.position) as Vector3
			n.rotation.y = float(fk["yaw"])
			n.reset_physics_interpolation()
	var b_arr: Array = st.get("flying_birds", []) as Array
	for i: int in range(mini(_flying_birds.size(), b_arr.size())):
		var sv: Dictionary = b_arr[i] as Dictionary
		var fb: Dictionary = _flying_birds[i]
		fb["angle"] = float(sv.get("angle", fb["angle"]))
		var n := fb["node"] as Node3D
		if is_instance_valid(n):
			n.position = sv.get("pos", n.position) as Vector3
			n.rotation.y = float(sv.get("rot_y", n.rotation.y))
			n.reset_physics_interpolation()


func reset_state() -> void:
	apply_save_state(_initial_save_st)


func apply_graphics_lod() -> void:
	var dist_scale := clampf(float(ConfigManager.graphics.get("view_distance", 0.65)), 0.35, 1.50)
	var lod_detail := clampf(float(ConfigManager.graphics.get("lod_detail", 0.55)), 0.25, 1.50)
	var shadows_on := int(ConfigManager.graphics.get("shadows", 1)) >= 2
	var ground_range := 95.0 * dist_scale
	var bird_range := 125.0 * dist_scale
	var fish_range := 28.0 * dist_scale
	_set_group_lod(_ground_animals, ground_range, shadows_on and lod_detail >= 0.55)
	_set_group_lod(_water_birds, ground_range * 0.85, shadows_on and lod_detail >= 0.70)
	_set_group_lod(_flying_birds, bird_range, false)
	_set_group_lod(_fish, fish_range, false)


func _set_group_lod(arr: Array[Dictionary], vis_end: float, cast_shadow: bool) -> void:
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for entry in arr:
		var root: Node3D = entry.get("node") as Node3D
		if root == null or not is_instance_valid(root):
			continue
		var stack: Array[Node] = [root]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n is GeometryInstance3D:
				var gi := n as GeometryInstance3D
				gi.visibility_range_end = vis_end
				gi.visibility_range_end_margin = 6.0
				gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				gi.cast_shadow = mode
			for c in n.get_children():
				stack.append(c)


func _find_dry_spot(rng: RandomNumberGenerator, min_r: float, max_r: float) -> Vector3:
	for _attempt in range(40):
		var a := rng.randf() * TAU
		var r := rng.randf_range(min_r, max_r)
		var x := cos(a) * r
		var z := sin(a) * r
		if absf(x) < 24.0 and absf(z) < 14.0:
			continue
		var y := float(_height_fn.call(x, z))
		if y > _water_level + 0.65:
			return Vector3(x, y, z)
	return Vector3(28.0, float(_height_fn.call(28.0, 28.0)), 28.0)


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_anim_player(c)
		if found:
			return found
	return null


func _play_loop_anim(ap: AnimationPlayer, anim_name: String, speed_scale: float = 1.0) -> void:
	if ap == null or anim_name == "" or not ap.has_animation(anim_name):
		return
	var anim := ap.get_animation(anim_name)
	if anim and anim.loop_mode != Animation.LOOP_LINEAR:
		anim.loop_mode = Animation.LOOP_LINEAR
	ap.speed_scale = speed_scale
	if not ap.is_playing() or ap.current_animation != anim_name:
		ap.play(anim_name)


func _compute_smooth_normals(verts: PackedVector3Array, idx: PackedInt32Array) -> PackedVector3Array:
	var n_v := verts.size()
	var norms := PackedVector3Array()
	norms.resize(n_v)
	norms.fill(Vector3.ZERO)
	for k: int in range(0, idx.size(), 3):
		var i0 := idx[k]
		var i1 := idx[k + 1]
		var i2 := idx[k + 2]
		var fn := (verts[i2] - verts[i0]).cross(verts[i1] - verts[i0])
		norms[i0] += fn
		norms[i1] += fn
		norms[i2] += fn
	for vi: int in range(n_v):
		norms[vi] = norms[vi].normalized() if norms[vi].length_squared() > 1e-10 else Vector3.UP
	return norms


func _ensure_mesh_normals(src: Mesh) -> Mesh:
	var am := src as ArrayMesh
	if am == null:
		return src
	var rid_key := am.get_rid()
	if _fixed_mesh_cache.has(rid_key):
		return _fixed_mesh_cache[rid_key] as Mesh
	var missing_norm := false
	for s: int in range(am.get_surface_count()):
		var arr := am.surface_get_arrays(s)
		if arr[Mesh.ARRAY_NORMAL] == null:
			missing_norm = true
			break
	if not missing_norm:
		_fixed_mesh_cache[rid_key] = am
		return am
	var nm := ArrayMesh.new()
	nm.blend_shape_mode = am.blend_shape_mode
	var bsc := am.get_blend_shape_count()
	for bi: int in range(bsc):
		nm.add_blend_shape(am.get_blend_shape_name(bi))
	for s: int in range(am.get_surface_count()):
		var arr := am.surface_get_arrays(s).duplicate()
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if arr[Mesh.ARRAY_NORMAL] == null:
			arr[Mesh.ARRAY_NORMAL] = _compute_smooth_normals(arr[Mesh.ARRAY_VERTEX] as PackedVector3Array, idx)
		var bs_out: Array[Array] = []
		if bsc > 0:
			for bsa in am.surface_get_blend_shape_arrays(s):
				var db := (bsa as Array).duplicate()
				if db[Mesh.ARRAY_NORMAL] == null:
					db[Mesh.ARRAY_NORMAL] = _compute_smooth_normals(db[Mesh.ARRAY_VERTEX] as PackedVector3Array, idx)
				bs_out.append(db)
		nm.add_surface_from_arrays(am.surface_get_primitive_type(s), arr, bs_out)
		var mat := am.surface_get_material(s)
		if mat:
			nm.surface_set_material(s, mat)
	_fixed_mesh_cache[rid_key] = nm
	return nm


func _get_coat_pbr(is_bird: bool) -> Dictionary:
	var key := "bird_pbr" if is_bird else "fur_pbr"
	if _coat_tex_cache.has(key):
		return _coat_tex_cache[key] as Dictionary
	var folder := "coat_feather" if is_bird else "coat_horse"
	var base := "res://assets/textures/pbr_custom/" + folder
	if ResourceLoader.exists(base + "/diff.png"):
		var res := {
			"diff": load(base + "/diff.png") as Texture2D,
			"nor": load(base + "/nor.png") as Texture2D,
			"rough": load(base + "/rough.png") as Texture2D,
		}
		_coat_tex_cache[key] = res
		return res
	var fallback := _get_coat_texture(is_bird)
	var out := {"diff": fallback, "nor": null, "rough": null}
	_coat_tex_cache[key] = out
	return out


func _get_coat_texture(is_bird: bool) -> Texture2D:
	var key := "bird" if is_bird else "fur"
	if _coat_tex_cache.has(key):
		return _coat_tex_cache[key] as Texture2D
	var sz := 128
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9182 if is_bird else 7351
	for y: int in range(sz):
		var v := float(y) / float(sz)
		for x: int in range(sz):
			var u := float(x) / float(sz)
			var val := 0.0
			if is_bird:
				var scallop := absf(sin((u * 8.0 + float(y / 16) * 0.5) * PI)) * 0.08
				var barb := sin(u * TAU * 18.0 + sin(v * TAU * 8.0) * 1.4) * 0.045 + rng.randf_range(-0.03, 0.03)
				val = clampf(0.95 - scallop + barb, 0.80, 1.0)
			else:
				var dapple := sin(u * TAU * 3.0) * cos(v * TAU * 3.0) * 0.045
				var hair := sin(v * TAU * 22.0 + sin(u * TAU * 5.0) * 1.8) * 0.055 + rng.randf_range(-0.04, 0.04)
				val = clampf(0.93 + dapple + hair, 0.76, 1.0)
			alb.set_pixel(x, y, Color(val, val * 0.99, val * 0.97, 1.0))
	alb.generate_mipmaps()
	var tex := ImageTexture.create_from_image(alb)
	_coat_tex_cache[key] = tex
	return tex


func _hide_lod1_and_tint(root: Node, coat_color: Color = Color.TRANSPARENT, is_bird: bool = false) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.name.ends_with("_LOD1"):
				mi.visible = false
			elif mi.mesh != null:
				mi.mesh = _ensure_mesh_normals(mi.mesh)
				for s: int in range(mi.mesh.get_surface_count()):
					var arr := mi.mesh.surface_get_arrays(s)
					var has_vcol := arr[Mesh.ARRAY_COLOR] != null
					var mat := mi.get_active_material(s)
					if mat is StandardMaterial3D:
						var sm := mat as StandardMaterial3D
						var coat_pbr := _get_coat_pbr(is_bird)
						var need_coat_tex := (sm.albedo_texture == null)
						var need_coat_nor := (sm.normal_texture == null and coat_pbr.get("nor") != null)
						var need_dup := (coat_color != Color.TRANSPARENT) or need_coat_tex or need_coat_nor or (has_vcol and not sm.vertex_color_use_as_albedo) or (sm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and sm.cull_mode != BaseMaterial3D.CULL_BACK)
						if need_dup:
							var dup := sm.duplicate() as StandardMaterial3D
							if has_vcol:
								dup.vertex_color_use_as_albedo = true
							if coat_color != Color.TRANSPARENT:
								dup.albedo_color = coat_color
							if need_coat_tex:
								dup.albedo_texture = coat_pbr["diff"] as Texture2D
								dup.uv1_scale = Vector3(3.5, 3.5, 1.0) if is_bird else Vector3(3.0, 3.0, 1.0)
								dup.roughness = 0.70 if is_bird else 0.66
								dup.metallic = 0.0
							elif coat_color != Color.TRANSPARENT:
								dup.roughness = 0.72
								dup.metallic = 0.0
							if dup.normal_texture == null and coat_pbr.get("nor") != null:
								dup.normal_enabled = true
								dup.normal_texture = coat_pbr["nor"] as Texture2D
								dup.normal_scale = 0.55 if not need_coat_tex else 0.72
							if dup.roughness_texture == null and coat_pbr.get("rough") != null:
								dup.roughness_texture = coat_pbr["rough"] as Texture2D
							if dup.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
								dup.cull_mode = BaseMaterial3D.CULL_BACK
							mi.set_surface_override_material(s, dup)
		for c in n.get_children():
			stack.append(c)


func _spawn_foxes() -> void:
	var fox_scene := load("res://assets/models/animals/Fox.glb") as PackedScene
	var fox2_scene := load("res://assets/models/animals/animal_fox.glb") as PackedScene
	var rng := RandomNumberGenerator.new()
	rng.seed = 4402
	for i in range(7):
		var use_v2 := (i >= 4 and fox2_scene != null)
		var ps: PackedScene = fox2_scene if use_v2 else fox_scene
		if ps == null:
			continue
		var root := Node3D.new()
		var model := ps.instantiate() as Node3D
		model.scale = Vector3(1.05, 1.05, 1.05) if use_v2 else Vector3(0.011, 0.011, 0.011)
		_hide_lod1_and_tint(model)
		root.add_child(model)
		var ap := _find_anim_player(model)
		var w_anim := "walk" if use_v2 else "Walk"
		var r_anim := "run" if use_v2 else "Run"
		var i_anim := "idle" if use_v2 else "Survey"
		_play_loop_anim(ap, w_anim, 1.15)

		root.position = _find_dry_spot(rng, 20.0, 95.0)
		add_child(root)
		_ground_animals.append({
			"node": root,
			"ap": ap,
			"walk_anim": w_anim,
			"run_anim": r_anim,
			"idle_anim": i_anim,
			"dir": Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(),
			"speed": 2.4,
			"run_speed": 6.8,
			"pause_t": 0.0,
			"phase": rng.randf() * TAU,
			"yaw_offset": 0.0,
			"min_pause": 0.8,
			"max_pause": 1.8
		})


func _spawn_horses() -> void:
	var horse_scene := load("res://assets/models/animals/Horse.glb") as PackedScene
	if horse_scene == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4403
	var horse_coats: Array[Color] = [
		Color(1.00, 0.96, 0.92),
		Color(1.00, 0.92, 0.70),
		Color(0.86, 0.80, 0.76),
		Color(1.00, 0.88, 0.66)
	]
	for i in range(4):
		var root := Node3D.new()
		var model := horse_scene.instantiate() as Node3D
		model.scale = Vector3(0.0085, 0.0085, 0.0085)
		_hide_lod1_and_tint(model, horse_coats[i % horse_coats.size()])
		root.add_child(model)
		var ap := _find_anim_player(model)
		_play_loop_anim(ap, "horse_A_", 0.65)

		root.position = _find_dry_spot(rng, 28.0, 105.0)
		add_child(root)
		_ground_animals.append({
			"node": root,
			"ap": ap,
			"walk_anim": "horse_A_",
			"run_anim": "horse_A_",
			"idle_anim": "horse_A_",
			"dir": Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(),
			"speed": 2.8,
			"run_speed": 7.6,
			"pause_t": 0.0,
			"phase": rng.randf() * TAU,
			"yaw_offset": 0.0,
			"min_pause": 0.0,
			"max_pause": 0.0
		})


func _spawn_stags() -> void:
	# Forest Owls (Vuena animal_owl.glb) roaming/hopping continuously without long freezes
	var owl_scene := load("res://assets/models/animals/animal_owl.glb") as PackedScene
	if owl_scene == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4404
	for _i in range(6):
		var root := Node3D.new()
		var model := owl_scene.instantiate() as Node3D
		model.scale = Vector3(0.95, 0.95, 0.95)
		_hide_lod1_and_tint(model)
		root.add_child(model)
		var ap := _find_anim_player(model)
		_play_loop_anim(ap, "walk", 1.1)

		root.position = _find_dry_spot(rng, 22.0, 95.0)
		add_child(root)
		_ground_animals.append({
			"node": root,
			"ap": ap,
			"walk_anim": "walk",
			"run_anim": "jump",
			"idle_anim": "idle",
			"dir": Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(),
			"speed": 1.3,
			"run_speed": 3.4,
			"pause_t": 0.0,
			"phase": rng.randf() * TAU,
			"yaw_offset": 0.0,
			"min_pause": 0.9,
			"max_pause": 1.8
		})


func _spawn_waterbirds() -> void:
	var duck_scene := load("res://assets/models/animals/Duck.glb") as PackedScene
	if duck_scene == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4405
	var lakes := [
		{"center": Vector2(-68.0, -28.0), "radius": 22.0},
		{"center": Vector2(72.0, 34.0), "radius": 24.0},
		{"center": Vector2(18.0, 66.0), "radius": 10.0}
	]

	for i in range(10):
		var lake: Dictionary = lakes[i % lakes.size()]
		var root := Node3D.new()
		var model := duck_scene.instantiate() as Node3D
		model.scale = Vector3(0.0048, 0.0048, 0.0048)
		model.rotation.y = -PI * 0.5 # Duck faces +X in Khronos GLTF -> align to +Z
		_hide_lod1_and_tint(model, Color.TRANSPARENT, true)
		root.add_child(model)

		var ang := rng.randf() * TAU
		var rad := rng.randf_range(4.0, float(lake["radius"]))
		var c: Vector2 = lake["center"]
		root.position = Vector3(c.x + cos(ang) * rad, _water_level - 0.04, c.y + sin(ang) * rad)
		add_child(root)

		_water_birds.append({
			"node": root,
			"center": c,
			"orbit_r": rad,
			"angle": ang,
			"angular_speed": 0.11 * (1.0 if i % 2 == 0 else -1.0),
			"phase": rng.randf() * TAU
		})


func _build_fish_node(body_col: Color, fin_col: Color, species_idx: int = 0) -> Dictionary:
	const SPECIES := ["koi", "trout", "gold", "perch"]
	var sp_name: String = SPECIES[species_idx % SPECIES.size()]
	var glb_path := "res://assets/models/generated/fish/fish_%s.glb" % sp_name
	if ResourceLoader.exists(glb_path):
		var ps := load(glb_path) as PackedScene
		if ps != null:
			var model := ps.instantiate() as Node3D
			var tail := model.get_node_or_null("FishTail") as Node3D
			return {"node": model, "tail": tail}

	var root := Node3D.new()
	var bmat := StandardMaterial3D.new(); bmat.albedo_color = body_col; bmat.roughness = 0.25; bmat.metallic = 0.20
	var fmat := StandardMaterial3D.new(); fmat.albedo_color = fin_col; fmat.roughness = 0.45
	var emat := StandardMaterial3D.new(); emat.albedo_color = Color(0.06, 0.06, 0.08); emat.roughness = 0.1

	var sm := SphereMesh.new(); sm.radius = 0.5; sm.height = 1.0
	var body := MeshInstance3D.new(); body.mesh = sm; body.material_override = bmat
	body.scale = Vector3(0.14, 0.20, 0.46)
	root.add_child(body)

	var dm := BoxMesh.new(); dm.size = Vector3(0.02, 0.11, 0.18)
	var dorsal := MeshInstance3D.new(); dorsal.mesh = dm; dorsal.material_override = fmat
	dorsal.position = Vector3(0.0, 0.11, -0.02); dorsal.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	root.add_child(dorsal)

	var pm := BoxMesh.new(); pm.size = Vector3(0.12, 0.02, 0.08)
	for s in [-1.0, 1.0]:
		var pec := MeshInstance3D.new(); pec.mesh = pm; pec.material_override = fmat
		pec.position = Vector3(s * 0.08, -0.02, 0.05); pec.rotation_degrees = Vector3(0.0, -s * 28.0, -s * 18.0)
		root.add_child(pec)
		var eye := MeshInstance3D.new(); eye.mesh = sm; eye.material_override = emat
		eye.scale = Vector3(0.032, 0.032, 0.032); eye.position = Vector3(s * 0.052, 0.035, 0.14)
		root.add_child(eye)

	var tail := Node3D.new(); tail.position = Vector3(0.0, 0.0, -0.20)
	var tfm := BoxMesh.new(); tfm.size = Vector3(0.02, 0.16, 0.18)
	var t_mi := MeshInstance3D.new(); t_mi.mesh = tfm; t_mi.material_override = fmat; t_mi.position = Vector3(0.0, 0.0, -0.08)
	tail.add_child(t_mi)
	root.add_child(tail)
	return {"node": root, "tail": tail}


func _spawn_fish() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4407
	var zones := [
		{"center": Vector2(-49.0, -21.0), "home": Vector2(-60.0, -25.0), "min_r": 1.5, "max_r": 9.5, "count": 9},
		{"center": Vector2(-68.0, -28.0), "home": Vector2(-68.0, -28.0), "min_r": 3.0, "max_r": 24.0, "count": 9},
		{"center": Vector2(72.0, 34.0), "home": Vector2(72.0, 34.0), "min_r": 4.0, "max_r": 26.0, "count": 8},
		{"center": Vector2(18.0, 66.0), "home": Vector2(18.0, 66.0), "min_r": 2.0, "max_r": 12.0, "count": 6}
	]
	var palette := [
		[Color(0.98, 0.48, 0.14), Color(1.0, 0.78, 0.35)],
		[Color(0.72, 0.86, 0.96), Color(0.42, 0.62, 0.82)],
		[Color(0.84, 0.68, 0.24), Color(0.98, 0.82, 0.42)],
		[Color(0.92, 0.22, 0.18), Color(1.0, 0.88, 0.84)]
	]
	var ci := 0
	for z in zones:
		var c: Vector2 = z["center"]
		var home: Vector2 = z["home"]
		for _k in range(int(z["count"])):
			for _try in range(25):
				var ang := rng.randf() * TAU
				var r := rng.randf_range(float(z["min_r"]), float(z["max_r"]))
				var fx := c.x + cos(ang) * r
				var fz := c.y + sin(ang) * r
				if absf(fx) < 25.0 and absf(fz) < 15.0:
					continue
				var th := float(_height_fn.call(fx, fz))
				if th < _water_level - 0.45:
					var pal: Array = palette[ci % palette.size()]
					var built := _build_fish_node(pal[0] as Color, pal[1] as Color, ci)
					ci += 1
					var node: Node3D = built["node"]
					var sc := rng.randf_range(0.85, 1.45)
					node.scale = Vector3(sc, sc, sc)
					var depth := rng.randf_range(0.24, maxf(0.26, minf(1.4, _water_level - th - 0.18)))
					node.position = Vector3(fx, _water_level - depth, fz)
					add_child(node)
					_fish.append({
						"node": node, "tail": built["tail"], "home": home,
						"yaw": rng.randf() * TAU, "speed": rng.randf_range(1.1, 2.2),
						"depth": depth, "turn_bias": rng.randf_range(-0.6, 0.6),
						"turn_t": rng.randf_range(0.5, 2.5), "phase": rng.randf() * TAU
					})
					break


func _spawn_flying_birds() -> void:
	var stork_scene := load("res://assets/models/animals/Stork.glb") as PackedScene
	var flamingo_scene := load("res://assets/models/animals/Flamingo.glb") as PackedScene
	var parrot_scene := load("res://assets/models/animals/Parrot.glb") as PackedScene

	var rng := RandomNumberGenerator.new()
	rng.seed = 4406

	var specs: Array[Dictionary] = []
	for _i in range(4):
		if stork_scene: specs.append({"scene": stork_scene, "anim": "storkFly_B_", "scale": 0.0085, "hawk": true})
	for _i in range(4):
		if flamingo_scene: specs.append({"scene": flamingo_scene, "anim": "flamingo_flyA_", "scale": 0.0075, "hawk": false})
	for _i in range(14):
		if parrot_scene: specs.append({"scene": parrot_scene, "anim": "parrot_A_", "scale": 0.0046, "hawk": false})

	for idx in range(specs.size()):
		var sp: Dictionary = specs[idx]
		var is_hawk := bool(sp["hawk"])
		var root := Node3D.new()
		var model := (sp["scene"] as PackedScene).instantiate() as Node3D
		var sc := float(sp["scale"])
		model.scale = Vector3(sc, sc, sc)
		_hide_lod1_and_tint(model, Color.TRANSPARENT, true)
		root.add_child(model)
		var ap := _find_anim_player(model)
		_play_loop_anim(ap, str(sp["anim"]), rng.randf_range(0.9, 1.25))

		var center := Vector3(rng.randf_range(-85, 85), rng.randf_range(22.0 if is_hawk else 12.0, 42.0 if is_hawk else 25.0), rng.randf_range(-85, 85))
		var radius := rng.randf_range(28.0 if is_hawk else 14.0, 56.0 if is_hawk else 36.0)
		add_child(root)

		_flying_birds.append({
			"node": root,
			"center": center,
			"radius": radius,
			"angle": rng.randf() * TAU,
			"speed": rng.randf_range(0.18, 0.34) if is_hawk else rng.randf_range(0.42, 0.78),
			"is_hawk": is_hawk,
			"phase": rng.randf() * TAU
		})


func _process(delta: float) -> void:
	if _player and _player.global_position.y < -6.0:
		return
	_frame_tick = (_frame_tick + 1) % 60
	var t := Time.get_ticks_msec() * 0.001
	var p_pos := _player.global_position if _player else Vector3.ZERO
	var lod_detail := clampf(float(ConfigManager.graphics.get("lod_detail", 0.55)), 0.25, 1.50)
	var anim_cutoff_sq := pow(lerpf(30.0, 88.0, clampf((lod_detail - 0.25) / 1.25, 0.0, 1.0)), 2.0)

	for a in _ground_animals:
		var node: Node3D = a["node"]
		var ap: AnimationPlayer = a["ap"]
		var dir: Vector3 = a["dir"]
		var speed: float = float(a["speed"])

		var d_sq := node.global_position.distance_squared_to(p_pos) if _player else 0.0
		var near_anim := d_sq <= anim_cutoff_sq
		if ap:
			ap.active = near_anim

		var fleeing := false
		if _player and d_sq < 110.25:
			var to_me := node.global_position - p_pos
			to_me.y = 0.0
			var d := sqrt(to_me.length_squared())
			if d < 10.5 and d > 0.1:
				fleeing = true
				if float(a["pause_t"]) > 0.0 and _rustle_cd <= 0.0:
					_rustle_cd = 1.6
					AudioSfx.play_animal_rustle(_calc_pan(node.global_position))
				dir = dir.lerp(to_me.normalized(), delta * 5.0).normalized()
				speed = float(a["run_speed"])
				a["pause_t"] = 0.0

		var pause_t := float(a["pause_t"])
		if pause_t > 0.0 and float(a.get("max_pause", 0.0)) > 0.0:
			a["pause_t"] = pause_t - delta
			if near_anim:
				_play_loop_anim(ap, str(a["idle_anim"]), 1.0)
			continue

		if near_anim:
			_play_loop_anim(ap, str(a["run_anim"] if fleeing else a["walk_anim"]), 1.25 if fleeing else 0.72 if str(a["walk_anim"]) == "horse_A_" else 1.05)

		var next_pos := node.position + dir * speed * delta
		var next_h := float(_height_fn.call(next_pos.x, next_pos.z))
		var bad_spot := next_h <= _water_level + 0.45 or (absf(next_pos.x) < 23.5 and absf(next_pos.z) < 13.5) or absf(next_pos.x) > 135.0 or absf(next_pos.z) > 135.0
		if bad_spot:
			var steered := false
			for ang_try in [0.65, -0.65, 1.35, -1.35, 2.4]:
				var cand_dir := dir.rotated(Vector3.UP, ang_try).normalized()
				var cand_pos := node.position + cand_dir * speed * delta
				var ch := float(_height_fn.call(cand_pos.x, cand_pos.z))
				if ch > _water_level + 0.45 and not (absf(cand_pos.x) < 23.5 and absf(cand_pos.z) < 13.5) and absf(cand_pos.x) <= 135.0 and absf(cand_pos.z) <= 135.0:
					dir = cand_dir
					a["dir"] = dir
					node.position = Vector3(cand_pos.x, ch, cand_pos.z)
					steered = true
					break
			if not steered:
				dir = dir.rotated(Vector3.UP, PI * 0.85).normalized()
				a["dir"] = dir
		else:
			node.position = Vector3(next_pos.x, next_h, next_pos.z)
			if randf() < delta * 0.45:
				dir = dir.rotated(Vector3.UP, randf_range(-0.75, 0.75)).normalized()
				a["dir"] = dir
			var max_p := float(a.get("max_pause", 0.0))
			if not fleeing and max_p > 0.0 and randf() < delta * 0.12:
				a["pause_t"] = randf_range(float(a.get("min_pause", 0.8)), max_p)

		var target_yaw := atan2(dir.x, dir.z) + float(a["yaw_offset"])
		node.rotation.y = lerp_angle(node.rotation.y, target_yaw, delta * 6.0)

	for wb in _water_birds:
		var node: Node3D = wb["node"]
		var ang := float(wb["angle"]) + float(wb["angular_speed"]) * delta
		wb["angle"] = ang
		var c: Vector2 = wb["center"]
		var r := float(wb["orbit_r"])
		var nx := c.x + cos(ang) * r
		var nz := c.y + sin(ang) * r
		var bob := sin(t * 2.6 + float(wb["phase"])) * 0.025
		var look_dir := Vector3(nx, _water_level, nz) - node.position
		node.position = Vector3(nx, _water_level - 0.04 + bob, nz)
		node.rotation.x = sin(t * 3.1 + float(wb["phase"])) * 0.032
		node.rotation.z = cos(t * 2.4 + float(wb["phase"])) * 0.042
		if look_dir.length_squared() > 0.00001:
			node.rotation.y = lerp_angle(node.rotation.y, atan2(look_dir.x, look_dir.z), delta * 4.0)

	for fi in range(_fish.size()):
		var fk: Dictionary = _fish[fi]
		var node: Node3D = fk["node"]
		var fish_d_sq := node.global_position.distance_squared_to(p_pos) if _player else 0.0
		if fish_d_sq > 1024.0:
			node.visible = false
			continue
		node.visible = true
		var tail: Node3D = fk["tail"]
		var yaw := float(fk["yaw"])
		var spd := float(fk["speed"])
		fk["turn_t"] = float(fk["turn_t"]) - delta
		if float(fk["turn_t"]) <= 0.0:
			fk["turn_t"] = randf_range(1.2, 3.2)
			fk["turn_bias"] = randf_range(-0.65, 0.65)
		if _player and fish_d_sq < 36.0:
			spd *= 1.65
		var nx := node.position.x + sin(yaw) * spd * delta
		var nz := node.position.z + cos(yaw) * spd * delta
		var th := float(_height_fn.call(nx, nz))
		if th > _water_level - 0.42 or (absf(nx) < 25.0 and absf(nz) < 15.0):
			var home: Vector2 = fk["home"]
			yaw = lerp_angle(yaw, atan2(home.x - node.position.x, home.y - node.position.z), clampf(delta * 4.5, 0.0, 1.0))
			nx = node.position.x + sin(yaw) * spd * 0.4 * delta
			nz = node.position.z + cos(yaw) * spd * 0.4 * delta
			th = float(_height_fn.call(nx, nz))
		else:
			yaw += float(fk["turn_bias"]) * delta
		fk["yaw"] = yaw
		var fy := clampf(_water_level - float(fk["depth"]) + sin(t * 1.9 + float(fk["phase"])) * 0.06, th + 0.16, _water_level - 0.22)
		node.position = Vector3(nx, fy, nz)
		node.rotation.y = yaw
		if tail and fish_d_sq < 256.0:
			tail.rotation.y = sin(t * spd * 8.5 + float(fk["phase"])) * 0.45

	for fb in _flying_birds:
		var node: Node3D = fb["node"]
		var ang := float(fb["angle"]) + float(fb["speed"]) * delta
		fb["angle"] = ang
		var c: Vector3 = fb["center"]
		var r := float(fb["radius"])
		var bob := sin(t * 1.1 + float(fb["phase"])) * 2.2
		var next_p := Vector3(c.x + cos(ang) * r, c.y + bob, c.z + sin(ang) * r)
		var vel := next_p - node.position
		node.position = next_p
		if vel.length_squared() > 0.0001 and node.global_position.distance_squared_to(p_pos) < 8100.0:
			node.look_at(next_p + vel.normalized(), Vector3.UP)
			node.rotate_object_local(Vector3.UP, PI)

	_process_wildlife_audio(delta)


func _calc_pan(world_pos: Vector3) -> float:
	if _player == null or not (_player is PlayerController):
		return 0.0
	var cam := (_player as PlayerController).get_camera()
	if cam == null:
		return 0.0
	var to_src := (world_pos - cam.global_position).normalized()
	return clampf(cam.global_transform.basis.x.dot(to_src), -1.0, 1.0)


func _process_wildlife_audio(delta: float) -> void:
	if _player == null or not (_player is PlayerController) or not (_player as PlayerController).controls_enabled:
		return
	_rustle_cd = maxf(0.0, _rustle_cd - delta)
	var p := _player.global_position
	var indoors := (absf(p.x) < 20.5 and absf(p.z) < 9.5 and p.y < 18.6) or p.y < -6.0

	_bird_sound_t -= delta
	if _bird_sound_t <= 0.0:
		_bird_sound_t = randf_range(2.2, 5.2)
		if not indoors and not _flying_birds.is_empty():
			var fb: Dictionary = _flying_birds[randi() % _flying_birds.size()]
			var bpos: Vector3 = (fb["node"] as Node3D).global_position
			if bpos.distance_to(p) < 95.0:
				var pan := _calc_pan(bpos)
				if bool(fb["is_hawk"]):
					AudioSfx.play_hawk_cry(pan)
				else:
					AudioSfx.play_bird_song(pan)

	_duck_sound_t -= delta
	if _duck_sound_t <= 0.0:
		_duck_sound_t = randf_range(4.0, 8.5)
		if not indoors and not _water_birds.is_empty():
			var wb: Dictionary = _water_birds[randi() % _water_birds.size()]
			var wpos: Vector3 = (wb["node"] as Node3D).global_position
			if wpos.distance_to(p) < 70.0:
				AudioSfx.play_duck_call(_calc_pan(wpos))
