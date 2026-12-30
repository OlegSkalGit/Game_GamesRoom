class_name RaceCarController
extends Node3D

const RaceTrackScript := preload("res://scripts/world/race_track.gd")
const LAPS_TOTAL := 3
const GRID_START_OFFSET := 6.0

enum Phase { COUNTDOWN = 0, RACING = 1, FINISHED = 2 }

signal exit_car_requested
signal hud_updated(text: String)
signal race_banner_updated(text: String, color: Color, show: bool)
signal race_completed(rank: int, race_time: float)

var _track
var _car_mesh: Node3D
var _body_pivot: Node3D
var _steer_wheel: Node3D
var _fp_wheel_piv: Node3D
var _wheel_pivots: Array = []
var _wheels: Array = []
var _cam: Camera3D
var _active: bool = false

var _phase: int = Phase.COUNTDOWN
var _countdown_t: float = 3.0
var _countdown_step: int = -1
var _banner_hold_t: float = 0.0
var _race_time: float = 0.0
var _finished_rank: int = 0

var _track_idx: int = -1
var _track_s: float = 0.0
var _progress_dist: float = 0.0
var _speed: float = 0.0
var _lat: float = 0.0
var _steer_input: float = 0.0
var _rel_yaw: float = 0.0
var _nitro: float = 100.0
var _lap: int = 1
var _airborne: bool = false
var _air_vel: Vector3 = Vector3.ZERO
var _air_t: float = 0.0
var _air_prev_rel_h: float = 0.0
var _crest_cooldown: float = 0.0
var _bump_sfx_cd: float = 0.0
var _hood_cam: bool = false
var _cam_pos_smooth: Vector3 = Vector3.ZERO
var _cam_up_smooth: Vector3 = Vector3.UP
var _cam_yaw_offset: float = 0.0
var _cam_pitch_offset: float = 0.0
var _cam_look_idle_t: float = 0.0


func _ready() -> void:
	_car_mesh = RaceTrackScript.build_sports_car_mesh(Color(0.14, 0.48, 0.96), true)
	add_child(_car_mesh)
	_body_pivot = _car_mesh.get_meta("body_pivot", null)
	_steer_wheel = _car_mesh.get_meta("steer_wheel", null)
	_wheel_pivots = _car_mesh.get_meta("wheel_pivots", [])
	_wheels = _car_mesh.get_meta("wheels", [])

	_cam = Camera3D.new()
	_cam.name = "RaceCamera"
	_cam.fov = 76.0
	_cam.far = 850.0
	add_child(_cam)

	_fp_wheel_piv = RaceTrackScript.build_f1_wheel_and_hands(Color(0.14, 0.48, 0.96))
	_fp_wheel_piv.name = "CockpitSteerWheelHands"
	_fp_wheel_piv.position = Vector3(0.0, -0.27, -0.42)
	_fp_wheel_piv.rotation_degrees = Vector3(16.0, 0.0, 0.0)
	_fp_wheel_piv.visible = false
	_cam.add_child(_fp_wheel_piv)
	visible = false


func setup(p_track) -> void:
	_track = p_track


func is_airborne() -> bool:
	return _airborne


func get_track_s() -> float:
	return _track_s


func start_race() -> void:
	if _track == null:
		return
	_track.prepare_race_start()
	_track_s = fposmod(float(_track.total_length) - GRID_START_OFFSET, float(_track.total_length))
	var sp: Dictionary = _track.sample_at_s(_track_s)
	_track_idx = int(sp.get("idx", 0))
	_progress_dist = -GRID_START_OFFSET
	_speed = 0.0
	_lat = 0.0
	_steer_input = 0.0
	_rel_yaw = 0.0
	_nitro = 100.0
	_lap = 1
	_airborne = false
	_air_t = 0.0
	_air_prev_rel_h = 0.0
	_crest_cooldown = 0.0
	_bump_sfx_cd = 0.0
	_race_time = 0.0
	_finished_rank = 0

	_phase = Phase.COUNTDOWN
	_countdown_t = 3.0
	_countdown_step = 3
	_banner_hold_t = 0.0

	if _body_pivot:
		_body_pivot.rotation = Vector3.ZERO
	for i: int in range(mini(2, _wheel_pivots.size())):
		(_wheel_pivots[i] as Node3D).rotation.y = 0.0

	global_transform = Transform3D(Basis(sp["right"], sp["up"], -(sp["fwd"] as Vector3)), sp["pos"])
	_cam_pos_smooth = global_position - (sp["fwd"] as Vector3) * 7.6 + (sp["up"] as Vector3) * 2.85
	_cam_up_smooth = sp["up"]
	_cam_yaw_offset = 0.0
	_cam_pitch_offset = 0.0
	_cam_look_idle_t = 0.0
	visible = true
	_active = true
	_track.set_player_driving(true)
	_track.set_traffic_light("red3")
	AudioSfx.play_countdown_beep(false)
	race_banner_updated.emit("3", Color(1.0, 0.28, 0.22), true)
	_cam.current = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func stop_race() -> void:
	_active = false
	visible = false
	_cam.current = false
	if is_instance_valid(_fp_wheel_piv):
		_fp_wheel_piv.visible = false
	AudioSfx.set_race_audio_state(false)
	race_banner_updated.emit("", Color.WHITE, false)
	if _track:
		_track.set_player_driving(false)


func reset_to_track() -> void:
	if _track == null:
		return
	var f: Dictionary = _track.find_closest_frame(global_position, _track_idx)
	_track_s = float(f.get("s", _track_s))
	var sp: Dictionary = _track.sample_at_s(_track_s)
	_track_idx = int(sp.get("idx", 0))
	_lat = 0.0
	_steer_input = 0.0
	_rel_yaw = 0.0
	_speed = 10.0
	_airborne = false
	_air_t = 0.0
	_cam_yaw_offset = 0.0
	_cam_pitch_offset = 0.0
	_cam_look_idle_t = 0.0
	global_transform = Transform3D(Basis(sp["right"], sp["up"], -(sp["fwd"] as Vector3)), sp["pos"])


func _input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventMouseMotion and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"):
		var mm := event as InputEventMouseMotion
		_cam_yaw_offset = clampf(_cam_yaw_offset - mm.relative.x * 0.0026, -deg_to_rad(105.0), deg_to_rad(105.0))
		_cam_pitch_offset = clampf(_cam_pitch_offset - mm.relative.y * 0.0020, -deg_to_rad(24.0), deg_to_rad(30.0))
		_cam_look_idle_t = 1.8
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			if k.physical_keycode == KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				exit_car_requested.emit()
			elif ConfigManager.matches_main_key(k, "reset"):
				get_viewport().set_input_as_handled()
				if _phase == Phase.FINISHED:
					start_race()
				else:
					reset_to_track()
			elif ConfigManager.matches_main_key(k, "camera"):
				_hood_cam = not _hood_cam
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if ConfigManager.matches_joy_event(event, "main", "reset", "main"):
			get_viewport().set_input_as_handled()
			if _phase == Phase.FINISHED:
				start_race()
			else:
				reset_to_track()
		elif ConfigManager.matches_joy_event(event, "main", "camera", "main"):
			_hood_cam = not _hood_cam


func _physics_process(delta: float) -> void:
	if not _active or _track == null:
		return

	if _crest_cooldown > 0.0:
		_crest_cooldown = maxf(0.0, _crest_cooldown - delta)
	if _bump_sfx_cd > 0.0:
		_bump_sfx_cd = maxf(0.0, _bump_sfx_cd - delta)

	if _banner_hold_t > 0.0:
		_banner_hold_t -= delta
		if _banner_hold_t <= 0.0 and _phase == Phase.RACING:
			race_banner_updated.emit("", Color.WHITE, false)
			_track.set_traffic_light("off")

	var j_look := ConfigManager.get_joy_right_stick("main")
	if j_look.length_squared() > 0.001:
		var look_spd := float(ConfigManager.gamepad.get("look_sens", 2.4))
		_cam_yaw_offset = clampf(_cam_yaw_offset - j_look.x * look_spd * delta, -deg_to_rad(105.0), deg_to_rad(105.0))
		_cam_pitch_offset = clampf(_cam_pitch_offset - j_look.y * look_spd * delta, -deg_to_rad(24.0), deg_to_rad(30.0))
		_cam_look_idle_t = 1.8
	var raw_accel := (1.0 if ConfigManager.is_main_held("forward") else 0.0) - (1.0 if ConfigManager.is_main_held("back") else 0.0)
	var trig_a := ConfigManager.get_joy_trigger("main", true) - ConfigManager.get_joy_trigger("main", false)
	if absf(trig_a) > 0.05: raw_accel = clampf(trig_a, -1.0, 1.0)
	var raw_steer := (1.0 if ConfigManager.is_main_held("left") else 0.0) - (1.0 if ConfigManager.is_main_held("right") else 0.0)
	var j_mv := ConfigManager.get_joy_move_vec("main", "main")
	if absf(j_mv.x) > 0.05: raw_steer = clampf(-j_mv.x, -1.0, 1.0)
	_steer_input = move_toward(_steer_input, raw_steer, delta * (4.2 if absf(raw_steer) > 0.1 else 5.8))

	# Countdown 3 -> 2 -> 1 -> GO! synchronized with 3D Start Gantry Traffic Light ("Світлофор")
	if _phase == Phase.COUNTDOWN:
		_countdown_t -= delta
		if _countdown_t <= 2.0 and _countdown_step == 3:
			_countdown_step = 2
			_track.set_traffic_light("red2")
			AudioSfx.play_countdown_beep(false)
			race_banner_updated.emit("2", Color(1.0, 0.45, 0.18), true)
		elif _countdown_t <= 1.0 and _countdown_step == 2:
			_countdown_step = 1
			_track.set_traffic_light("amber1")
			AudioSfx.play_countdown_beep(false)
			race_banner_updated.emit("1", Color(1.0, 0.82, 0.18), true)
		elif _countdown_t <= 0.0:
			_countdown_step = 0
			_phase = Phase.RACING
			_banner_hold_t = 0.95
			_track.set_traffic_light("go")
			_track.set_race_mode("racing")
			AudioSfx.play_countdown_beep(true)
			race_banner_updated.emit(ConfigManager.t("race_go"), Color(0.24, 1.0, 0.48), true)

		# Subtle wheel preview & engine vibration during countdown
		for i: int in range(mini(2, _wheel_pivots.size())):
			(_wheel_pivots[i] as Node3D).rotation.y = _steer_input * 0.42
		if is_instance_valid(_steer_wheel):
			_steer_wheel.rotation.z = _steer_input * 0.68
		if _body_pivot and raw_accel > 0.0:
			_body_pivot.rotation.x = sin(Time.get_ticks_msec() * 0.05) * 0.006
		_update_camera_and_hud(false, false, delta, maxf(raw_accel, 0.0))
		return

	if _phase == Phase.RACING:
		_race_time += delta

	var boosting := (ConfigManager.is_main_held("sprint") or ConfigManager.is_main_held("jump")) and _nitro > 2.0 and raw_accel > 0.0
	if boosting:
		_nitro = maxf(0.0, _nitro - delta * 24.0)
	else:
		_nitro = minf(100.0, _nitro + delta * 14.0)

	var max_fwd := 66.0 if boosting else 49.0

	if not _airborne:
		var sp: Dictionary = _track.sample_at_s(_track_s)
		if sp.is_empty():
			return
		_track_idx = int(sp["idx"])
		var fwd: Vector3 = sp["fwd"]
		var up: Vector3 = sp["up"]
		var in_loop := bool(sp["is_loop"])

		# Hill gravity + Smooth loop magnetic climb traction (zero speed teleporting; works at ANY speed!)
		var slope_weight := 0.10 if in_loop else 0.42
		var slope_g := -fwd.y * 12.5
		if raw_accel > 0.0:
			_speed = move_toward(_speed, max_fwd, (34.0 if boosting else 25.0) * delta)
		elif raw_accel < 0.0:
			_speed = move_toward(_speed, -15.0, 30.0 * delta)
		else:
			_speed = move_toward(_speed, 0.0, 8.5 * delta)
		_speed += slope_g * delta * slope_weight

		if in_loop and raw_accel >= 0.0 and _speed > 0.2 and _speed < 14.0:
			_speed = move_toward(_speed, 14.0, delta * 14.0)

		if bool(sp["is_boost"]) or bool(sp["is_crest_boost"]):
			if _speed < 48.0:
				AudioSfx.play_boost_whoosh()
			_speed = move_toward(_speed, maxf(_speed, 54.0), delta * 45.0)

		# Smooth speed-sensitive bicycle/caster steering
		var max_yaw := lerpf(0.46, 0.26, clampf(absf(_speed) / 58.0, 0.0, 1.0))
		var rev_sign := 1.0 if _speed >= -0.2 else -1.0
		var target_yaw := _steer_input * max_yaw * rev_sign
		_rel_yaw = lerpf(_rel_yaw, target_yaw, clampf(delta * 5.8, 0.0, 1.0))

		var advance := _speed * cos(_rel_yaw) * delta
		var lat_move := -_speed * sin(_rel_yaw) * delta
		var t_len := float(_track.total_length)
		_track_s = fposmod(_track_s + advance, t_len)
		_progress_dist += advance
		_track.player_progress_dist = _progress_dist

		# Anti-cheat continuous 3-lap counting & Finish check
		if _phase == Phase.RACING:
			var cur_lap := mini(LAPS_TOTAL, maxi(1, int(floor(maxf(_progress_dist, 0.0) / t_len)) + 1))
			if cur_lap > _lap and _progress_dist < float(LAPS_TOTAL) * t_len:
				_lap = cur_lap
				AudioSfx.play_race_lap()
				_banner_hold_t = 1.85
				var lap_msg := ConfigManager.t("race_final_lap") if _lap == LAPS_TOTAL else (ConfigManager.t("race_lap") % [_lap, LAPS_TOTAL])
				race_banner_updated.emit(lap_msg, Color(0.98, 0.86, 0.28), true)
			elif _progress_dist >= float(LAPS_TOTAL) * t_len:
				_phase = Phase.FINISHED
				_finished_rank = _compute_rank()
				AudioSfx.play_race_finish()
				race_banner_updated.emit(
					ConfigManager.t("race_finish") % [_finished_rank, _format_time(_race_time)],
					Color(0.32, 1.0, 0.56),
					true
				)
				race_completed.emit(_finished_rank, _race_time)

		var half_w := float(sp["width"]) * 0.5 - 1.25
		_lat += lat_move
		if absf(_lat) > half_w:
			if _bump_sfx_cd <= 0.0 and absf(_speed) > 14.0 and absf(_lat) > half_w + 0.05:
				AudioSfx.play_car_bump(clampf(absf(_speed) / 55.0, 0.25, 0.7), signf(_lat) * 0.65)
				_bump_sfx_cd = 0.28
			_lat = signf(_lat) * half_w
			_rel_yaw = move_toward(_rel_yaw, 0.0, delta * 8.0)
			_speed *= (1.0 - delta * 0.35)

		var col_res: Dictionary = _track.resolve_player_collisions(_track_s, _progress_dist, _lat, _speed, half_w, global_transform.basis.x, _cam.global_position)
		_track_s = float(col_res["s"])
		_progress_dist = float(col_res["progress"])
		_lat = float(col_res["lat"])
		_speed = float(col_res["speed"])
		_track.player_progress_dist = _progress_dist
		var hit_int := float(col_res["hit_intensity"])
		if hit_int > 0.05 and _bump_sfx_cd <= 0.0:
			AudioSfx.play_car_bump(hit_int, float(col_res["hit_pan"]))
			_bump_sfx_cd = 0.22

		_track.player_track_s = _track_s
		_track.player_lat = _lat
		_track.player_speed = _speed

		var sp_next: Dictionary = _track.sample_at_s(_track_s)
		# Tabletop crest jump launches cleanly along the straight chute without sideways bank drift
		if bool(sp_next.get("is_crest_boost", false)) and _speed >= 36.0 and _crest_cooldown <= 0.0:
			_airborne = true
			_air_t = 0.0
			_air_prev_rel_h = 0.25
			_crest_cooldown = 2.4
			var l_fwd: Vector3 = sp_next["fwd"]
			var l_up: Vector3 = sp_next["up"]
			global_position += l_up * 0.16
			var jump_dir := (Basis(l_up, _rel_yaw * 0.35) * l_fwd).normalized()
			_air_vel = jump_dir * _speed + l_up * clampf(_speed * 0.055, 2.4, 3.8)
			_air_vel.y = clampf(_air_vel.y, 4.2, 5.8)
			AudioSfx.play_jump()
		else:
			var n_right: Vector3 = sp_next["right"]
			var n_up: Vector3 = sp_next["up"]
			var n_fwd: Vector3 = sp_next["fwd"]
			var car_pos := (sp_next["pos"] as Vector3) + n_right * _lat
			var sp_r: Dictionary = _track.sample_at_s(fposmod(_track_s - 1.45, t_len))
			var sp_f: Dictionary = _track.sample_at_s(fposmod(_track_s + 1.45, t_len))
			if (sp_f["up"] as Vector3).dot(sp_r["up"] as Vector3) > 0.35:
				var p_r := (sp_r["pos"] as Vector3) + (sp_r["right"] as Vector3) * _lat
				var p_f := (sp_f["pos"] as Vector3) + (sp_f["right"] as Vector3) * _lat
				var chord := p_f - p_r
				if chord.length_squared() > 0.1:
					var fit_fwd := chord.normalized()
					var fit_right := fit_fwd.cross(n_up)
					if fit_right.length_squared() > 0.01:
						fit_right = fit_right.normalized()
						n_fwd = fit_fwd
						n_right = fit_right
						n_up = fit_right.cross(fit_fwd).normalized()
				var sag_lift := maxf(0.0, (((p_r + p_f) * 0.5) - car_pos).dot(n_up))
				var tip_lift := clampf((1.0 - (sp_f["fwd"] as Vector3).dot(sp_r["fwd"] as Vector3)) * 0.45, 0.0, 0.24)
				car_pos += n_up * (0.04 + sag_lift + tip_lift)
			else:
				car_pos += n_up * 0.04
			var car_basis := Basis(n_right, n_up, -n_fwd) * Basis(Vector3.UP, _rel_yaw)
			global_transform = Transform3D(car_basis, car_pos)
	else:
		# Smooth ballistic crest flight landing cleanly back onto the solid tabletop downslope!
		_air_t += delta
		_air_vel.y -= 26.0 * delta
		global_position += _air_vel * delta
		var f_near: Dictionary = _track.find_closest_frame(global_position, _track_idx, false)
		var air_adv := Vector2(_air_vel.x, _air_vel.z).length() * delta
		_progress_dist += air_adv
		_track.player_progress_dist = _progress_dist
		_track_s = float(f_near["s"])
		_track_idx = int(f_near["idx"])
		var f_pos: Vector3 = f_near["pos"]
		var f_up: Vector3 = f_near["up"]
		var f_right: Vector3 = f_near["right"]
		var f_fwd: Vector3 = f_near["fwd"]
		if _air_vel.length_squared() > 4.0:
			var air_f := _air_vel.normalized()
			var air_r := air_f.cross(Vector3.UP)
			if air_r.length_squared() > 0.01:
				air_r = air_r.normalized()
				var air_u := air_r.cross(air_f).normalized()
				global_transform = Transform3D(global_transform.basis.orthonormalized().slerp(Basis(air_r, air_u, -air_f), clampf(delta * 6.0, 0.0, 1.0)), global_position)
		var rel_h: float = (global_position - f_pos).dot(f_up)
		var lat_off: float = (global_position - f_pos).dot(f_right)
		var air_half_w := float(f_near["width"]) * 0.5 - 1.15
		if rel_h < 1.35 and absf(lat_off) > air_half_w and absf(lat_off) <= float(f_near["width"]) * 0.72:
			var excess := lat_off - signf(lat_off) * air_half_w
			global_position -= f_right * excess
			lat_off = signf(lat_off) * air_half_w
		var crossed_deck := (_air_prev_rel_h >= -0.25 and rel_h <= 0.45)
		var fell_inside_deck := (_air_t > 0.16 and rel_h <= 0.45 and rel_h >= -4.8)
		if (crossed_deck or fell_inside_deck) and absf(lat_off) <= float(f_near["width"]) * 0.60 and _air_t > 0.14:
			_airborne = false
			_lat = clampf(lat_off, -air_half_w, air_half_w)
			_speed = clampf(_air_vel.length(), 20.0, 66.0)
			_rel_yaw = 0.0
			global_transform = Transform3D(Basis(f_right, f_up, -f_fwd), f_pos + f_right * _lat + f_up * 0.06)
			AudioSfx.play_player_land(false)
		elif _air_t > 2.4 or global_position.y < -2.0:
			reset_to_track()
		_air_prev_rel_h = rel_h

	# Spin wheels cleanly on +X axle, turn front wheels visibly, apply suspension body roll & pitch
	for w: Node3D in _wheels:
		w.rotate_x(-_speed * delta * 1.9)
	for i: int in range(mini(2, _wheel_pivots.size())):
		(_wheel_pivots[i] as Node3D).rotation.y = _steer_input * 0.42
	if is_instance_valid(_steer_wheel):
		_steer_wheel.rotation.z = _steer_input * 0.68
	if _body_pivot:
		var spd_ratio := clampf(absf(_speed) / 38.0, 0.0, 1.0)
		var target_roll := -_steer_input * 0.075 * spd_ratio
		var target_pitch := (raw_accel * -0.028) if not _airborne else -0.06
		_body_pivot.rotation.z = lerpf(_body_pivot.rotation.z, target_roll, clampf(delta * 9.0, 0.0, 1.0))
		_body_pivot.rotation.x = lerpf(_body_pivot.rotation.x, target_pitch, clampf(delta * 8.0, 0.0, 1.0))

	_update_camera_and_hud(boosting, true, delta, maxf(raw_accel, 0.0))


func _update_camera_and_hud(boosting: bool, allow_speed_fov: bool, delta: float, throttle: float = 0.0) -> void:
	if _cam_look_idle_t > 0.0:
		_cam_look_idle_t = maxf(0.0, _cam_look_idle_t - delta)
	elif absf(_speed) > 6.0:
		_cam_yaw_offset = move_toward(_cam_yaw_offset, 0.0, delta * 1.15)
		_cam_pitch_offset = move_toward(_cam_pitch_offset, 0.0, delta * 0.95)

	var sp_cur: Dictionary = _track.sample_at_s(_track_s) if _track else {}
	var in_loop := bool(sp_cur.get("is_loop", false))
	var basis_now := global_transform.basis
	var cam_fwd := -basis_now.z
	var cam_up := basis_now.y
	var look_fwd := (Basis(cam_up, _cam_yaw_offset) * cam_fwd).normalized()
	var look_right := look_fwd.cross(cam_up)
	if look_right.length_squared() < 0.001:
		look_right = basis_now.x
	else:
		look_right = look_right.normalized()
	look_fwd = (Basis(look_right, _cam_pitch_offset) * look_fwd).normalized()

	if is_instance_valid(_fp_wheel_piv):
		_fp_wheel_piv.visible = _hood_cam
		if _hood_cam:
			var road_vib := sin(Time.get_ticks_msec() * 0.045) * clampf(absf(_speed) / 55.0, 0.0, 1.0) * 0.004
			_fp_wheel_piv.position = Vector3(0.0, -0.27 + road_vib, -0.42 + (0.025 if boosting else 0.0))
			_fp_wheel_piv.rotation = Vector3(deg_to_rad(16.0 - (4.0 if boosting else 0.0)), 0.0, _steer_input * 0.68)
	if _hood_cam:
		var hood_up := look_right.cross(look_fwd).normalized()
		_cam.global_transform = Transform3D(Basis(look_right, hood_up, -look_fwd), global_position + cam_up * 1.48 + cam_fwd * 0.55)
	else:
		var up_lift := 3.18 if in_loop else 2.82
		var cam_pivot := global_position + cam_up * 1.45
		var target_cam_pos := global_position - look_fwd * 7.6 + cam_up * up_lift
		if not in_loop and _track:
			target_cam_pos = _track.get_track_clearance_pos(target_cam_pos, _track_idx, 0.90)
			var space := get_world_3d().direct_space_state if is_inside_tree() else null
			if space:
				var rq := PhysicsRayQueryParameters3D.create(cam_pivot, target_cam_pos, 5)
				var hit := space.intersect_ray(rq)
				if not hit.is_empty():
					var h_pos: Vector3 = hit["position"]
					var h_nrm: Vector3 = hit["normal"]
					target_cam_pos = h_pos + h_nrm * 0.45
					if h_nrm.y > 0.25:
						target_cam_pos.y = maxf(target_cam_pos.y, h_pos.y + 0.55)
		_cam_pos_smooth = _cam_pos_smooth.lerp(target_cam_pos, clampf(delta * 11.5, 0.0, 1.0))
		_cam_up_smooth = _cam_up_smooth.lerp(cam_up, clampf(delta * (10.5 if in_loop else 7.8), 0.0, 1.0)).normalized()
		_cam.global_position = _cam_pos_smooth
		var look_tgt := global_position + look_fwd * 6.8 + _cam_up_smooth * 0.9
		var look_vec := look_tgt - _cam.global_position
		if look_vec.length_squared() > 0.01:
			var dir_n := look_vec.normalized()
			if absf(dir_n.dot(_cam_up_smooth)) < 0.99:
				_cam.look_at(look_tgt, _cam_up_smooth)
	if allow_speed_fov:
		_cam.fov = lerpf(_cam.fov, 88.0 if boosting else clampf(72.0 + absf(_speed) * 0.24, 72.0, 85.0), delta * 6.0)
	else:
		_cam.fov = lerpf(_cam.fov, 74.0, delta * 5.0)

	var rank := _finished_rank if _phase == Phase.FINISHED else _compute_rank()
	var kmh := int(round(absf(_speed) * 3.6))
	hud_updated.emit(ConfigManager.t("race_hud") % [kmh, rank, _track.rivals.size() + 1, _lap, LAPS_TOTAL, _format_time(_race_time), int(round(_nitro))])
	if _track:
		var p_vel := (-global_transform.basis.z * _speed) if not _airborne else _air_vel
		var riv_aud: Array[Dictionary] = _track.get_rivals_audio_info(_cam.global_position, _cam.global_transform.basis.x, p_vel)
		AudioSfx.set_race_audio_state(true, true, _speed, throttle, boosting, _airborne, riv_aud)


func _compute_rank() -> int:
	var rank := 1
	for r in _track.rivals:
		if float(r.get("progress_dist", 0.0)) > _progress_dist:
			rank += 1
	return rank


static func _format_time(sec: float) -> String:
	var total_ds := int(floor(maxf(sec, 0.0) * 10.0))
	var ds := total_ds % 10
	var total_s := total_ds / 10
	var s := total_s % 60
	var m := total_s / 60
	return "%02d:%02d.%d" % [m, s, ds]


func get_save_state() -> Dictionary:
	return {
		"track_s": _track_s,
		"lat": _lat,
		"speed": _speed,
		"steer_input": _steer_input,
		"rel_yaw": _rel_yaw,
		"nitro": _nitro,
		"lap": _lap,
		"phase": _phase,
		"race_time": _race_time,
		"finished_rank": _finished_rank,
		"progress_dist": _progress_dist,
		"airborne": _airborne,
		"air_vel": _air_vel,
		"air_t": _air_t,
		"air_pos": global_position,
		"crest_cooldown": _crest_cooldown,
		"countdown_t": _countdown_t,
		"countdown_step": _countdown_step,
		"banner_hold_t": _banner_hold_t,
		"hood_cam": _hood_cam,
		"cam_yaw": _cam_yaw_offset,
		"cam_pitch": _cam_pitch_offset
	}


func apply_save_state(st: Dictionary) -> void:
	if _track == null:
		return
	_track_s = float(st.get("track_s", 0.0))
	_lat = float(st.get("lat", 0.0))
	_speed = float(st.get("speed", 0.0))
	_steer_input = float(st.get("steer_input", 0.0))
	_rel_yaw = float(st.get("rel_yaw", 0.0))
	_nitro = float(st.get("nitro", 100.0))
	_lap = int(st.get("lap", 1))
	_phase = int(st.get("phase", Phase.RACING))
	_race_time = float(st.get("race_time", 0.0))
	_finished_rank = int(st.get("finished_rank", 0))
	_progress_dist = float(st.get("progress_dist", 0.0))
	_airborne = bool(st.get("airborne", false))
	_air_vel = st.get("air_vel", Vector3.ZERO) as Vector3
	_air_t = float(st.get("air_t", 0.0))
	_crest_cooldown = float(st.get("crest_cooldown", 0.0))
	_countdown_t = float(st.get("countdown_t", 0.0))
	_countdown_step = int(st.get("countdown_step", 0))
	_banner_hold_t = float(st.get("banner_hold_t", 0.0))
	_hood_cam = bool(st.get("hood_cam", false))
	_cam_yaw_offset = float(st.get("cam_yaw", 0.0))
	_cam_pitch_offset = float(st.get("cam_pitch", 0.0))
	_cam_look_idle_t = 1.8 if (absf(_cam_yaw_offset) > 0.01 or absf(_cam_pitch_offset) > 0.01) else 0.0

	var sp: Dictionary = _track.sample_at_s(_track_s)
	if not sp.is_empty():
		_track_idx = int(sp.get("idx", 0))
		var fwd: Vector3 = sp["fwd"]
		var up: Vector3 = sp["up"]
		var right: Vector3 = sp["right"]
		var c_pos: Vector3 = (st.get("air_pos", sp["pos"]) as Vector3) if _airborne else ((sp["pos"] as Vector3) + right * _lat)
		var c_basis := Basis(right, up, -fwd) * Basis(Vector3.UP, _rel_yaw)
		global_transform = Transform3D(c_basis, c_pos)
		_cam_pos_smooth = c_pos - fwd * 7.6 + up * 2.82
		_cam_up_smooth = up

	visible = true
	_active = true
	_track.set_player_driving(true)
	_cam.current = true
	reset_physics_interpolation()
	_cam.reset_physics_interpolation()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_update_camera_and_hud(false, false, 0.016)
	if _phase == Phase.FINISHED:
		race_banner_updated.emit(ConfigManager.t("race_finish") % [_finished_rank, _format_time(_race_time)], Color(0.32, 1.0, 0.56), true)
	else:
		race_banner_updated.emit("", Color.WHITE, false)
