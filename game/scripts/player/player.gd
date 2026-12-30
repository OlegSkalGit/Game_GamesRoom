class_name PlayerController
extends CharacterBody3D

const PlayerBodyRigScript := preload("res://scripts/player/player_body_rig.gd")

signal interact_painting_requested(painting_id: String)
signal target_painting_changed(painting_id: String, title: String)
signal interact_prop_requested(prop_id: String)
signal target_prop_changed(prop_id: String, title: String)
signal mark_wall_requested
signal world_boundary_triggered
signal cloud_landed(cloud_idx: int)
signal cloud_jumped(cloud_idx: int)
signal ground_landed
signal hand_reach_triggered

const WALK_SPEED := 5.6
const SPRINT_SPEED := 9.2
const JUMP_VELOCITY := 5.4
const CLOUD_JUMP_VELOCITY := 15.8
const GRAVITY := 15.0
const EYE_HEIGHT := 1.68
const ASTEROID_MIN_Y := 2600.0
const ASTEROID_BOUND_R := 262.0
const VALLEY_BOUND_TRIGGER := 224.0
const VALLEY_BOUND_CLAMP := 236.0
const COMET_BOUND_TRIGGER := 520.0
const COMET_BOUND_CLAMP := 534.0
const COMET_GRAVITY_DIV := 1.5
const COMET_JUMP_MULT := 1.5
const ASTEROID_JUMP_MULT := 3.0
const ASTEROID_FALL_DIV := 3.0

var controls_enabled: bool = false
var _yaw: float = 0.0
var _pitch: float = 0.0
var _targeted_painting_id: String = ""
var _targeted_painting_title: String = ""
var _targeted_prop_id: String = ""
var _targeted_prop_title: String = ""
var _step_timer: float = 0.0
var _rustle_timer: float = 0.0
var _lantern_on: bool = false
var _was_on_floor: bool = true
var _was_in_water: bool = false
var _boundary_turn_t: float = 0.0
var _boundary_turn_dur: float = 0.75
var _boundary_start_yaw: float = 0.0
var _boundary_yaw_delta: float = PI
var _boundary_push_dir: Vector3 = Vector3.ZERO
var _boundary_cd: float = 0.0
var _speed_boost_t: float = 0.0
var _standing_cloud_idx: int = -1
var _sky_airborne: bool = false
var _on_comet_airborne: bool = false
var _is_gliding: bool = false
var _in_desert_tunnel: bool = false
var _glide_sfx_cd: float = 0.0
var _land_dip: float = 0.0
var _pre_move_vy: float = 0.0
var _prev_phys_pos: Vector3 = Vector3.ZERO
var _has_prev_phys_pos: bool = false

var _camera: Camera3D
var _ray: RayCast3D
var _lantern: SpotLight3D
var _casino_room: CasinoRoom
var _body_rig: Node3D


func _ready() -> void:
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.35
	collision_mask = 5 # Layers 1 (walls/floors/props) + 3 (Terrain3D surface)

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.78
	col.shape = cap
	col.position = Vector3(0, 0.89, 0)
	add_child(col)

	_camera = Camera3D.new()
	_camera.name = "PlayerCamera"
	_camera.position = Vector3(0, EYE_HEIGHT, 0)
	_camera.fov = 74.0
	_camera.near = 0.12
	_camera.far = 650.0
	_camera.current = true
	add_child(_camera)

	_ray = RayCast3D.new()
	_ray.target_position = Vector3(0, 0, -5.4)
	_ray.collision_mask = 7 # Layers 1 (walls) + 2 (paintings/props) + 3 (Terrain3D)
	_ray.collide_with_areas = false
	_ray.collide_with_bodies = true
	_camera.add_child(_ray)

	_body_rig = PlayerBodyRigScript.new()
	_body_rig.name = "PlayerBodyRig"
	add_child(_body_rig)

	_lantern = SpotLight3D.new()
	_lantern.light_color = Color(1.0, 0.94, 0.82)
	_lantern.light_energy = 4.8
	_lantern.spot_range = 34.0
	_lantern.spot_angle = 46.0
	_lantern.spot_attenuation = 0.45
	_lantern.spot_angle_attenuation = 0.65
	_lantern.shadow_enabled = int(ConfigManager.graphics.get("shadows", 3)) >= 2
	_lantern.shadow_bias = 0.04
	_lantern.shadow_blur = 1.4
	# Keep off camera local origin (0,0,0) so Forward+ clustered culling does not drop SpotLight3D when cam.far <= 650m!
	_lantern.position = Vector3(0.0, -0.06, -0.18)
	_lantern.visible = false
	_camera.add_child(_lantern)
	ConfigManager.graphics_changed.connect(_on_graphics_changed)


func _exit_tree() -> void:
	if ConfigManager.graphics_changed.is_connected(_on_graphics_changed):
		ConfigManager.graphics_changed.disconnect(_on_graphics_changed)


func _on_graphics_changed() -> void:
	if is_instance_valid(_lantern):
		_lantern.shadow_enabled = int(ConfigManager.graphics.get("shadows", 3)) >= 2


func set_casino_room(room: CasinoRoom) -> void:
	_casino_room = room


func get_camera() -> Camera3D:
	return _camera


func is_lantern_on() -> bool:
	return _lantern_on


func set_lantern_enabled(enabled: bool) -> void:
	_lantern_on = enabled
	if _lantern:
		_lantern.visible = enabled


func grant_speed_boost(dur: float) -> void:
	_speed_boost_t = maxf(_speed_boost_t, dur)


func grant_air_impulse(impulse: Vector3) -> void:
	velocity += impulse
	_sky_airborne = true
	_standing_cloud_idx = -1


func is_gliding() -> bool:
	return _is_gliding


func is_sky_airborne() -> bool:
	return _sky_airborne


func is_on_asteroid() -> bool:
	return global_position.y >= ASTEROID_MIN_Y


func is_in_comet_zone() -> bool:
	return (not is_on_asteroid()) and (global_position.y >= 332.0 or _on_comet_airborne)


func set_in_desert_tunnel(in_tun: bool) -> void:
	_in_desert_tunnel = in_tun


func _get_world_horiz_bounds() -> Vector2:
	# Ground/desert/coastal hubs & Wind Ridge thermals extend out to ocean shoreline (~2350m).
	# Only inside the Comet belt (Y >= 332m) smoothly tighten to +/-520m comet boundary.
	var t := clampf((global_position.y - 270.0) / (332.0 - 270.0), 0.0, 1.0)
	var r2 := Vector2(global_position.x, global_position.z)
	var dir := r2.normalized() if r2.length_squared() > 0.01 else Vector2.RIGHT
	var ocean_trigger := DesertMath.coast_radius(dir) + 275.0
	var ocean_clamp := ocean_trigger + 18.0
	return Vector2(
		lerpf(ocean_trigger, COMET_BOUND_TRIGGER, t),
		lerpf(ocean_clamp, COMET_BOUND_CLAMP, t)
	)


func get_body_rig() -> Node3D:
	return _body_rig


func set_view_angles(new_yaw: float, new_pitch: float = -0.04) -> void:
	_yaw = new_yaw
	_pitch = clampf(new_pitch, -1.35, 1.35)
	rotation = Vector3.ZERO
	if _camera:
		_camera.rotation = Vector3(_pitch, _yaw, 0.0)
	reset_physics_interpolation()
	if _camera:
		_camera.reset_physics_interpolation()


func reset_to_casino_spawn() -> void:
	global_position = Vector3(0.0, 6.12, 4.4)
	velocity = Vector3.ZERO
	_speed_boost_t = 0.0
	_sky_airborne = false
	_on_comet_airborne = false
	_is_gliding = false
	_standing_cloud_idx = -1
	_yaw = 0.0 # Facing North (-Z) toward the Roulette table & paintings!
	_pitch = -0.04
	rotation = Vector3.ZERO
	_camera.position = Vector3(0, EYE_HEIGHT, 0)
	_camera.rotation = Vector3(_pitch, _yaw, 0.0)
	_camera.fov = 74.0
	reset_physics_interpolation()
	_camera.reset_physics_interpolation()


func get_save_state() -> Dictionary:
	return {
		"pos": global_position,
		"yaw": _yaw,
		"pitch": _pitch,
		"lantern": _lantern_on,
		"speed_boost": _speed_boost_t
	}


func apply_save_state(st: Dictionary) -> void:
	global_position = st.get("pos", Vector3(0.0, 6.12, 4.4)) as Vector3
	velocity = Vector3.ZERO
	_speed_boost_t = float(st.get("speed_boost", 0.0))
	var in_valley_save := DesertMath.is_in_valley_box(global_position.x, global_position.z)
	_sky_airborne = in_valley_save and global_position.y > 22.0 and not is_on_asteroid()
	_on_comet_airborne = global_position.y >= 332.0 and not is_on_asteroid()
	_is_gliding = false
	_standing_cloud_idx = -1
	_yaw = float(st.get("yaw", 0.0))
	_pitch = clampf(float(st.get("pitch", -0.04)), -1.35, 1.35)
	_lantern_on = bool(st.get("lantern", false))
	_lantern.visible = _lantern_on
	rotation = Vector3.ZERO
	_camera.position = Vector3(0, EYE_HEIGHT, 0)
	_camera.rotation = Vector3(_pitch, _yaw, 0.0)
	_camera.fov = 74.0
	reset_physics_interpolation()
	_camera.reset_physics_interpolation()
	_clear_target()
	_ray.force_raycast_update()


func set_controls_active(active: bool) -> void:
	controls_enabled = active
	if active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_clear_target()
		_is_gliding = false
		if _body_rig:
			var gesture_active: bool = float(_body_rig.get_right_hand_reach()) > 0.0 or float(_body_rig.get_throw_progress()) > 0.0
			_body_rig.update_pose(0.0, _yaw, _pitch, Vector3.ZERO, true, 0.0, false, false, EYE_HEIGHT, null, [], visible and gesture_active)


func _clear_target() -> void:
	if _targeted_painting_id != "":
		_targeted_painting_id = ""
		_targeted_painting_title = ""
		target_painting_changed.emit("", "")
		if _casino_room:
			_casino_room.set_highlighted_painting("")
	if _targeted_prop_id != "":
		_targeted_prop_id = ""
		_targeted_prop_title = ""
		target_prop_changed.emit("", "")


func _input(event: InputEvent) -> void:
	if not controls_enabled:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _boundary_turn_t > 0.0:
			return
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.0022
		_pitch = clampf(_pitch - mm.relative.y * 0.0022, -1.35, 1.35)
		_camera.rotation = Vector3(_pitch, _yaw, 0.0)

	# Physical key E (any keyboard layout EN/UK/RU, Shift does NOT matter!)
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			if ConfigManager.matches_main_key(k, "interact"):
				_trigger_primary_action()
			elif ConfigManager.matches_main_key(k, "lantern"):
				_lantern_on = not _lantern_on
				_lantern.visible = _lantern_on
				AudioSfx.play_switch()
				if _body_rig:
					_body_rig.trigger_lantern_tap()
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if ConfigManager.matches_joy_event(event, "main", "interact", "main"):
			_trigger_primary_action()
		elif ConfigManager.matches_joy_event(event, "main", "lantern", "main"):
			_lantern_on = not _lantern_on
			_lantern.visible = _lantern_on
			AudioSfx.play_switch()
			if _body_rig:
				_body_rig.trigger_lantern_tap()

	# Left Mouse Button interacts with targeted painting/prop or marks labyrinth wall
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			else:
				_trigger_primary_action()


func _trigger_primary_action() -> void:
	var throwing_mark := (_targeted_painting_id == "" and _targeted_prop_id == "" and global_position.y < -6.0 and global_position.y >= -36.0)
	if _body_rig:
		if throwing_mark:
			_body_rig.trigger_throw_gesture()
		else:
			_body_rig.trigger_interact_reach()
	hand_reach_triggered.emit()
	if _targeted_painting_id != "":
		get_viewport().set_input_as_handled()
		interact_painting_requested.emit(_targeted_painting_id)
	elif _targeted_prop_id != "":
		get_viewport().set_input_as_handled()
		interact_prop_requested.emit(_targeted_prop_id)
	elif throwing_mark:
		get_viewport().set_input_as_handled()
		mark_wall_requested.emit()


func _physics_process(delta: float) -> void:
	if not controls_enabled:
		if _body_rig:
			var gesture_active: bool = float(_body_rig.get_right_hand_reach()) > 0.0 or float(_body_rig.get_throw_progress()) > 0.0
			if gesture_active:
				_body_rig.update_pose(delta, _yaw, _pitch, Vector3.ZERO, true, 0.0, false, false, EYE_HEIGHT, null, [], visible, false, false, false)
			elif _body_rig.get("_arms_root") and (_body_rig.get("_arms_root") as Node3D).visible:
				_body_rig.update_pose(0.0, _yaw, _pitch, Vector3.ZERO, true, 0.0, false, false, EYE_HEIGHT, null, [], false)
		return

	_boundary_cd = maxf(0.0, _boundary_cd - delta)
	_speed_boost_t = maxf(0.0, _speed_boost_t - delta)
	_glide_sfx_cd = maxf(0.0, _glide_sfx_cd - delta)
	var in_valley := DesertMath.is_in_valley_box(global_position.x, global_position.z)
	var deep_underground := in_valley and global_position.y < -6.0
	var in_basement_interior := in_valley and global_position.y < 2.6 and absf(global_position.x) < 19.6 and absf(global_position.z) < 8.6
	var in_stair_tunnel := in_valley and global_position.y < 0.8 and global_position.x > 12.0 and global_position.x < 17.0 and global_position.z > -27.5 and global_position.z < -1.5
	var in_underground_shaft := (in_valley and global_position.y < -2.2) or in_basement_interior or in_stair_tunnel or _in_desert_tunnel
	set_collision_mask_value(3, not in_underground_shaft)
	var cur_water_y := DesertMath.get_water_level_at(global_position.x, global_position.z)
	if _lantern:
		var target_energy := 8.5 if deep_underground else 4.8
		var target_range := 46.0 if deep_underground else 34.0
		if not is_equal_approx(_lantern.light_energy, target_energy):
			_lantern.light_energy = target_energy
			_lantern.spot_range = target_range
	if _land_dip > 0.0:
		_land_dip = maxf(0.0, _land_dip - delta * 1.15)
	if _camera:
		var target_eye_y := EYE_HEIGHT - (0.14 if (not deep_underground and global_position.y < cur_water_y - 1.0) else 0.0) - _land_dip
		_camera.position.y = lerpf(_camera.position.y, target_eye_y, clampf(delta * 12.0, 0.0, 1.0))

	if _boundary_turn_t > 0.0:
		_boundary_turn_t = maxf(0.0, _boundary_turn_t - delta)
		var u := 1.0 - (_boundary_turn_t / _boundary_turn_dur)
		var smooth_u := u * u * (3.0 - 2.0 * u)
		_yaw = _boundary_start_yaw + _boundary_yaw_delta * smooth_u
		_pitch = lerpf(_pitch, -0.05, clampf(delta * 5.5, 0.0, 1.0))
		rotation = Vector3.ZERO
		_camera.rotation = Vector3(_pitch, _yaw, 0.0)
		var on_ast_turn := is_on_asteroid()
		if not is_on_floor():
			var turn_g := (GRAVITY / ASTEROID_FALL_DIV) if on_ast_turn else ((GRAVITY / COMET_GRAVITY_DIV) if is_in_comet_zone() else GRAVITY)
			velocity.y -= turn_g * delta
		var push_spd := lerpf(13.0, 5.5, smooth_u)
		velocity.x = _boundary_push_dir.x * push_spd
		velocity.z = _boundary_push_dir.z * push_spd
		move_and_slide()
		if on_ast_turn:
			var ar_t := Vector2(global_position.x, global_position.z).length()
			if ar_t > ASTEROID_BOUND_R:
				var sc_t := ASTEROID_BOUND_R / ar_t
				global_position.x *= sc_t
				global_position.z *= sc_t
		else:
			var turn_clamp := _get_world_horiz_bounds().y
			if global_position.y >= 300.0:
				global_position.x = clampf(global_position.x, -turn_clamp, turn_clamp)
				global_position.z = clampf(global_position.z, -turn_clamp, turn_clamp)
			else:
				var tr2 := Vector2(global_position.x, global_position.z)
				var tl := tr2.length()
				if tl > turn_clamp and tl > 0.001:
					tr2 = (tr2 / tl) * turn_clamp
					global_position.x = tr2.x
					global_position.z = tr2.y
		_prev_phys_pos = global_position
		_has_prev_phys_pos = true
		return

	var teleported := _has_prev_phys_pos and global_position.distance_squared_to(_prev_phys_pos) > 9.0
	var on_asteroid := is_on_asteroid()
	var on_floor := is_on_floor() and not teleported
	var cloud_idx := -1
	var cloud_jump_h_mult := 1.0
	var cloud_jump_vel := -1.0
	var stood_on_comet := false
	if on_floor:
		var floor_obj: Object = null
		for ci: int in range(get_slide_collision_count()):
			var sc := get_slide_collision(ci)
			if sc.get_normal().y > 0.5:
				var col := sc.get_collider()
				if col is Object and (col as Object).has_meta("sky_cloud_idx"):
					floor_obj = col as Object
					break
		if floor_obj == null:
			var floor_hit := move_and_collide(Vector3(0.0, -0.14, 0.0), true)
			if floor_hit != null and floor_hit.get_normal().y > 0.5:
				var fcol := floor_hit.get_collider()
				if fcol is Object and (fcol as Object).has_meta("sky_cloud_idx"):
					floor_obj = fcol as Object
		if floor_obj != null:
			cloud_idx = int(floor_obj.get_meta("sky_cloud_idx"))
			if floor_obj.has_meta("sky_jump_height_mult"):
				cloud_jump_h_mult = float(floor_obj.get_meta("sky_jump_height_mult"))
			if floor_obj.has_meta("sky_jump_velocity"):
				cloud_jump_vel = float(floor_obj.get_meta("sky_jump_velocity"))
			stood_on_comet = bool(floor_obj.get_meta("sky_is_comet", false))
	if on_floor:
		_on_comet_airborne = stood_on_comet
	if cloud_idx != _standing_cloud_idx:
		_standing_cloud_idx = cloud_idx
		if cloud_idx >= 0:
			_sky_airborne = true
			cloud_landed.emit(cloud_idx)

	var in_comet_zone := (not on_asteroid) and (global_position.y >= 332.0 or _on_comet_airborne or stood_on_comet)
	var in_crater_anom := (not on_asteroid) and DesertMath.is_in_crater_anomaly(global_position)
	var outside_casino := absf(global_position.x) > 22.5 or absf(global_position.z) > 12.5
	var in_water_zone := (not on_asteroid) and outside_casino and not in_underground_shaft and global_position.y <= cur_water_y + 0.25
	var sub_depth := (cur_water_y - global_position.y) if in_water_zone else 0.0
	var in_deep_water := in_water_zone and sub_depth >= 0.45

	if in_water_zone and not _was_in_water and (sub_depth > 0.28 or velocity.y < -2.2):
		AudioSfx.play_player_land(true)
		_sky_airborne = false
		_on_comet_airborne = false
		ground_landed.emit()
	elif on_floor and not _was_on_floor and not in_deep_water:
		if _pre_move_vy < -3.2:
			_land_dip = clampf(-_pre_move_vy * 0.011, 0.04, 0.21)
		if cloud_idx >= 0:
			AudioSfx.play_step("carpet")
			_sky_airborne = true
		else:
			AudioSfx.play_player_land(in_water_zone)
			_sky_airborne = false
			ground_landed.emit()
	elif on_floor and cloud_idx < 0 and not in_deep_water:
		_sky_airborne = false
	_was_on_floor = on_floor
	_was_in_water = in_water_zone

	var was_gliding := _is_gliding
	_is_gliding = false
	if in_deep_water:
		# Archimedes buoyancy & water drag: plunging jumps submerge naturally, then bob to chest depth (-1.32)
		var eq_offset := sub_depth - 1.32
		velocity.y += (-GRAVITY * 0.28 + eq_offset * 15.5) * delta
		velocity.y *= maxf(0.0, 1.0 - 3.8 * delta)
		if ConfigManager.is_main_held("jump"):
			if on_floor or sub_depth <= 1.05 or is_on_wall():
				velocity.y = maxf(velocity.y, 4.6)
			else:
				velocity.y = lerpf(velocity.y, 3.0, clampf(delta * 7.0, 0.0, 1.0))
	else:
		if not on_floor:
			if on_asteroid:
				var g_ast := (GRAVITY * 0.85) if velocity.y >= 0.0 else (GRAVITY / ASTEROID_FALL_DIV)
				velocity.y -= g_ast * delta
				if velocity.y < -12.0:
					velocity.y = lerpf(velocity.y, -12.0, clampf(delta * 4.0, 0.0, 1.0))
				if velocity.y < -1.5 and ConfigManager.is_main_held("jump"):
					_is_gliding = true
					velocity.y = lerpf(velocity.y, -5.5, clampf(delta * 4.5, 0.0, 1.0))
			elif in_comet_zone:
				var g_comet := GRAVITY / COMET_GRAVITY_DIV
				velocity.y -= g_comet * delta
				if velocity.y < -15.0:
					velocity.y = lerpf(velocity.y, -15.0, clampf(delta * 2.4, 0.0, 1.0))
				if _sky_airborne and velocity.y < -2.2 and ConfigManager.is_main_held("jump"):
					_is_gliding = true
					var c_cap := -7.5 / COMET_GRAVITY_DIV
					if velocity.y < c_cap:
						velocity.y = lerpf(velocity.y, c_cap, clampf(delta * 3.4, 0.0, 1.0))
					else:
						velocity.y += g_comet * 0.45 * delta
					if not was_gliding and _glide_sfx_cd <= 0.0:
						_glide_sfx_cd = 0.8
						AudioSfx.play_boost_whoosh()
			else:
				velocity.y -= (GRAVITY * 0.45 if in_crater_anom else GRAVITY) * delta
				if not deep_underground and _sky_airborne and velocity.y < -2.2 and ConfigManager.is_main_held("jump"):
					_is_gliding = true
					var glide_cap := -7.5
					if velocity.y < glide_cap:
						velocity.y = lerpf(velocity.y, glide_cap, clampf(delta * 3.4, 0.0, 1.0))
					else:
						velocity.y += GRAVITY * 0.45 * delta
					if not was_gliding and _glide_sfx_cd <= 0.0:
						_glide_sfx_cd = 0.8
						AudioSfx.play_boost_whoosh()
		elif ConfigManager.is_main_held("jump"):
			if cloud_idx >= 0:
				var c_jump := cloud_jump_vel if cloud_jump_vel > 0.0 else (CLOUD_JUMP_VELOCITY * sqrt(maxf(cloud_jump_h_mult, 1.0)))
				if stood_on_comet or in_comet_zone:
					c_jump *= COMET_JUMP_MULT
					_on_comet_airborne = true
				velocity.y = c_jump
				_sky_airborne = true
				AudioSfx.play_cloud_jump()
				cloud_jumped.emit(cloud_idx)
				_standing_cloud_idx = -1
			else:
				var g_jump := JUMP_VELOCITY
				if on_asteroid:
					g_jump *= ASTEROID_JUMP_MULT
				elif in_comet_zone:
					g_jump *= COMET_JUMP_MULT
				elif in_crater_anom:
					g_jump *= 2.25
				velocity.y = g_jump
				AudioSfx.play_player_jump()

	var move_2d := Vector2.ZERO
	if ConfigManager.is_main_held("forward"):
		move_2d.y -= 1.0
	if ConfigManager.is_main_held("back"):
		move_2d.y += 1.0
	if ConfigManager.is_main_held("left"):
		move_2d.x -= 1.0
	if ConfigManager.is_main_held("right"):
		move_2d.x += 1.0
	var j_move := ConfigManager.get_joy_move_vec("main", "main")
	if j_move.length_squared() > 0.01:
		move_2d = j_move if move_2d.length_squared() < 0.01 else (move_2d + j_move).limit_length(1.0)
	var j_look := ConfigManager.get_joy_right_stick("main")
	if _boundary_turn_t <= 0.0 and j_look.length_squared() > 0.001:
		var look_spd := float(ConfigManager.gamepad.get("look_sens", 2.4))
		_yaw -= j_look.x * look_spd * delta
		_pitch = clampf(_pitch - j_look.y * look_spd * delta, -1.35, 1.35)
		_camera.rotation = Vector3(_pitch, _yaw, 0.0)

	var forward := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var wish_dir := (right * move_2d.x + forward * (-move_2d.y))
	if wish_dir.length_squared() > 0.001:
		wish_dir = wish_dir.normalized()

	var is_sprinting := ConfigManager.is_main_held("sprint")
	var spd := SPRINT_SPEED if is_sprinting else WALK_SPEED
	if _is_gliding:
		spd *= 1.22
	if _speed_boost_t > 0.0:
		spd *= 1.42
	if in_water_zone:
		spd *= clampf(0.84 - clampf(sub_depth, 0.0, 2.5) * 0.16, 0.50, 0.84)
	velocity.x = lerpf(velocity.x, wish_dir.x * spd, delta * (7.5 if in_deep_water else 11.0))
	velocity.z = lerpf(velocity.z, wish_dir.z * spd, delta * (7.5 if in_deep_water else 11.0))

	_pre_move_vy = velocity.y
	move_and_slide()

	# Anti-fall-through safety net for outdoor desert terrain & Valley pass handoff seams (catches unbuilt chunks & dune seams)
	var in_pass_seam := in_valley and maxf(absf(global_position.x), absf(global_position.z)) >= 251.5 and DesertMath.is_near_pass(global_position.x, global_position.z, 2.0)
	if ((not in_valley) or in_pass_seam) and (not _in_desert_tunnel) and (not on_asteroid) and global_position.y < 140.0:
		var floor_y := NAN
		var w3d := get_world_3d()
		if w3d:
			var dq := PhysicsRayQueryParameters3D.create(
				Vector3(global_position.x, global_position.y + 18.0, global_position.z),
				Vector3(global_position.x, global_position.y - 2.0, global_position.z),
				4
			)
			var dhit := w3d.direct_space_state.intersect_ray(dq)
			if not dhit.is_empty():
				floor_y = float((dhit["position"] as Vector3).y)
		if is_nan(floor_y):
			floor_y = DesertMath.sample_desert_height(global_position.x, global_position.z)
		if global_position.y < floor_y - 0.12:
			global_position.y = floor_y + 0.04
			if velocity.y < 0.0:
				velocity.y = 0.0

	var horiz_bounds := _get_world_horiz_bounds()
	var bound_trigger := horiz_bounds.x
	var bound_clamp := horiz_bounds.y
	var use_comet_box := (not on_asteroid) and global_position.y >= 300.0
	var horiz_r := Vector2(global_position.x, global_position.z).length()
	var hit_bound := (maxf(absf(global_position.x), absf(global_position.z)) >= bound_trigger) if use_comet_box else (horiz_r >= bound_trigger)
	# Smooth 180-degree turnaround & inward pushback (square +/-520m box at comet belt, radial ocean shoreline below)
	if not deep_underground and not on_asteroid and _boundary_cd <= 0.0 and hit_bound:
		var wall_in := Vector3(
			-signf(global_position.x) if absf(global_position.x) >= bound_trigger else 0.0,
			0.0,
			-signf(global_position.z) if absf(global_position.z) >= bound_trigger else 0.0
		) if use_comet_box else Vector3(-global_position.x, 0.0, -global_position.z)
		if wall_in.length_squared() < 0.01:
			wall_in = Vector3(-global_position.x, 0.0, -global_position.z)
		wall_in = wall_in.normalized()
		var cur_fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
		var target_yaw := _yaw + PI if cur_fwd.dot(wall_in) < -0.25 else atan2(-wall_in.x, -wall_in.z)
		_boundary_start_yaw = _yaw
		_boundary_yaw_delta = wrapf(target_yaw - _yaw, -PI, PI)
		if absf(_boundary_yaw_delta) < 1.2:
			_boundary_yaw_delta = PI
		_boundary_turn_t = _boundary_turn_dur
		_boundary_push_dir = wall_in
		_boundary_cd = 1.6
		world_boundary_triggered.emit()

	if on_asteroid:
		var ar := Vector2(global_position.x, global_position.z).length()
		if ar > ASTEROID_BOUND_R:
			var sc := ASTEROID_BOUND_R / ar
			global_position.x *= sc
			global_position.z *= sc
	elif use_comet_box:
		global_position.x = clampf(global_position.x, -bound_clamp, bound_clamp)
		global_position.z = clampf(global_position.z, -bound_clamp, bound_clamp)
	elif horiz_r > bound_clamp and horiz_r > 0.001:
		var sc_o := bound_clamp / horiz_r
		global_position.x *= sc_o
		global_position.z *= sc_o

	if not deep_underground:
		RenderingServer.global_shader_parameter_set(&"sgt_player_position", global_position)

	# Footsteps & surface awareness (carpet / parquet-stone / water / forest grass)
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var in_complex := absf(global_position.x) < 20.5 and absf(global_position.z) < 9.5
	var on_carpet := ((absf(global_position.x) < 6.4 and absf(global_position.z) < 6.4 and global_position.y > 5.8 and global_position.y < 11.0) or (global_position.y >= 12.6 and absf(global_position.x) < 12.0 and absf(global_position.z) < 7.5))
	var on_stone := deep_underground or in_complex or (absf(global_position.x) < 23.2 and absf(global_position.z) < 12.2 and global_position.y > 5.4)
	if (on_floor or in_water_zone) and horiz_speed > 1.0:
		_step_timer -= delta * (horiz_speed / WALK_SPEED)
		if _step_timer <= 0.0:
			_step_timer = 0.48 if in_deep_water else (0.36 if in_water_zone else 0.42)
			var in_glass := global_position.x < -1180.0 and global_position.z < -1180.0
			var surf := "water" if in_water_zone else ("carpet" if (on_carpet or cloud_idx >= 0) else ("stone" if on_stone else ("crystal" if in_glass else ("sand" if not in_valley else "grass"))))
			AudioSfx.play_step(surf)
		if not in_water_zone and not on_carpet and not on_stone and horiz_speed > 2.2:
			_rustle_timer -= delta
			if _rustle_timer <= 0.0:
				_rustle_timer = randf_range(0.55, 0.95)
				AudioSfx.play_foliage_rustle(randf_range(-0.35, 0.35))
		else:
			_rustle_timer = minf(_rustle_timer, 0.15)
	else:
		_step_timer = 0.08

	# Auto-bounce if stepping onto giant Mushroom Trampoline (-30, y, 8)
	if on_floor and Vector2(global_position.x + 30.0, global_position.z - 8.0).length() < 1.55 and global_position.y < 10.0 and velocity.y < 5.0:
		interact_prop_requested.emit("bounce_shroom")

	if _body_rig:
		var w3d := get_world_3d()
		var sp := w3d.direct_space_state if w3d else null
		var is_targeting := (_targeted_painting_id != "") or (_targeted_prop_id != "")
		var is_dread := deep_underground and global_position.y >= -36.0
		_body_rig.update_pose(delta, _yaw, _pitch, velocity, on_floor, horiz_speed, is_sprinting, _is_gliding, EYE_HEIGHT, sp, [get_rid()], controls_enabled, in_deep_water, is_targeting, is_dread)

	_update_painting_target()
	_prev_phys_pos = global_position
	_has_prev_phys_pos = true


func _is_painting_unobstructed(pn: Node3D) -> bool:
	var cam_pos := _camera.global_position
	var face_pos := pn.global_position + pn.global_transform.basis.z * 0.14
	if (cam_pos - pn.global_position).dot(pn.global_transform.basis.z) < 0.15:
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(cam_pos, face_pos, 5)
	return space.intersect_ray(q).is_empty()


func _update_painting_target() -> void:
	var best_id := ""
	var best_title := ""
	var prop_id := ""
	var prop_title := ""

	# Primary: direct raycast within 4.8m (layer 1 blocks walls; layer 2 detects paintings & interactive props)
	if _ray.is_colliding():
		var col := _ray.get_collider()
		if col and col.has_meta("painting_id"):
			var cand := str(col.get_meta("painting_id"))
			if _casino_room:
				var info_c := _casino_room.get_painting_by_id(cand)
				if not info_c.is_empty() and _is_painting_unobstructed(info_c["node"] as Node3D):
					best_id = cand
		elif col and col.has_meta("interact_id"):
			prop_id = str(col.get_meta("interact_id"))
			prop_title = str(col.get_meta("interact_title", prop_id))

	# Secondary convenience for paintings: standing close inside front hemisphere
	if best_id == "" and prop_id == "" and _casino_room:
		var cam_pos := _camera.global_position
		var cam_fwd := -_camera.global_transform.basis.z
		var best_score := -1.0
		for p in _casino_room.paintings:
			var pn: Node3D = p["node"]
			var to_p := pn.global_position - cam_pos
			var dist := to_p.length()
			if dist <= 3.1:
				var dot := cam_fwd.dot(to_p.normalized())
				if dot > 0.55 and dot > best_score and _is_painting_unobstructed(pn):
					best_score = dot
					best_id = str(p["id"])

	# Top-dome proximity check: standing atop a Flying Saucer near its bright hemisphere also activates it
	if best_id == "" and prop_id == "" and is_on_floor():
		var ufo_col: Node3D = null
		for ci: int in range(get_slide_collision_count()):
			var sc := get_slide_collision(ci)
			if sc.get_normal().y > 0.45:
				var cobj := sc.get_collider()
				if cobj is Node3D and (cobj as Node3D).has_meta("ufo_interact_id"):
					ufo_col = cobj as Node3D
					break
		if ufo_col == null:
			var dhit := move_and_collide(Vector3(0.0, -0.16, 0.0), true)
			if dhit != null and dhit.get_normal().y > 0.45:
				var dc := dhit.get_collider()
				if dc is Node3D and (dc as Node3D).has_meta("ufo_interact_id"):
					ufo_col = dc as Node3D
		if ufo_col != null:
			var cp := ufo_col.global_position
			var xz_d := Vector2(global_position.x - cp.x, global_position.z - cp.z).length()
			if xz_d <= 2.45:
				prop_id = str(ufo_col.get_meta("ufo_interact_id"))
				prop_title = str(ufo_col.get_meta("interact_title", prop_id))

	if best_id != "" and _casino_room:
		var info := _casino_room.get_painting_by_id(best_id)
		best_title = str(info.get("title", best_id))

	if best_id != _targeted_painting_id:
		_targeted_painting_id = best_id
		_targeted_painting_title = best_title
		if best_id != "":
			AudioSfx.play_hover_painting()
		target_painting_changed.emit(best_id, best_title)
		if _casino_room:
			_casino_room.set_highlighted_painting(best_id)

	if prop_id != _targeted_prop_id:
		_targeted_prop_id = prop_id
		_targeted_prop_title = prop_title
		if prop_id != "":
			AudioSfx.play_hover_painting()
		target_prop_changed.emit(prop_id, prop_title)
