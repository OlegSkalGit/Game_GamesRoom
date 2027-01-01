class_name DesertBuggy
extends Node3D

## Free-roaming off-road desert buggy inspired by open-frame tactical dune buggies.
## Pure procedural geometry using existing PBR textures (0 KB new assets),
## open spaceframe roll-cage, A-arm suspension with coilovers, winch + orange tow strap,
## wedge hood with pins, detailed treaded wheels with deep rims, interior cockpit with
## steering wheel, and soft radial contact shadow.

signal exit_requested
signal valley_entry_blocked
signal jump_landed(dist: float, peak_height: float)

const MAX_SPEED_SAND := 38.0
const MAX_SPEED_SALT := 58.0
const MAX_SPEED_TURBO := 76.0

const FRONT_WHEEL_R := 0.44
const REAR_WHEEL_R := 0.46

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
var _enter_lock_ms: int = 0
var _air_start_pos: Vector3 = Vector3.ZERO
var _air_peak_y: float = 0.0
var _prev_airborne: bool = false

var _cam: Camera3D
var _body_pivot: Node3D
var _wheel_steer_pivots: Array[Node3D] = []
var _wheel_spin_pivots: Array[Node3D] = []
var _wheel_radii: Array[float] = []
var _steer_wheel: Node3D
var _dust_fx: GPUParticles3D
var _chassis_mat: StandardMaterial3D
var _headlights_on: bool = false
var _headlights: Array[SpotLight3D] = []
var _headlight_lamp_mat: StandardMaterial3D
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
	_body_pivot.name = "BodyPivot"
	add_child(_body_pivot)

	# 100% existing PBR textures (0 KB new files). Matte tactical steel default; Gold when Turbo unlocked.
	_chassis_mat = PbrMat.make("steel_brushed", Color(0.34, 0.35, 0.38), Vector3(1.5, 1.5, 1.0), 0.58, 0.28)
	var frame_mat := PbrMat.make_shared("iron_wrought", Color(0.24, 0.25, 0.28), Vector3(2.0, 2.0, 1.0), 0.64, 0.35)
	var carbon := PbrMat.make_shared("iron_wrought", Color(0.16, 0.17, 0.19), Vector3(3.0, 3.0, 1.0), 0.72, 0.22)
	var rim_mat := PbrMat.make_shared("steel_brushed", Color(0.54, 0.56, 0.60), Vector3.ONE, 0.42, 0.52)
	var chrome := PbrMat.make_shared("steel_clean", Color(0.84, 0.87, 0.90), Vector3.ONE, 0.26, 0.68)
	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_color = Color(0.14, 0.14, 0.15)
	tire_mat.roughness = 0.94; tire_mat.metallic = 0.0
	var seat_mat := PbrMat.make_shared("leather_fine", Color(0.14, 0.14, 0.16), Vector3(2.0, 2.0, 1.0), 0.78, 0.04)
	var accent := StandardMaterial3D.new()
	accent.albedo_color = Color(1.0, 0.42, 0.06)
	accent.roughness = 0.46; accent.metallic = 0.12

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.68, 0.82, 0.86, 0.18)
	glass_mat.roughness = 0.06; glass_mat.metallic = 0.22
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_headlight_lamp_mat = StandardMaterial3D.new()
	_headlight_lamp_mat.albedo_color = Color(0.76, 0.78, 0.80)
	_headlight_lamp_mat.roughness = 0.14
	_headlight_lamp_mat.emission_enabled = true
	_headlight_lamp_mat.emission = Color(1.0, 0.92, 0.68)
	_headlight_lamp_mat.emission_energy_multiplier = 0.25

	var amber_mat := StandardMaterial3D.new()
	amber_mat.albedo_color = Color(1.0, 0.56, 0.12)
	amber_mat.emission_enabled = true
	amber_mat.emission = Color(1.0, 0.48, 0.06)
	amber_mat.emission_energy_multiplier = 1.6

	var tail_mat := StandardMaterial3D.new()
	tail_mat.albedo_color = Color(0.95, 0.16, 0.12)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(0.95, 0.12, 0.10)
	tail_mat.emission_energy_multiplier = 2.2

	# 1. Floor tub & transmission tunnel (high clearance above terrain: y = 0.44)
	_add_box(_body_pivot, Vector3(1.48, 0.08, 2.55), Vector3(0.0, 0.44, 0.22), carbon)
	_add_box(_body_pivot, Vector3(0.24, 0.24, 1.85), Vector3(0.0, 0.56, 0.05), carbon)
	# Angled front skid plate protecting nose/winch
	_add_box(_body_pivot, Vector3(0.86, 0.05, 0.72), Vector3(0.0, 0.48, -1.78), rim_mat, Vector3(26, 0, 0))
	# Side rock rails / step sills
	for sx: float in [-0.78, 0.78]:
		_add_tube(_body_pivot, Vector3(sx, 0.44, -0.96), Vector3(sx, 0.44, 1.02), 0.042, frame_mat)
		_add_tube(_body_pivot, Vector3(sx, 0.54, -0.96), Vector3(sx, 0.54, 1.02), 0.032, frame_mat)

	# 2. Front tubular chassis rails, bumper grill & winch with bright orange tow strap
	for sx: float in [-0.46, 0.46]:
		_add_tube(_body_pivot, Vector3(sx, 0.46, -0.95), Vector3(sx, 0.48, -2.06), 0.040, frame_mat)
		_add_tube(_body_pivot, Vector3(sx, 0.86, -0.95), Vector3(sx, 0.86, -2.06), 0.034, frame_mat)
		_add_tube(_body_pivot, Vector3(sx, 0.48, -2.06), Vector3(sx, 0.86, -2.06), 0.036, frame_mat)
		_add_tube(_body_pivot, Vector3(sx, 0.48, -1.55), Vector3(sx, 0.86, -1.55), 0.032, frame_mat)
	for sy: float in [0.48, 0.86]:
		_add_tube(_body_pivot, Vector3(-0.74, sy, -2.06), Vector3(0.74, sy, -2.06), 0.036, frame_mat)
	for sx: float in [-0.74, 0.74]:
		_add_tube(_body_pivot, Vector3(sx, 0.48, -2.06), Vector3(sx, 0.86, -2.06), 0.034, frame_mat)
		_add_tube(_body_pivot, Vector3(sx, 0.86, -2.06), Vector3(sx, 0.90, -0.82), 0.032, frame_mat)
		_add_tube(_body_pivot, Vector3(sx, 0.48, -2.06), Vector3(sx * 0.62, 0.46, -1.12), 0.030, frame_mat)

	# Winch drum + gearbox + fairlead + hanging orange tow hook/strap (signature detail from reference!)
	_add_box(_body_pivot, Vector3(0.46, 0.22, 0.24), Vector3(0.0, 0.68, -1.94), frame_mat)
	_add_cyl(_body_pivot, 0.085, 0.085, 0.26, 12, chrome, Vector3(0.0, 0.68, -1.96), Vector3(0, 0, 90))
	_add_box(_body_pivot, Vector3(0.24, 0.09, 0.06), Vector3(0.0, 0.68, -2.08), chrome)
	_add_box(_body_pivot, Vector3(0.05, 0.26, 0.025), Vector3(0.0, 0.56, -2.11), accent, Vector3(12, 0, 0))
	_add_box(_body_pivot, Vector3(0.075, 0.075, 0.045), Vector3(0.0, 0.43, -2.13), chrome)

	# Recessed twin round headlights + amber turn markers in nose fascia
	_headlights.clear()
	for side_s: float in [-1.0, 1.0]:
		_add_box(_body_pivot, Vector3(0.32, 0.19, 0.16), Vector3(side_s * 0.59, 0.77, -1.96), carbon)
		_add_cyl(_body_pivot, 0.075, 0.075, 0.06, 12, chrome, Vector3(side_s * 0.52, 0.77, -2.04), Vector3(90, 0, 0))
		var lens := _add_cyl(_body_pivot, 0.060, 0.060, 0.065, 12, _headlight_lamp_mat, Vector3(side_s * 0.52, 0.77, -2.05), Vector3(90, 0, 0))
		lens.set_meta("no_batch", true)
		_add_cyl(_body_pivot, 0.042, 0.042, 0.05, 10, amber_mat, Vector3(side_s * 0.67, 0.77, -2.04), Vector3(90, 0, 0))
		var beam := SpotLight3D.new()
		beam.name = "HeadlightL" if side_s < 0.0 else "HeadlightR"
		beam.position = Vector3(side_s * 0.52, 0.80, -2.14)
		beam.rotation_degrees = Vector3(-5.0, 0.0, 0.0)
		beam.light_color = Color(1.0, 0.94, 0.78)
		beam.light_energy = 6.5
		beam.spot_range = 82.0
		beam.spot_angle = 38.0
		beam.spot_attenuation = 0.50
		beam.spot_angle_attenuation = 0.68
		beam.shadow_enabled = false
		beam.visible = false
		_body_pivot.add_child(beam)
		_headlights.append(beam)

	# 3. Sculpted faceted wedge hood with raised center ridge & 4 chrome hood pins
	_build_wedge_hood(_chassis_mat)
	for hx: float in [-0.62, 0.62]:
		_add_cyl(_body_pivot, 0.020, 0.020, 0.045, 8, chrome, Vector3(hx, 0.89, -1.96))
		_add_cyl(_body_pivot, 0.020, 0.020, 0.045, 8, chrome, Vector3(hx, 1.07, -0.96))

	# 4. Angled off-road fenders (flares) tightly joined to chassis with mud flaps
	for sx: float in [-1.0, 1.0]:
		# Front fender flare: flush with hood flank, downward-sloped rear mud guard toward cab sill
		_add_box(_body_pivot, Vector3(0.42, 0.045, 0.76), Vector3(sx * 0.94, 0.95, -1.42), _chassis_mat, Vector3(0, 0, -sx * 6))
		_add_box(_body_pivot, Vector3(0.42, 0.045, 0.40), Vector3(sx * 0.94, 0.82, -0.92), _chassis_mat, Vector3(-42, 0, -sx * 6))
		_add_tube(_body_pivot, Vector3(sx * 0.74, 0.86, -1.42), Vector3(sx * 1.12, 0.93, -1.42), 0.018, frame_mat)
		# Rear quarter panels & rear fender flares sloping cleanly downward toward center sill
		_add_box(_body_pivot, Vector3(0.06, 0.48, 1.08), Vector3(sx * 0.75, 0.80, 1.38), _chassis_mat)
		_add_box(_body_pivot, Vector3(0.44, 0.045, 0.82), Vector3(sx * 0.95, 1.00, 1.40), _chassis_mat, Vector3(0, 0, -sx * 8))
		_add_box(_body_pivot, Vector3(0.44, 0.045, 0.42), Vector3(sx * 0.95, 0.86, 0.86), _chassis_mat, Vector3(44, 0, -sx * 6))
		_add_tube(_body_pivot, Vector3(sx * 0.75, 0.92, 1.40), Vector3(sx * 1.12, 0.98, 1.40), 0.018, frame_mat)

	# 5. Open tubular roll-cage, windshield frame with glass & bolts, rear cargo rack
	# Corner anchor points
	var a_bot_z := -0.82; var a_top_z := -0.62
	var b_bot_z := 0.34;  var b_top_z := 0.42
	var c_bot_z := 1.88;  var c_top_z := 1.72
	for sx: float in [-0.74, 0.74]:
		# A-pillars (windshield)
		_add_tube(_body_pivot, Vector3(sx, 1.09, a_bot_z), Vector3(sx * 0.96, 1.66, a_top_z), 0.036, frame_mat)
		# Open door sill diagonal strut (matches reference frame!)
		_add_tube(_body_pivot, Vector3(sx, 0.44, a_bot_z), Vector3(sx, 1.09, a_bot_z), 0.034, frame_mat)
		_add_tube(_body_pivot, Vector3(sx, 0.44, -0.45), Vector3(sx, 1.09, a_bot_z), 0.026, frame_mat)
		# B-pillars behind seats
		_add_tube(_body_pivot, Vector3(sx, 0.44, b_bot_z), Vector3(sx * 0.96, 1.72, b_top_z), 0.036, frame_mat)
		# Roof longitudinal rails
		_add_tube(_body_pivot, Vector3(sx * 0.96, 1.66, a_top_z), Vector3(sx * 0.96, 1.72, b_top_z), 0.034, frame_mat)
		_add_tube(_body_pivot, Vector3(sx * 0.96, 1.72, b_top_z), Vector3(sx * 0.94, 1.48, c_top_z), 0.032, frame_mat)
		# Rear cargo rail cage & C-pillars
		_add_tube(_body_pivot, Vector3(sx, 1.08, b_bot_z), Vector3(sx, 1.12, c_bot_z), 0.032, frame_mat)
		_add_tube(_body_pivot, Vector3(sx, 1.32, b_bot_z + 0.08), Vector3(sx * 0.95, 1.34, c_bot_z - 0.06), 0.026, frame_mat)
		_add_tube(_body_pivot, Vector3(sx, 0.56, c_bot_z), Vector3(sx * 0.94, 1.48, c_top_z), 0.032, frame_mat)
		_add_tube(_body_pivot, Vector3(sx, 0.56, 1.10), Vector3(sx, 1.34, 1.56), 0.024, frame_mat)
		# Side lower hip bars connecting B-pillar to rear cargo
		_add_tube(_body_pivot, Vector3(sx, 0.54, b_bot_z), Vector3(sx, 0.56, c_bot_z), 0.030, frame_mat)

	# Cross roof bars & rear cross braces
	_add_tube(_body_pivot, Vector3(-0.71, 1.66, a_top_z), Vector3(0.71, 1.66, a_top_z), 0.034, frame_mat)
	_add_tube(_body_pivot, Vector3(-0.72, 1.09, a_bot_z), Vector3(0.72, 1.09, a_bot_z), 0.032, frame_mat)
	_add_tube(_body_pivot, Vector3(-0.71, 1.72, b_top_z), Vector3(0.71, 1.72, b_top_z), 0.034, frame_mat)
	_add_tube(_body_pivot, Vector3(-0.70, 1.48, c_top_z), Vector3(0.70, 1.48, c_top_z), 0.030, frame_mat)
	_add_tube(_body_pivot, Vector3(-0.74, 0.56, c_bot_z), Vector3(0.74, 0.56, c_bot_z), 0.034, frame_mat)
	_add_tube(_body_pivot, Vector3(-0.72, 1.12, c_bot_z), Vector3(0.72, 1.12, c_bot_z), 0.030, frame_mat)
	# Rear X-brace behind seats
	_add_tube(_body_pivot, Vector3(-0.71, 1.72, b_top_z), Vector3(0.74, 0.62, b_bot_z), 0.024, frame_mat)
	_add_tube(_body_pivot, Vector3(0.71, 1.72, b_top_z), Vector3(-0.74, 0.62, b_bot_z), 0.024, frame_mat)

	# Windshield tinted glass panel + subtle perimeter rivets
	var ws_mid := Vector3(0.0, 1.375, (a_bot_z + a_top_z) * 0.5)
	var ws_len := Vector2(a_top_z - a_bot_z, 1.66 - 1.09).length()
	var ws_tilt := rad_to_deg(atan2(a_top_z - a_bot_z, 1.66 - 1.09))
	_add_box(_body_pivot, Vector3(1.42, ws_len - 0.04, 0.022), ws_mid, glass_mat, Vector3(ws_tilt, 0, 0), false)
	for ri in range(6):
		var rx := lerpf(-0.60, 0.60, float(ri) / 5.0)
		_add_cyl(_body_pivot, 0.014, 0.014, 0.055, 6, chrome, Vector3(rx, 1.66, a_top_z - 0.02), Vector3(90, 0, 0))
		_add_cyl(_body_pivot, 0.014, 0.014, 0.055, 6, chrome, Vector3(rx, 1.11, a_bot_z - 0.02), Vector3(90, 0, 0))

	# 6. Open cockpit interior: dash, steering wheel, shifter, 2 bucket seats + orange harnesses
	_add_box(_body_pivot, Vector3(1.38, 0.22, 0.34), Vector3(0.0, 0.96, -0.72), carbon)
	_add_box(_body_pivot, Vector3(0.46, 0.14, 0.06), Vector3(-0.36, 1.04, -0.58), rim_mat)
	# Animated steering wheel pivot (left seat)
	_steer_wheel = Node3D.new()
	_steer_wheel.position = Vector3(-0.36, 0.96, -0.44)
	_steer_wheel.rotation_degrees = Vector3(-24, 0, 0)
	_body_pivot.add_child(_steer_wheel)
	_add_cyl(_steer_wheel, 0.026, 0.026, 0.24, 8, rim_mat, Vector3(0, 0, -0.10), Vector3(90, 0, 0))
	var sw_rim := TorusMesh.new(); sw_rim.inner_radius = 0.155; sw_rim.outer_radius = 0.185; sw_rim.rings = 16; sw_rim.ring_segments = 8
	var sw_mi := MeshInstance3D.new(); sw_mi.mesh = sw_rim; sw_mi.material_override = seat_mat; sw_mi.rotation_degrees = Vector3(90, 0, 0)
	_steer_wheel.add_child(sw_mi)
	for sp_a: float in [0.0, 120.0, 240.0]:
		var sp := MeshInstance3D.new(); var spb := BoxMesh.new(); spb.size = Vector3(0.032, 0.16, 0.018)
		sp.mesh = spb; sp.material_override = rim_mat
		sp.rotation_degrees = Vector3(0, 0, sp_a)
		sp.position = Vector3(-sin(deg_to_rad(sp_a)) * 0.08, cos(deg_to_rad(sp_a)) * 0.08, 0)
		_steer_wheel.add_child(sp)
	# Gear shifter
	_add_tube(_body_pivot, Vector3(0.0, 0.68, -0.18), Vector3(0.0, 0.96, -0.10), 0.016, chrome)
	var knob := SphereMesh.new(); knob.radius = 0.034; knob.height = 0.068; knob.radial_segments = 8; knob.rings = 6
	var km := MeshInstance3D.new(); km.mesh = knob; km.material_override = accent; km.position = Vector3(0.0, 0.97, -0.09); _body_pivot.add_child(km)

	for sx: float in [-0.36, 0.36]:
		# Bucket seat cushion, bolsters, high backrest, headrest & dual orange harness straps
		_add_box(_body_pivot, Vector3(0.46, 0.12, 0.48), Vector3(sx, 0.60, 0.06), seat_mat)
		_add_box(_body_pivot, Vector3(0.44, 0.72, 0.11), Vector3(sx, 0.98, 0.25), seat_mat, Vector3(-12, 0, 0))
		_add_box(_body_pivot, Vector3(0.24, 0.20, 0.11), Vector3(sx, 1.40, 0.31), seat_mat, Vector3(-8, 0, 0))
		for bx: float in [-0.21, 0.21]:
			_add_box(_body_pivot, Vector3(0.06, 0.32, 0.18), Vector3(sx + bx, 0.88, 0.18), seat_mat)
		for hx: float in [-0.11, 0.11]:
			_add_box(_body_pivot, Vector3(0.055, 0.56, 0.025), Vector3(sx + hx, 1.00, 0.18), accent, Vector3(-12, 0, 0), false)

	# 7. Rear engine block, radiator box, expedition cargo pack, dual exhaust & tail lights
	_add_box(_body_pivot, Vector3(0.84, 0.44, 0.82), Vector3(0.0, 0.72, 1.24), carbon)
	_add_box(_body_pivot, Vector3(0.92, 0.34, 0.12), Vector3(0.0, 0.96, 1.72), rim_mat)
	# Rear cargo jerrycan & tool case tucked behind B-pillars
	_add_box(_body_pivot, Vector3(0.36, 0.32, 0.22), Vector3(-0.36, 1.12, 0.72), accent)
	_add_box(_body_pivot, Vector3(0.56, 0.28, 0.40), Vector3(0.24, 1.08, 0.74), frame_mat)
	# Dual exhaust pipes protruding aft
	for ex: float in [-0.36, 0.36]:
		_add_tube(_body_pivot, Vector3(ex, 0.62, 1.60), Vector3(ex * 1.12, 0.58, 2.02), 0.044, chrome)
		_add_cyl(_body_pivot, 0.055, 0.055, 0.06, 10, carbon, Vector3(ex * 1.12, 0.58, 2.03), Vector3(90, 0, 0))
	# Round red taillights
	for tx: float in [-0.58, 0.58]:
		_add_cyl(_body_pivot, 0.065, 0.065, 0.06, 10, chrome, Vector3(tx, 0.88, 1.91), Vector3(90, 0, 0))
		_add_cyl(_body_pivot, 0.052, 0.052, 0.066, 10, tail_mat, Vector3(tx, 0.88, 1.92), Vector3(90, 0, 0))

	# Rear-mounted tilted spare wheel (gives authentic Baja / Dakar silhouette!)
	var sp_piv := Node3D.new()
	sp_piv.position = Vector3(0.0, 1.32, 1.48)
	sp_piv.rotation_degrees = Vector3(58, 0, 0)
	_body_pivot.add_child(sp_piv)
	_build_wheel_visual(sp_piv, 0.40, 0.26, tire_mat, rim_mat, chrome, false)

	# 8. Open A-arm suspension, coilover shocks & 4 detailed steer/spin off-road wheels
	var w_specs := [
		{"pos": Vector3(-1.06, FRONT_WHEEL_R, -1.42), "r": FRONT_WHEEL_R, "w": 0.30, "front": true, "side": -1.0},
		{"pos": Vector3(1.06, FRONT_WHEEL_R, -1.42), "r": FRONT_WHEEL_R, "w": 0.30, "front": true, "side": 1.0},
		{"pos": Vector3(-1.08, REAR_WHEEL_R, 1.40), "r": REAR_WHEEL_R, "w": 0.34, "front": false, "side": -1.0},
		{"pos": Vector3(1.08, REAR_WHEEL_R, 1.40), "r": REAR_WHEEL_R, "w": 0.34, "front": false, "side": 1.0},
	]
	_wheel_steer_pivots.clear()
	_wheel_spin_pivots.clear()
	_wheel_radii.clear()
	for ws: Dictionary in w_specs:
		var wp: Vector3 = ws["pos"]
		var sx: float = float(ws["side"])
		var wz := wp.z
		var wr := float(ws["r"])
		var ww := float(ws["w"])
		# Upper & lower A-arm wishbones linking chassis to wheel hub
		var chassis_x := sx * 0.44
		var hub_x := wp.x - sx * 0.14
		_add_tube(_body_pivot, Vector3(chassis_x, 0.48, wz - 0.22), Vector3(hub_x, wr - 0.08, wz), 0.024, frame_mat)
		_add_tube(_body_pivot, Vector3(chassis_x, 0.48, wz + 0.22), Vector3(hub_x, wr - 0.08, wz), 0.024, frame_mat)
		_add_tube(_body_pivot, Vector3(chassis_x, 0.72, wz - 0.18), Vector3(hub_x, wr + 0.10, wz), 0.020, frame_mat)
		_add_tube(_body_pivot, Vector3(chassis_x, 0.72, wz + 0.18), Vector3(hub_x, wr + 0.10, wz), 0.020, frame_mat)
		# Angled coilover shock absorber (chrome damper shaft + bright orange spring rings)
		var sh_top := Vector3(sx * 0.50, 0.90, wz)
		var sh_bot := Vector3(sx * 0.80, wr - 0.02, wz)
		_add_tube(_body_pivot, sh_top, sh_bot, 0.020, chrome)
		for ci in range(4):
			var ct := lerpf(0.22, 0.74, float(ci) / 3.0)
			var cp := sh_top.lerp(sh_bot, ct)
			_add_cyl(_body_pivot, 0.052, 0.052, 0.036, 10, accent, cp, Vector3(0, 0, sx * 32))

		# Separate steer (Y) & spin (X) pivots so wheel rolling and turning never fight each other!
		var steer_piv := Node3D.new()
		steer_piv.position = wp
		add_child(steer_piv)
		var spin_piv := Node3D.new()
		steer_piv.add_child(spin_piv)
		_build_wheel_visual(spin_piv, wr, ww, tire_mat, rim_mat, chrome, true)
		_wheel_steer_pivots.append(steer_piv)
		_wheel_spin_pivots.append(spin_piv)
		_wheel_radii.append(wr)

	# 9. Soft radial oval contact shadow (no ugly hard black rectangle!)
	var sh_tex := _make_radial_shadow_tex()
	var bsm := QuadMesh.new(); bsm.size = Vector2(2.85, 4.9)
	var bs_mat := StandardMaterial3D.new()
	bs_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bs_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bs_mat.albedo_texture = sh_tex
	bs_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.56)
	_blob_shadow = MeshInstance3D.new()
	_blob_shadow.mesh = bsm; _blob_shadow.material_override = bs_mat
	_blob_shadow.rotation_degrees = Vector3(-90.0, 0.0, 0.0); _blob_shadow.position = Vector3(0.0, 0.04, 0.0)
	add_child(_blob_shadow)

	# Batch static buggy chassis, steering wheel, spare wheel, and rolling wheels (349 -> ~25 draw calls!)
	DesertHubBase.batch_static_meshes(_body_pivot, [_steer_wheel, sp_piv])
	DesertHubBase.batch_static_meshes(_steer_wheel)
	DesertHubBase.batch_static_meshes(sp_piv)
	for spin_p: Node3D in _wheel_spin_pivots:
		DesertHubBase.batch_static_meshes(spin_p)
	for vis_root: Node3D in [_body_pivot] + _wheel_spin_pivots:
		for ch in vis_root.find_children("*", "MeshInstance3D", true, false):
			(ch as MeshInstance3D).visibility_range_end = 420.0

	_interact_body = StaticBody3D.new()
	_interact_body.collision_layer = 2
	_interact_body.collision_mask = 0
	var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(2.4, 1.9, 4.3); cs.shape = bx
	cs.position = Vector3(0.0, 0.95, 0.0); _interact_body.add_child(cs)
	_interact_body.set_meta("interact_id", "desert_enter_buggy")
	_interact_body.set_meta("interact_title", ConfigManager.t("d_buggy_enter"))
	add_child(_interact_body)


func _build_wedge_hood(mat: Material) -> void:
	# Sloped faceted tactical hood matching reference silhouette (wider lower flanks + raised center ridge)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_f := -2.04
	var z_b := -0.82
	var pts := {
		"fl": Vector3(-0.75, 0.86, z_f),
		"fr": Vector3(0.75, 0.86, z_f),
		"fcl": Vector3(-0.32, 0.90, z_f),
		"fcr": Vector3(0.32, 0.90, z_f),
		"bl": Vector3(-0.75, 1.04, z_b),
		"br": Vector3(0.75, 1.04, z_b),
		"bcl": Vector3(-0.38, 1.14, z_b),
		"bcr": Vector3(0.38, 1.14, z_b),
		"flb": Vector3(-0.75, 0.78, z_f),
		"frb": Vector3(0.75, 0.78, z_f),
		"blb": Vector3(-0.75, 0.94, z_b),
		"brb": Vector3(0.75, 0.94, z_b),
	}
	var add_quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		# Godot front-face winding is CW (a,b,c,d); outward normal is (d-a).cross(b-a)
		var n := (d - a).cross(b - a).normalized()
		st.set_normal(n); st.set_uv(Vector2(0, 0)); st.add_vertex(a)
		st.set_normal(n); st.set_uv(Vector2(1, 0)); st.add_vertex(b)
		st.set_normal(n); st.set_uv(Vector2(1, 1)); st.add_vertex(c)
		st.set_normal(n); st.set_uv(Vector2(0, 0)); st.add_vertex(a)
		st.set_normal(n); st.set_uv(Vector2(1, 1)); st.add_vertex(c)
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(d)
	# Top 3 facets + front nose bevel + left/right skirt panels
	add_quad.call(pts["fcl"], pts["fcr"], pts["bcr"], pts["bcl"])
	add_quad.call(pts["fl"], pts["fcl"], pts["bcl"], pts["bl"])
	add_quad.call(pts["fcr"], pts["fr"], pts["br"], pts["bcr"])
	add_quad.call(pts["flb"], pts["frb"], pts["fr"], pts["fl"])
	add_quad.call(pts["blb"], pts["flb"], pts["fl"], pts["bl"])
	add_quad.call(pts["frb"], pts["brb"], pts["br"], pts["fr"])
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_body_pivot.add_child(mi)


func _build_wheel_visual(parent: Node3D, radius: float, width: float, tire_mat: Material, rim_mat: Material, chrome: Material, with_brake: bool) -> void:
	# Main rubber tire barrel (axis along local X)
	var tm := CylinderMesh.new()
	tm.top_radius = radius - 0.024
	tm.bottom_radius = radius - 0.024
	tm.height = width
	tm.radial_segments = 18
	tm.rings = 1
	var tire_mi := MeshInstance3D.new()
	tire_mi.mesh = tm
	tire_mi.material_override = tire_mat
	tire_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	tire_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(tire_mi)

	# 14 chunky off-road tread lug blocks wrapped around tire circumference
	var lug_m := BoxMesh.new()
	lug_m.size = Vector3(width * 0.94, 0.048, 0.095)
	for li in range(14):
		var a := float(li) * TAU / 14.0
		var lug := MeshInstance3D.new()
		lug.mesh = lug_m
		lug.material_override = tire_mat
		lug.position = Vector3(0.0, cos(a) * (radius - 0.015), sin(a) * (radius - 0.015))
		lug.rotation_degrees = Vector3(rad_to_deg(a), 0.0, 0.0)
		parent.add_child(lug)

	# Exposed deep-dish steel rims outside tire sidewall + 6 sculpted spokes + hub + 5 lug bolts
	var rim_r := radius * 0.56
	var disc_m := CylinderMesh.new()
	disc_m.top_radius = rim_r * 0.86
	disc_m.bottom_radius = rim_r * 0.86
	disc_m.height = width + 0.012
	disc_m.radial_segments = 16
	disc_m.rings = 1
	var disc_mi := MeshInstance3D.new()
	disc_mi.mesh = disc_m
	disc_mi.material_override = StandardMaterial3D.new()
	(disc_mi.material_override as StandardMaterial3D).albedo_color = Color(0.08, 0.08, 0.10)
	(disc_mi.material_override as StandardMaterial3D).roughness = 0.72
	disc_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	parent.add_child(disc_mi)

	var tor := TorusMesh.new()
	tor.inner_radius = rim_r * 0.78
	tor.outer_radius = rim_r
	tor.rings = 16
	tor.ring_segments = 6
	var spk_m := BoxMesh.new()
	spk_m.size = Vector3(0.036, rim_r * 1.62, 0.068)
	var lug_nut_m := CylinderMesh.new()
	lug_nut_m.top_radius = 0.018; lug_nut_m.bottom_radius = 0.018; lug_nut_m.height = 0.04; lug_nut_m.radial_segments = 6

	for sx: float in [-1.0, 1.0]:
		var face_x := sx * (width * 0.50 + 0.010)
		var ring := MeshInstance3D.new()
		ring.mesh = tor
		ring.material_override = rim_mat
		ring.position = Vector3(face_x, 0.0, 0.0)
		ring.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		parent.add_child(ring)
		for si in range(3):
			var spk := MeshInstance3D.new()
			spk.mesh = spk_m
			spk.material_override = rim_mat
			spk.position = Vector3(face_x + sx * 0.004, 0.0, 0.0)
			spk.rotation_degrees = Vector3(float(si) * 60.0, 0.0, 0.0)
			parent.add_child(spk)
		for ni in range(5):
			var na := float(ni) * TAU / 5.0
			var nm := MeshInstance3D.new()
			nm.mesh = lug_nut_m; nm.material_override = chrome
			nm.position = Vector3(face_x + sx * 0.024, cos(na) * 0.095, sin(na) * 0.095)
			nm.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			parent.add_child(nm)

	# Chrome center cap
	var cap_m := CylinderMesh.new(); cap_m.top_radius = 0.064; cap_m.bottom_radius = 0.068; cap_m.height = width + 0.065; cap_m.radial_segments = 10
	var cap_mi := MeshInstance3D.new(); cap_mi.mesh = cap_m; cap_mi.material_override = rim_mat; cap_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	parent.add_child(cap_mi)

	if with_brake:
		var br_m := CylinderMesh.new(); br_m.top_radius = rim_r * 0.68; br_m.bottom_radius = rim_r * 0.68; br_m.height = 0.035; br_m.radial_segments = 14
		var br_mi := MeshInstance3D.new(); br_mi.mesh = br_m; br_mi.material_override = chrome
		br_mi.position = Vector3(0.0, 0.0, 0.0)
		br_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		parent.add_child(br_mi)


func _make_radial_shadow_tex() -> ImageTexture:
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var u := (float(x) / float(sz - 1)) * 2.0 - 1.0
			var v := (float(y) / float(sz - 1)) * 2.0 - 1.0
			var d := sqrt(u * u * 1.15 + v * v * 1.02)
			var a := clampf(pow(maxf(0.0, 1.0 - d), 1.8), 0.0, 1.0) * 0.92
			img.set_pixel(x, y, Color(0.02, 0.02, 0.03, a))
	return ImageTexture.create_from_image(img)


func _build_dust_fx() -> void:
	_dust_fx = GPUParticles3D.new()
	_dust_fx.amount = 64
	_dust_fx.lifetime = 0.65
	_dust_fx.emitting = false
	_dust_fx.position = Vector3(0.0, 0.35, 1.95)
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


func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, shadow: bool = true) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new(); b.size = sz
	mi.mesh = b; mi.material_override = mat; mi.position = pos; mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _add_cyl(parent: Node3D, rt: float, rb: float, h: float, segs: int, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new(); c.top_radius = rt; c.bottom_radius = rb; c.height = h; c.radial_segments = segs; c.rings = 1
	mi.mesh = c; mi.material_override = mat; mi.position = pos; mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_tube(parent: Node3D, p0: Vector3, p1: Vector3, r: float, mat: Material) -> void:
	var diff := p1 - p0
	var ln := diff.length()
	if ln < 0.005:
		return
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new(); c.top_radius = r; c.bottom_radius = r; c.height = ln; c.radial_segments = 8; c.rings = 1
	mi.mesh = c; mi.material_override = mat
	mi.position = (p0 + p1) * 0.5
	var dir := diff / ln
	var up_ref := Vector3.FORWARD if absf(dir.dot(Vector3.UP)) > 0.98 else Vector3.UP
	mi.look_at_from_position((p0 + p1) * 0.5, p1, up_ref)
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)


func set_turbo_unlocked(unlocked: bool) -> void:
	turbo_unlocked = unlocked
	if is_instance_valid(_chassis_mat):
		_chassis_mat.albedo_color = Color(1.0, 0.74, 0.18) if unlocked else Color(0.34, 0.35, 0.38)
		_chassis_mat.metallic = 0.58 if unlocked else 0.28
		_chassis_mat.roughness = 0.32 if unlocked else 0.58


func summon_to(pos: Vector3, yaw: float) -> void:
	_yaw = yaw
	var gy := _sample_y(pos.x, pos.z)
	global_position = Vector3(pos.x, gy, pos.z)
	_vel = Vector3.ZERO
	_airborne = false
	rotation = Vector3(0.0, _yaw, 0.0)


func enter_vehicle() -> void:
	active = true
	_enter_lock_ms = Time.get_ticks_msec() + 320
	_interact_body.collision_layer = 0
	_cam_yaw_off = 0.0
	_cam_pitch_off = -0.14
	_cam.current = true
	_sync_headlights()
	set_physics_process(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func exit_vehicle() -> Vector3:
	active = false
	_interact_body.collision_layer = 2
	_cam.current = false
	_dust_fx.emitting = false
	set_physics_process(false)
	AudioSfx.set_race_audio_state(false)
	var ep := global_position + global_transform.basis.x * 2.4 + Vector3(0.0, 0.35, 0.0)
	var gy := _sample_y(ep.x, ep.z, global_position.y)
	ep.y = maxf(ep.y, gy + 0.15)
	return ep


func get_speed() -> float:
	return Vector2(_vel.x, _vel.z).length()


func get_peak_speed() -> float:
	return _peak_speed


func get_nitro() -> float:
	return _nitro


func is_airborne() -> bool:
	return _airborne


func is_headlights_on() -> bool:
	return _headlights_on


func set_headlights_enabled(on: bool) -> void:
	_headlights_on = on
	_sync_headlights()


func _sync_headlights() -> void:
	var cast_sh := _headlights_on and int(ConfigManager.graphics.get("shadows", 1)) >= 2
	for i in range(_headlights.size()):
		var beam := _headlights[i]
		if is_instance_valid(beam):
			beam.visible = _headlights_on
			beam.shadow_enabled = cast_sh and i == 0
	if is_instance_valid(_headlight_lamp_mat):
		_headlight_lamp_mat.albedo_color = Color(1.0, 0.96, 0.82) if _headlights_on else Color(0.76, 0.78, 0.80)
		_headlight_lamp_mat.emission_energy_multiplier = 3.6 if _headlights_on else 0.25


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


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_cam_yaw_off -= event.relative.x * 0.0028
		_cam_pitch_off = clampf(_cam_pitch_off - event.relative.y * 0.0022, -0.65, 0.38)
		_cam_idle_t = 0.0
	elif event is InputEventKey and event.pressed and not event.echo:
		if ConfigManager.matches_main_key(event, "camera"):
			_hood_cam = not _hood_cam
		elif ConfigManager.matches_main_key(event, "lantern"):
			get_viewport().set_input_as_handled()
			set_headlights_enabled(not _headlights_on)
		elif ConfigManager.matches_main_key(event, "interact") or event.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if Time.get_ticks_msec() < _enter_lock_ms:
				return
			exit_requested.emit()
	elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if ConfigManager.matches_joy_event(event, "main", "camera", "main"):
			_hood_cam = not _hood_cam
		elif ConfigManager.matches_joy_event(event, "main", "lantern", "main"):
			get_viewport().set_input_as_handled()
			set_headlights_enabled(not _headlights_on)
		elif ConfigManager.matches_joy_event(event, "main", "interact", "main"):
			get_viewport().set_input_as_handled()
			if Time.get_ticks_msec() < _enter_lock_ms:
				return
			exit_requested.emit()


func _physics_process(delta: float) -> void:
	if not active:
		return
	var j_look := ConfigManager.get_joy_right_stick("main")
	if j_look.length_squared() > 0.001:
		var look_spd := float(ConfigManager.gamepad.get("look_sens", 2.4))
		_cam_yaw_off -= j_look.x * look_spd * delta
		_cam_pitch_off = clampf(_cam_pitch_off - j_look.y * look_spd * delta, -0.65, 0.38)
		_cam_idle_t = 0.0
	var throttle := 0.0
	if ConfigManager.is_main_held("forward"): throttle += 1.0
	if ConfigManager.is_main_held("back"): throttle -= 0.72
	var trig_t := ConfigManager.get_joy_trigger("main", true) - ConfigManager.get_joy_trigger("main", false) * 0.72
	if absf(trig_t) > 0.05: throttle = clampf(trig_t, -0.72, 1.0)
	var steer := 0.0
	if ConfigManager.is_main_held("left"): steer += 1.0
	if ConfigManager.is_main_held("right"): steer -= 1.0
	var j_mv := ConfigManager.get_joy_move_vec("main", "main")
	if absf(j_mv.x) > 0.05: steer = clampf(-j_mv.x, -1.0, 1.0)
	var boost := ConfigManager.is_main_held("sprint") and throttle > 0.1 and _nitro > 2.0

	var on_salt := DesertMath.is_on_salt_flat(global_position.x, global_position.z)
	var max_spd := (MAX_SPEED_TURBO if turbo_unlocked else MAX_SPEED_SALT) if on_salt else (MAX_SPEED_SAND * (1.28 if turbo_unlocked else 1.0))
	if boost:
		max_spd *= 1.32
		_nitro = maxf(0.0, _nitro - delta * 26.0)
	else:
		_nitro = minf(100.0, _nitro + delta * (14.0 if _airborne else 9.0))

	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var fwd_spd := _vel.dot(fwd)
	if not _airborne:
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
	else:
		# Lock steering & horizontal thrust completely in midair (no turning mid-jump!)
		_steer_ang = lerpf(_steer_ang, 0.0, clampf(delta * 6.0, 0.0, 1.0))

	# Move & align cleanly to desert/valley ground height (supports dune jumps!)
	var next_p := global_position + _vel * delta
	# Auto-dismount when attempting to drive into the central Valley box (prevents Valley fall-through!)
	var d_cur := maxf(absf(global_position.x), absf(global_position.z))
	var d_next := maxf(absf(next_p.x), absf(next_p.z))
	if d_next < 252.0 and d_next < d_cur:
		_vel = Vector3.ZERO
		if d_cur >= 250.5:
			var push_out := Vector2(global_position.x, global_position.z).normalized() * 2.2
			global_position.x += push_out.x
			global_position.z += push_out.y
		valley_entry_blocked.emit()
		return
	# Solid horizontal obstacle collision (trees, cacti, cairns, posts, buildings, rocks, camels)
	if is_inside_tree() and get_world_3d():
		var space := get_world_3d().direct_space_state
		var start_p := Vector3(global_position.x, global_position.y + 1.42, global_position.z)
		var move_v := Vector3(next_p.x - global_position.x, 0.0, next_p.z - global_position.z)
		var sq := PhysicsShapeQueryParameters3D.new()
		var sp := SphereShape3D.new(); sp.radius = 1.28
		sq.shape = sp
		sq.collision_mask = 1
		sq.transform = Transform3D(Basis.IDENTITY, start_p)
		if move_v.length_squared() > 0.00001:
			sq.motion = move_v
			var frac := space.cast_motion(sq)
			if frac.size() >= 2 and frac[0] < 1.0:
				var safe_f := maxf(0.0, frac[0] - 0.015)
				sq.motion = Vector3.ZERO
				sq.transform.origin = start_p + move_v * maxf(safe_f, frac[1])
				var ri := space.get_rest_info(sq)
				var hn: Vector3 = ri.get("normal", -move_v.normalized()) if not ri.is_empty() else -move_v.normalized()
				hn.y = 0.0
				if hn.length_squared() > 0.001:
					hn = hn.normalized()
					var cur_spd := Vector2(_vel.x, _vel.z).length()
					if _vel.dot(hn) < 0.0:
						if cur_spd > 6.0:
							AudioSfx.play_car_bump(clampf(cur_spd / 28.0, 0.22, 0.85))
						_vel -= hn * (_vel.dot(hn) * 1.22)
						_vel.x *= 0.80; _vel.z *= 0.80
					next_p.x = global_position.x + move_v.x * safe_f + hn.x * 0.08
					next_p.z = global_position.z + move_v.z * safe_f + hn.z * 0.08
				else:
					next_p.x = global_position.x + move_v.x * safe_f
					next_p.z = global_position.z + move_v.z * safe_f
					_vel.x *= -0.2; _vel.z *= -0.2
				# Verify final candidate doesn't still intersect a neighboring obstacle
				sq.transform.origin = Vector3(next_p.x, start_p.y, next_p.z)
				if not space.get_rest_info(sq).is_empty():
					next_p.x = global_position.x + move_v.x * safe_f
					next_p.z = global_position.z + move_v.z * safe_f
		else:
			var ri0 := space.get_rest_info(sq)
			if not ri0.is_empty():
				var hn0: Vector3 = ri0["normal"]; hn0.y = 0.0
				if hn0.length_squared() > 0.001:
					hn0 = hn0.normalized()
					next_p.x = global_position.x + hn0.x * 0.14
					next_p.z = global_position.z + hn0.z * 0.14
	var r_vec := Vector2(next_p.x, next_p.z)
	var r_len := maxf(r_vec.length(), 0.001)
	var max_r := DesertMath.coast_radius(r_vec / r_len) + 12.0
	if r_len > max_r:
		var clamped := (r_vec / r_len) * max_r
		next_p.x = clamped.x; next_p.z = clamped.y
		_vel.x *= 0.35; _vel.z *= 0.35

	var gy := _sample_y(next_p.x, next_p.z, next_p.y)
	var g_norm := DesertMath.sample_desert_normal(next_p.x, next_p.z, 2.2) if not DesertMath.is_in_valley_box(next_p.x, next_p.z) else Vector3.UP
	if next_p.y <= gy + 0.25 and _vel.y <= 1.2:
		if _prev_airborne:
			var j_dist := Vector2(next_p.x - _air_start_pos.x, next_p.z - _air_start_pos.z).length()
			var j_h := maxf(0.0, _air_peak_y - _air_start_pos.y)
			if j_dist >= 8.0 and j_h >= 1.2:
				jump_landed.emit(j_dist, j_h)
		if _airborne and _vel.y < -5.5:
			AudioSfx.play_car_bump(clampf(-_vel.y / 18.0, 0.2, 0.9))
		next_p.y = gy
		_vel.y = maxf(0.0, fwd.dot(Vector3(g_norm.x, 0.0, g_norm.z)) * -absf(fwd_spd) * 0.45)
		_airborne = false
	else:
		if not _prev_airborne:
			_air_start_pos = global_position
			_air_peak_y = global_position.y
		_air_peak_y = maxf(_air_peak_y, next_p.y)
		_vel.y -= 17.5 * delta
		_airborne = true
		if next_p.y < gy:
			next_p.y = gy; _vel.y = 0.0; _airborne = false
	_prev_airborne = _airborne

	global_position = next_p
	var spd_now := Vector2(_vel.x, _vel.z).length()
	_peak_speed = maxf(_peak_speed, spd_now)

	var up_target := Vector3.UP if _airborne else g_norm
	var right_t := fwd.cross(up_target).normalized()
	var fwd_t := up_target.cross(right_t).normalized()
	var t_basis := Basis(right_t, up_target, -fwd_t)
	transform.basis = transform.basis.orthonormalized().slerp(t_basis, clampf(delta * 9.0, 0.0, 1.0))

	# Independent wheel steering (Y) and rolling spin (X) pivots
	for i in range(_wheel_spin_pivots.size()):
		_wheel_spin_pivots[i].rotate_x(-fwd_spd * delta / _wheel_radii[i])
		if i < 2:
			_wheel_steer_pivots[i].rotation.y = _steer_ang
	if is_instance_valid(_steer_wheel):
		_steer_wheel.rotation.z = _steer_ang * 1.9

	_dust_fx.emitting = (not _airborne) and spd_now > 5.0 and not on_salt
	_cam_idle_t += delta
	if _cam_idle_t > 1.8:
		_cam_yaw_off = lerpf(_cam_yaw_off, 0.0, clampf(delta * 2.5, 0.0, 1.0))
	if _hood_cam:
		_cam.position = Vector3(-0.36, 1.42, -0.05)
		_cam.rotation = Vector3(_cam_pitch_off * 0.5, _cam_yaw_off, 0.0)
	else:
		var c_yaw := _cam_yaw_off
		var offs := Basis(Vector3.UP, c_yaw) * Vector3(0.0, 3.0 + sin(-_cam_pitch_off) * 3.8, 7.6)
		var pivot := global_position + Vector3(0.0, 1.45, 0.0)
		var cam_wp := global_transform * offs
		var cam_gy := _sample_y(cam_wp.x, cam_wp.z, global_position.y)
		cam_wp.y = maxf(cam_wp.y, cam_gy + 0.72)
		if is_inside_tree() and get_world_3d():
			var cq := PhysicsRayQueryParameters3D.create(pivot, cam_wp, 5)
			var chit := get_world_3d().direct_space_state.intersect_ray(cq)
			if not chit.is_empty():
				var hp: Vector3 = chit["position"]
				var d_vec := cam_wp - pivot
				if d_vec.length_squared() > 0.01:
					cam_wp = hp - d_vec.normalized() * 0.38
					cam_wp.y = maxf(cam_wp.y, _sample_y(cam_wp.x, cam_wp.z, global_position.y) + 0.55)
		_cam.global_position = cam_wp
		_cam.look_at(global_position + Vector3(0.0, 1.25, 0.0), Vector3.UP)

	AudioSfx.set_race_audio_state(true, true, spd_now, absf(throttle), boost, _airborne)


func get_save_state() -> Dictionary:
	return {"pos": global_position, "yaw": _yaw, "turbo": turbo_unlocked, "peak": _peak_speed, "headlights": _headlights_on}


func apply_save_state(st: Dictionary) -> void:
	if st.has("turbo"):
		set_turbo_unlocked(bool(st["turbo"]))
	_peak_speed = float(st.get("peak", 0.0))
	if st.has("headlights"):
		set_headlights_enabled(bool(st["headlights"]))
	if st.has("pos"):
		summon_to(st["pos"] as Vector3, float(st.get("yaw", 0.0)))
