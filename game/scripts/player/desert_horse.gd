class_name DesertHorse
extends Node3D

## Rideable desert steed reusing the project's existing Horse.glb + animations + soft shadow.
## Moves smoothly across dunes, valley passes, Oasis shallow lagoon, and ocean surf.

signal exit_requested

var active: bool = false
var _yaw: float = 0.0
var _vel: Vector3 = Vector3.ZERO
var _airborne: bool = false
var _cam_yaw_off: float = 0.0
var _cam_pitch_off: float = -0.15
var _height_fn: Callable = Callable()
var _anim: AnimationPlayer
var _cam: Camera3D
var _interact_body: StaticBody3D
var _step_t: float = 0.0
var _enter_lock_ms: int = 0


func setup(p_height_fn: Callable) -> void:
	_height_fn = p_height_fn


func _ready() -> void:
	name = "DesertHorse"
	var hs := load("res://assets/models/animals/Horse.glb") as PackedScene
	if hs:
		var inst := hs.instantiate() as Node3D
		inst.scale = Vector3.ONE * 0.0085 # Exact scale matching wildlife_controller.gd (GLB is in cm!)
		inst.rotation.y = PI
		_hide_lod1(inst)
		add_child(inst)
		_anim = _find_anim(inst)
		_play_state(false, false)

	_cam = Camera3D.new(); _cam.fov = 76.0; _cam.far = 6500.0; add_child(_cam)
	_interact_body = StaticBody3D.new()
	_interact_body.collision_layer = 2; _interact_body.collision_mask = 0
	var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(1.4, 2.0, 2.6); cs.shape = bx
	cs.position = Vector3(0.0, 1.0, 0.0); _interact_body.add_child(cs)
	_interact_body.set_meta("interact_id", "desert_enter_horse")
	_interact_body.set_meta("interact_title", ConfigManager.t("d_horse_mount"))
	add_child(_interact_body)
	set_physics_process(false)


func _hide_lod1(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.name.to_lower().contains("lod1"):
			mi.visible = false
		elif mi.mesh != null:
			var coat_mat := PbrMat.make_shared("coat_horse", Color(0.92, 0.68, 0.44), Vector3(3.0, 3.0, 1.0), 0.72, 0.0).duplicate() as StandardMaterial3D
			coat_mat.normal_enabled = false # Horse.glb lacks tangents -> silence normal-map tangent warnings
			coat_mat.normal_texture = null
			for s in range(mi.mesh.get_surface_count()):
				var arr := mi.mesh.surface_get_arrays(s)
				var has_vcol := arr[Mesh.ARRAY_COLOR] != null
				if has_vcol:
					var dup := coat_mat.duplicate() as StandardMaterial3D
					dup.vertex_color_use_as_albedo = true
					mi.set_surface_override_material(s, dup)
				else:
					mi.set_surface_override_material(s, coat_mat)
	for c in n.get_children():
		_hide_lod1(c)


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var f := _find_anim(c)
		if f: return f
	return null


func _play_state(gallop: bool, moving: bool) -> void:
	if _anim == null:
		return
	var target := ""
	for nm: String in _anim.get_animation_list():
		var l := nm.to_lower()
		if gallop and moving and l.contains("gallop"):
			target = nm; break
		if moving and not gallop and l.contains("walk"):
			target = nm; break
		if not moving and l.contains("idle"):
			target = nm; break
	if target == "" and _anim.get_animation_list().size() > 0:
		target = _anim.get_animation_list()[0]
	if target != "" and _anim.current_animation != target:
		var a := _anim.get_animation(target)
		if a: a.loop_mode = Animation.LOOP_LINEAR
		_anim.play(target)


func _sample_y(x: float, z: float, ref_y: float = NAN) -> float:
	if is_inside_tree() and get_world_3d():
		var top_y := (ref_y + 4.5) if not is_nan(ref_y) else 140.0
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, top_y, z), Vector3(x, -30.0, z), 5)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			if hit.get("collider") is CharacterBody3D:
				q.exclude = [hit["rid"]]
				hit = get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty():
				return float((hit["position"] as Vector3).y)
	return float(_height_fn.call(x, z)) if _height_fn.is_valid() else DesertMath.sample_desert_height(x, z)


func summon_to(pos: Vector3, yaw: float) -> void:
	_yaw = yaw
	var gy := _sample_y(pos.x, pos.z)
	global_position = Vector3(pos.x, maxf(gy, DesertMath.get_water_level_at(pos.x, pos.z) - 0.5), pos.z)
	rotation = Vector3(0.0, _yaw, 0.0)
	_vel = Vector3.ZERO
	_airborne = false


func enter_mount() -> void:
	active = true
	_enter_lock_ms = Time.get_ticks_msec() + 320
	_interact_body.collision_layer = 0
	_cam.current = true
	_cam_yaw_off = 0.0
	set_physics_process(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func exit_mount() -> Vector3:
	active = false
	_interact_body.collision_layer = 2
	_cam.current = false
	_play_state(false, false)
	set_physics_process(false)
	return global_position + global_transform.basis.x * 1.8 + Vector3(0.0, 0.25, 0.0)


func _input(event: InputEvent) -> void:
	if not active: return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_cam_yaw_off -= event.relative.x * 0.0028
		_cam_pitch_off = clampf(_cam_pitch_off - event.relative.y * 0.0022, -0.55, 0.35)
	elif event is InputEventKey and event.pressed and not event.echo:
		if ConfigManager.matches_main_key(event, "interact") or event.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if Time.get_ticks_msec() < _enter_lock_ms:
				return
			exit_requested.emit()
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if ConfigManager.matches_joy_event(event, "main", "interact", "main"):
			get_viewport().set_input_as_handled()
			if Time.get_ticks_msec() < _enter_lock_ms:
				return
			exit_requested.emit()


func _physics_process(delta: float) -> void:
	if not active: return
	var j_look := ConfigManager.get_joy_right_stick("main")
	if j_look.length_squared() > 0.001:
		var look_spd := float(ConfigManager.gamepad.get("look_sens", 2.4))
		_cam_yaw_off -= j_look.x * look_spd * delta
		_cam_pitch_off = clampf(_cam_pitch_off - j_look.y * look_spd * delta, -0.55, 0.35)
	var move := 0.0
	if ConfigManager.is_main_held("forward"): move += 1.0
	if ConfigManager.is_main_held("back"): move -= 0.45
	var turn := 0.0
	if ConfigManager.is_main_held("left"): turn += 1.0
	if ConfigManager.is_main_held("right"): turn -= 1.0
	var j_mv := ConfigManager.get_joy_move_vec("main", "main")
	if absf(j_mv.y) > 0.05: move = clampf(-j_mv.y, -0.45, 1.0)
	if absf(j_mv.x) > 0.05: turn = clampf(-j_mv.x, -1.0, 1.0)
	var gallop := ConfigManager.is_main_held("sprint") and move > 0.1
	_yaw += turn * 2.25 * delta
	var spd := (21.5 if gallop else 11.8) * move
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	_vel.x = lerpf(_vel.x, fwd.x * spd, clampf(delta * 8.0, 0.0, 1.0))
	_vel.z = lerpf(_vel.z, fwd.z * spd, clampf(delta * 8.0, 0.0, 1.0))
	var next_p := global_position + _vel * delta
	# Solid horizontal obstacle collision (trees, cacti, cairns, posts, buildings, rocks, camels)
	if is_inside_tree() and get_world_3d():
		var sq := PhysicsShapeQueryParameters3D.new()
		var sp := SphereShape3D.new(); sp.radius = 0.72
		sq.shape = sp
		sq.collision_mask = 1
		sq.transform = Transform3D(Basis.IDENTITY, Vector3(next_p.x, global_position.y + 1.35, next_p.z))
		var hits := get_world_3d().direct_space_state.intersect_shape(sq, 3)
		if not hits.is_empty():
			var ri := get_world_3d().direct_space_state.get_rest_info(sq)
			if not ri.is_empty():
				var hn: Vector3 = ri["normal"]
				hn.y = 0.0
				if hn.length_squared() > 0.001:
					hn = hn.normalized()
					if _vel.dot(hn) < 0.0:
						_vel -= hn * (_vel.dot(hn) * 1.15)
						_vel.x *= 0.75; _vel.z *= 0.75
					next_p.x = global_position.x + _vel.x * delta + hn.x * 0.08
					next_p.z = global_position.z + _vel.z * delta + hn.z * 0.08
				else:
					next_p.x = global_position.x; next_p.z = global_position.z
					_vel.x = 0.0; _vel.z = 0.0
	var gy := _sample_y(next_p.x, next_p.z, next_p.y)
	var wy := DesertMath.get_water_level_at(next_p.x, next_p.z)
	var floor_y := maxf(gy, wy - 0.65)
	if not _airborne and ConfigManager.is_main_held("jump"):
		_vel.y = 8.4; _airborne = true
	if next_p.y <= floor_y + 0.12 and _vel.y <= 0.5:
		next_p.y = floor_y; _vel.y = 0.0; _airborne = false
	else:
		_vel.y -= 18.0 * delta; _airborne = true
		if next_p.y < floor_y: next_p.y = floor_y; _vel.y = 0.0; _airborne = false
	global_position = next_p
	rotation = Vector3(0.0, _yaw, 0.0)
	var hspd := Vector2(_vel.x, _vel.z).length()
	_play_state(gallop, hspd > 1.0)
	if not _airborne and hspd > 1.5:
		_step_t -= delta * (hspd / 8.0)
		if _step_t <= 0.0:
			_step_t = 0.34
			AudioSfx.play_step("water" if gy < wy - 0.1 else "sand")
	var offs := Basis(Vector3.UP, _cam_yaw_off) * Vector3(0.0, 2.9 + sin(-_cam_pitch_off) * 3.0, 6.2)
	var cam_wp := global_transform * offs
	var cam_gy := float(_height_fn.call(cam_wp.x, cam_wp.z)) if _height_fn.is_valid() else DesertMath.sample_desert_height(cam_wp.x, cam_wp.z)
	cam_wp.y = maxf(cam_wp.y, cam_gy + 0.65)
	_cam.global_position = cam_wp
	_cam.look_at(global_position + Vector3(0.0, 1.9, 0.0), Vector3.UP)


func get_save_state() -> Dictionary:
	return {"pos": global_position, "yaw": _yaw}


func apply_save_state(st: Dictionary) -> void:
	if st.has("pos"):
		summon_to(st["pos"] as Vector3, float(st.get("yaw", 0.0)))
