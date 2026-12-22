class_name DesertBuggy
extends Node3D

## Free-roaming off-road desert buggy (completely decoupled from rail-locked RaceCarController).
## Uses existing F1 PBR textures, soft contact shadow decal, tire dust GPUParticles3D,
## terrain-normal alignment, salt-flat top-speed bonus, nitro boost, and free mouse look.

signal exit_requested

const MAX_SPEED_SAND := 38.0
const MAX_SPEED_SALT := 58.0
const MAX_SPEED_TURBO := 76.0

var active: bool = false
var turbo_unlocked: bool = false
var _vel: Vector3 = Vector3.ZERO
var _yaw: float = 0.0
var _steer_ang: float = 0.0
var _nitro: float = 100.0
var _airborne: bool = false
var _cam_yaw_off: float = 0.0
var _cam_pitch_off: float = -0.14
var _hood_cam: bool = false
var _cam_idle_t: float = 0.0
var _height_fn: Callable = Callable()
var _peak_speed: float = 0.0

var _cam: Camera3D
var _body_pivot: Node3D
var _wheels: Array[MeshInstance3D] = []
var _dust_fx: GPUParticles3D
var _chassis_mat: StandardMaterial3D
var _blob_shadow: MeshInstance3D
var _interact_body: StaticBody3D


func setup(p_height_fn: Callable) -> void:
	_height_fn = p_height_fn


func _ready() -> void:
	name = "DesertBuggy"
	_build_mesh()
	_cam = Camera3D.new()
	_cam.name = "BuggyCamera"
	_cam.fov = 78.0
	_cam.far = 6500.0
	add_child(_cam)
	_build_dust_fx()
	set_physics_process(false)


func _build_mesh() -> void:
	_body_pivot = Node3D.new()
	add_child(_body_pivot)
	_chassis_mat = PbrMat.make("f1_livery", Color(1.0, 0.56, 0.16), Vector3(1.5, 1.5, 1.0), 0.34, 0.65)
	var carbon := PbrMat.make_shared("f1_carbon", Color(0.24, 0.25, 0.28), Vector3(2.0, 2.0, 1.0), 0.44, 0.55)
	var steel := PbrMat.make_shared("steel_brushed", Color(0.82, 0.85, 0.90), Vector3.ONE, 0.30, 0.90)
	var tire_mat := PbrMat.make_shared("f1_tire", Color(0.20, 0.20, 0.22), Vector3.ONE, 0.86, 0.05)

	# Buggy tub, roll-cage, rear spoiler & headlights
	_add_box(_body_pivot, Vector3(1.85, 0.52, 3.65), Vector3(0.0, 0.72, 0.0), _chassis_mat)
	_add_box(_body_pivot, Vector3(1.42, 0.44, 1.25), Vector3(0.0, 1.08, -0.55), carbon)
	_add_box(_body_pivot, Vector3(1.38, 0.10, 1.55), Vector3(0.0, 1.56, 0.10), steel)
	for px: float in [-0.62, 0.62]:
		_add_box(_body_pivot, Vector3(0.09, 0.78, 0.09), Vector3(px, 1.22, -0.52), steel, Vector3(-18, 0, 0))
		_add_box(_body_pivot, Vector3(0.09, 0.76, 0.09), Vector3(px, 1.22, 0.72), steel, Vector3(14, 0, 0))
	_add_box(_body_pivot, Vector3(1.96, 0.10, 0.48), Vector3(0.0, 1.26, 1.62), _chassis_mat)

	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1.0, 0.96, 0.78)
	lamp_mat.emission_enabled = true; lamp_mat.emission = Color(1.0, 0.92, 0.68); lamp_mat.emission_energy_multiplier = 2.4
	for lx: float in [-0.58, 0.58]:
		_add_box(_body_pivot, Vector3(0.28, 0.16, 0.10), Vector3(lx, 0.80, -1.84), lamp_mat)

	# 4 oversized desert tires
	var wm := CylinderMesh.new(); wm.top_radius = 0.52; wm.bottom_radius = 0.52; wm.height = 0.42; wm.radial_segments = 16; wm.rings = 1
	for wp: Vector3 in [Vector3(-1.08, 0.52, -1.24), Vector3(1.08, 0.52, -1.24), Vector3(-1.12, 0.54, 1.22), Vector3(1.12, 0.54, 1.22)]:
		var w := MeshInstance3D.new()
		w.mesh = wm; w.material_override = tire_mat; w.position = wp; w.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(w)
		_wheels.append(w)

	# Soft contact blob shadow (grounding even at shadows=0)
	var bsm := QuadMesh.new(); bsm.size = Vector2(2.6, 4.3)
	var bs_mat := StandardMaterial3D.new()
	bs_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bs_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bs_mat.albedo_color = Color(0.05, 0.04, 0.03, 0.42)
	_blob_shadow = MeshInstance3D.new()
	_blob_shadow.mesh = bsm; _blob_shadow.material_override = bs_mat
	_blob_shadow.rotation_degrees = Vector3(-90.0, 0.0, 0.0); _blob_shadow.position = Vector3(0.0, 0.08, 0.0)
	add_child(_blob_shadow)

	_interact_body = StaticBody3D.new()
	_interact_body.collision_layer = 2
	_interact_body.collision_mask = 0
	var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(2.5, 1.8, 4.0); cs.shape = bx
	cs.position = Vector3(0.0, 0.9, 0.0); _interact_body.add_child(cs)
	_interact_body.set_meta("interact_id", "desert_enter_buggy")
	_interact_body.set_meta("interact_title", ConfigManager.t("d_buggy_enter"))
	add_child(_interact_body)


func _build_dust_fx() -> void:
	_dust_fx = GPUParticles3D.new()
	_dust_fx.amount = 64
	_dust_fx.lifetime = 0.65
	_dust_fx.emitting = false
	_dust_fx.position = Vector3(0.0, 0.35, 1.85)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 0.35, 1.0)
	pm.spread = 28.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 6.5
	pm.gravity = Vector3(0.0, -1.2, 0.0)
	pm.scale_min = 0.6; pm.scale_max = 2.1
	_dust_fx.process_material = pm
	var dm := SphereMesh.new(); dm.radius = 0.32; dm.height = 0.64; dm.radial_segments = 6; dm.rings = 4
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.albedo_color = Color(0.88, 0.74, 0.52, 0.38)
	dm.material = dmat
	_dust_fx.draw_pass_1 = dm
	add_child(_dust_fx)


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new(); b.size = sz
	mi.mesh = b; mi.material_override = mat; mi.position = pos; mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)


func set_turbo_unlocked(unlocked: bool) -> void:
	turbo_unlocked = unlocked
	if is_instance_valid(_chassis_mat):
		_chassis_mat.albedo_color = Color(1.0, 0.84, 0.22) if unlocked else Color(1.0, 0.56, 0.16)
		_chassis_mat.metallic = 0.90 if unlocked else 0.65


func summon_to(pos: Vector3, yaw: float) -> void:
	_yaw = yaw
	var gy := _sample_y(pos.x, pos.z)
	global_position = Vector3(pos.x, gy, pos.z)
	_vel = Vector3.ZERO
	_airborne = false
	rotation = Vector3(0.0, _yaw, 0.0)


func enter_vehicle() -> void:
	active = true
	_interact_body.collision_layer = 0
	_cam_yaw_off = 0.0
	_cam_pitch_off = -0.14
	_cam.current = true
	set_physics_process(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func exit_vehicle() -> Vector3:
	active = false
	_interact_body.collision_layer = 2
	_cam.current = false
	_dust_fx.emitting = false
	set_physics_process(false)
	AudioSfx.set_race_audio_state(false)
	return global_position + global_transform.basis.x * 2.4 + Vector3(0.0, 0.35, 0.0)


func get_speed() -> float:
	return Vector2(_vel.x, _vel.z).length()


func get_peak_speed() -> float:
	return _peak_speed


func get_nitro() -> float:
	return _nitro


func is_airborne() -> bool:
	return _airborne


func _sample_y(x: float, z: float) -> float:
	return float(_height_fn.call(x, z)) if _height_fn.is_valid() else DesertMath.sample_desert_height(x, z)


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_cam_yaw_off -= event.relative.x * 0.0028
		_cam_pitch_off = clampf(_cam_pitch_off - event.relative.y * 0.0022, -0.65, 0.38)
		_cam_idle_t = 0.0
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_V:
			_hood_cam = not _hood_cam
		elif event.physical_keycode == KEY_E or event.physical_keycode == KEY_ESCAPE:
			exit_requested.emit()


func _physics_process(delta: float) -> void:
	if not active:
		return
	var throttle := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP): throttle += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN): throttle -= 0.72
	var steer := 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT): steer += 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT): steer -= 1.0
	var boost := Input.is_physical_key_pressed(KEY_SHIFT) and throttle > 0.1 and _nitro > 2.0

	var on_salt := DesertMath.is_on_salt_flat(global_position.x, global_position.z)
	var max_spd := (MAX_SPEED_TURBO if turbo_unlocked else MAX_SPEED_SALT) if on_salt else (MAX_SPEED_SAND * (1.28 if turbo_unlocked else 1.0))
	if boost:
		max_spd *= 1.32
		_nitro = maxf(0.0, _nitro - delta * 26.0)
	else:
		_nitro = minf(100.0, _nitro + delta * (14.0 if _airborne else 9.0))

	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var fwd_spd := _vel.dot(fwd)
	var accel := (28.0 if boost else (22.0 if on_salt else 18.0)) * throttle
	fwd_spd += accel * delta
	var drag := 0.90 if on_salt else 1.45
	if absf(throttle) < 0.05:
		fwd_spd *= maxf(0.0, 1.0 - drag * delta)
	fwd_spd = clampf(fwd_spd, -14.0, max_spd)

	var turn_k := clampf(absf(fwd_spd) / 6.5, 0.0, 1.0) * (1.0 if fwd_spd >= -0.1 else -1.0)
	_yaw += steer * 2.05 * turn_k * delta
	_steer_ang = lerpf(_steer_ang, steer * 0.42, clampf(delta * 10.0, 0.0, 1.0))
	fwd = Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var lat := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var lat_v := _vel.dot(lat) * maxf(0.0, 1.0 - (5.8 if on_salt else 4.2) * delta)
	_vel.x = fwd.x * fwd_spd + lat.x * lat_v
	_vel.z = fwd.z * fwd_spd + lat.z * lat_v

	# Move & align cleanly to desert/valley ground height (supports dune jumps!)
	var next_p := global_position + _vel * delta
	var r_vec := Vector2(next_p.x, next_p.z)
	var r_len := maxf(r_vec.length(), 0.001)
	var max_r := DesertMath.coast_radius(r_vec / r_len) + 12.0
	if r_len > max_r:
		var clamped := (r_vec / r_len) * max_r
		next_p.x = clamped.x; next_p.z = clamped.y
		_vel.x *= 0.35; _vel.z *= 0.35

	var gy := _sample_y(next_p.x, next_p.z)
	var g_norm := DesertMath.sample_desert_normal(next_p.x, next_p.z, 2.2) if not DesertMath.is_in_valley_box(next_p.x, next_p.z) else Vector3.UP
	if next_p.y <= gy + 0.25 and _vel.y <= 1.2:
		if _airborne and _vel.y < -5.5:
			AudioSfx.play_car_bump(clampf(-_vel.y / 18.0, 0.2, 0.9))
		next_p.y = gy
		_vel.y = maxf(0.0, fwd.dot(Vector3(g_norm.x, 0.0, g_norm.z)) * -absf(fwd_spd) * 0.45)
		_airborne = false
	else:
		_vel.y -= 17.5 * delta
		_airborne = true
		if next_p.y < gy:
			next_p.y = gy; _vel.y = 0.0; _airborne = false

	global_position = next_p
	var spd_now := Vector2(_vel.x, _vel.z).length()
	_peak_speed = maxf(_peak_speed, spd_now)

	var up_target := Vector3.UP if _airborne else g_norm
	var right_t := fwd.cross(up_target).normalized()
	var fwd_t := up_target.cross(right_t).normalized()
	var t_basis := Basis(right_t, up_target, -fwd_t)
	transform.basis = transform.basis.orthonormalized().slerp(t_basis, clampf(delta * 9.0, 0.0, 1.0))

	for i in range(_wheels.size()):
		_wheels[i].rotate_x(-fwd_spd * delta / 0.52)
		if i < 2:
			_wheels[i].rotation.y = _steer_ang

	_dust_fx.emitting = (not _airborne) and spd_now > 5.0 and not on_salt
	_cam_idle_t += delta
	if _cam_idle_t > 1.8:
		_cam_yaw_off = lerpf(_cam_yaw_off, 0.0, clampf(delta * 2.5, 0.0, 1.0))
	if _hood_cam:
		_cam.position = Vector3(0.0, 1.55, -0.55)
		_cam.rotation = Vector3(_cam_pitch_off * 0.5, _cam_yaw_off, 0.0)
	else:
		var c_yaw := _cam_yaw_off
		var offs := Basis(Vector3.UP, c_yaw) * Vector3(0.0, 3.0 + sin(-_cam_pitch_off) * 3.8, 7.6)
		_cam.position = offs
		_cam.look_at(global_position + Vector3(0.0, 1.25, 0.0), Vector3.UP)

	AudioSfx.set_race_audio_state(true, true, spd_now, absf(throttle), boost, _airborne)


func get_save_state() -> Dictionary:
	return {"pos": global_position, "yaw": _yaw, "turbo": turbo_unlocked, "peak": _peak_speed}


func apply_save_state(st: Dictionary) -> void:
	if st.has("turbo"):
		set_turbo_unlocked(bool(st["turbo"]))
	_peak_speed = float(st.get("peak", 0.0))
	if st.has("pos"):
		summon_to(st["pos"] as Vector3, float(st.get("yaw", 0.0)))
