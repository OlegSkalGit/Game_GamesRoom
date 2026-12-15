class_name PlayerBodyRig
extends Node3D

# Stylized rounded 3D first-person character body rig:
# - Articulated 3D palms/hands (wrist cuff, palm, knuckles, thumb + 4 animated finger pivots)
# - Sculpted rounded 3D feet/shoes (sole cushion, toe dome, arch bridge, ankle collar)
# - Procedural animations for idle gestures, dread tremor, walking, energetic sprinting,
#   swimming breaststroke, standing jump vs running leap, gliding, landing squash,
#   target pointing, [E]/LMB interaction reach, [F] lantern tap & labyrinth splat throw
# - Floating downward Landing Target Ring when airborne above balloons, clouds, or terrain

const SPLAY_WEIGHTS := [-0.08, -0.02, 0.05, 0.14]

var _arms_root: Node3D
var _legs_root: Node3D
var _left_hand: Node3D
var _right_hand: Node3D
var _left_fingers: Array[Node3D] = []
var _right_fingers: Array[Node3D] = []
var _left_thumb: Node3D
var _right_thumb: Node3D
var _left_foot: Node3D
var _right_foot: Node3D
var _drop_ring: MeshInstance3D
var _drop_ring_mat: StandardMaterial3D

var _walk_phase: float = 0.0
var _swim_phase: float = 0.0
var _idle_t: float = 0.0
var _reach_t: float = 0.0
var _throw_t: float = 0.0
var _left_tap_t: float = 0.0
var _land_squash: float = 0.0
var _was_on_floor: bool = true
var _pose_init: bool = false
var _prev_yaw: float = 0.0
var _yaw_sway: float = 0.0
var _lh_open: Array[float] = [0.25, 0.28, 0.30, 0.32, 0.25] # index, mid, ring, pinky, thumb
var _rh_open: Array[float] = [0.25, 0.28, 0.30, 0.32, 0.25]

var _ray_query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
var _ex_typed: Array[RID] = []
var _foot_ray_pos: Vector3 = Vector3(1e9, 1e9, 1e9)
var _foot_ray_yaw: float = 1e9
var _cached_foot_dy: Array[float] = [0.0, 0.0]

var _mat_skin: StandardMaterial3D
var _mat_cuff: StandardMaterial3D
var _mat_boot: StandardMaterial3D
var _mat_sole: StandardMaterial3D
var _mat_tongue: StandardMaterial3D
var _mat_accent: StandardMaterial3D
var _foot_meshes: Dictionary = {}


func _ready() -> void:
	_init_materials()
	_build_hands()
	_build_feet()
	_build_drop_ring()


func _init_materials() -> void:
	_mat_skin = StandardMaterial3D.new()
	_mat_skin.albedo_color = Color(0.95, 0.81, 0.70)
	_mat_skin.roughness = 0.58
	_mat_skin.metallic = 0.02
	_mat_skin.rim_enabled = true
	_mat_skin.rim = 0.24
	_mat_skin.rim_tint = 0.45

	_mat_cuff = StandardMaterial3D.new()
	_mat_cuff.albedo_color = Color(0.16, 0.36, 0.56)
	_mat_cuff.roughness = 0.50
	_mat_cuff.metallic = 0.14
	_mat_cuff.rim_enabled = true
	_mat_cuff.rim = 0.16
	_mat_cuff.rim_tint = 0.35

	_mat_boot = StandardMaterial3D.new()
	_mat_boot.albedo_color = Color(0.18, 0.42, 0.78)
	_mat_boot.roughness = 0.44
	_mat_boot.metallic = 0.08
	_mat_boot.clearcoat_enabled = true
	_mat_boot.clearcoat = 0.35
	_mat_boot.clearcoat_roughness = 0.36

	_mat_sole = StandardMaterial3D.new()
	_mat_sole.albedo_color = Color(0.96, 0.96, 0.94)
	_mat_sole.roughness = 0.64
	_mat_sole.metallic = 0.03

	_mat_tongue = StandardMaterial3D.new()
	_mat_tongue.albedo_color = Color(0.10, 0.16, 0.30)
	_mat_tongue.roughness = 0.72
	_mat_tongue.metallic = 0.04

	_mat_accent = StandardMaterial3D.new()
	_mat_accent.albedo_color = Color(0.98, 0.54, 0.14)
	_mat_accent.roughness = 0.36
	_mat_accent.metallic = 0.22
	_mat_accent.clearcoat_enabled = true
	_mat_accent.clearcoat = 0.42


func _add_part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, cast_sh: bool = true) -> MeshInstance3D:
	return _add_static_part(parent, mesh, pos, mat, rot_deg, scl, cast_sh)


func _build_hands() -> void:
	_arms_root = Node3D.new()
	_arms_root.name = "ArmsRoot"
	_arms_root.position = Vector3(0.0, 1.68, 0.0)
	add_child(_arms_root)

	var ld := create_hand_node(false, _mat_skin, _mat_cuff)
	_left_hand = ld["root"] as Node3D
	_left_hand.name = "LeftHand"
	_left_fingers = ld["fingers"] as Array[Node3D]
	_left_thumb = ld["thumb"] as Node3D
	_arms_root.add_child(_left_hand)

	var rd := create_hand_node(true, _mat_skin, _mat_cuff)
	_right_hand = rd["root"] as Node3D
	_right_hand.name = "RightHand"
	_right_fingers = rd["fingers"] as Array[Node3D]
	_right_thumb = rd["thumb"] as Node3D
	_arms_root.add_child(_right_hand)


static func _add_static_part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, cast_sh: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.ignore_occlusion_culling = true
	parent.add_child(mi)
	return mi


static func create_hand_node(is_right: bool, mat_skin: Material, mat_cuff: Material) -> Dictionary:
	var root := Node3D.new()
	var thumb_side := -1.0 if is_right else 1.0

	var cuff_m := CapsuleMesh.new()
	cuff_m.radius = 0.032
	cuff_m.height = 0.082
	cuff_m.radial_segments = 12
	_add_static_part(root, cuff_m, Vector3(0.0, -0.004, 0.056), mat_cuff, Vector3(88.0, 0.0, 0.0), Vector3(1.06, 1.0, 0.84))

	var palm_m := SphereMesh.new()
	palm_m.radius = 0.048
	palm_m.height = 0.092
	palm_m.radial_segments = 14
	palm_m.rings = 8
	_add_static_part(root, palm_m, Vector3(0.0, 0.002, -0.004), mat_skin, Vector3.ZERO, Vector3(1.00, 0.62, 0.96))

	var knuck_m := CapsuleMesh.new()
	knuck_m.radius = 0.021
	knuck_m.height = 0.078
	knuck_m.radial_segments = 10
	_add_static_part(root, knuck_m, Vector3(0.0, 0.004, -0.044), mat_skin, Vector3(0.0, 0.0, 90.0), Vector3(1.0, 1.0, 0.92))

	# 4 articulated finger pivots (at curl=0 forms closed fist; +X rotation extends finger forward)
	var fingers: Array[Node3D] = []
	var finger_specs := [
		[-thumb_side * 0.030, 0.0145, 0.044], # Index
		[-thumb_side * 0.010, 0.0155, 0.048], # Middle
		[ thumb_side * 0.011, 0.0145, 0.045], # Ring
		[ thumb_side * 0.030, 0.0128, 0.038], # Pinky
	]
	for spec: Array in finger_specs:
		var fpiv := Node3D.new()
		fpiv.position = Vector3(float(spec[0]), 0.002, -0.044)
		root.add_child(fpiv)
		var frad: float = spec[1]
		var flen: float = spec[2]

		var prox := CapsuleMesh.new()
		prox.radius = frad
		prox.height = flen
		prox.radial_segments = 10
		_add_static_part(fpiv, prox, Vector3(0.0, -0.016, -0.004), mat_skin, Vector3(18.0, 0.0, 0.0))

		var tip := SphereMesh.new()
		tip.radius = frad * 0.98
		tip.height = frad * 2.1
		tip.radial_segments = 10
		tip.rings = 6
		_add_static_part(fpiv, tip, Vector3(0.0, -0.032, 0.016), mat_skin, Vector3(72.0, 0.0, 0.0), Vector3(0.95, 1.05, 1.12), false)
		fingers.append(fpiv)

	var th_piv := Node3D.new()
	th_piv.position = Vector3(thumb_side * 0.044, -0.004, -0.008)
	root.add_child(th_piv)

	var th_prox := CapsuleMesh.new()
	th_prox.radius = 0.0155
	th_prox.height = 0.048
	th_prox.radial_segments = 10
	_add_static_part(th_piv, th_prox, Vector3(0.0, -0.010, -0.008), mat_skin, Vector3(78.0, -thumb_side * 42.0, 0.0))

	var th_wrap := CapsuleMesh.new()
	th_wrap.radius = 0.0145
	th_wrap.height = 0.042
	th_wrap.radial_segments = 10
	_add_static_part(th_piv, th_wrap, Vector3(-thumb_side * 0.022, -0.021, -0.036), mat_skin, Vector3(12.0, 0.0, thumb_side * 72.0))

	return {"root": root, "fingers": fingers, "thumb": th_piv}


func _build_feet() -> void:
	_legs_root = Node3D.new()
	_legs_root.name = "LegsRoot"
	add_child(_legs_root)

	# Build shared foot primitive meshes once (halves GPU mesh resources across Left/Right sneakers)
	var sole_m := CapsuleMesh.new()
	sole_m.radius = 0.064; sole_m.height = 0.275; sole_m.radial_segments = 14
	var toe_bumper_m := SphereMesh.new()
	toe_bumper_m.radius = 0.064; toe_bumper_m.height = 0.072; toe_bumper_m.radial_segments = 14; toe_bumper_m.rings = 6
	var toe_m := SphereMesh.new()
	toe_m.radius = 0.062; toe_m.height = 0.088; toe_m.radial_segments = 14; toe_m.rings = 8
	var mid_m := SphereMesh.new()
	mid_m.radius = 0.060; mid_m.height = 0.11; mid_m.radial_segments = 14; mid_m.rings = 8
	var heel_m := CapsuleMesh.new()
	heel_m.radius = 0.054; heel_m.height = 0.135; heel_m.radial_segments = 12
	var cuff_m := TorusMesh.new()
	cuff_m.inner_radius = 0.036; cuff_m.outer_radius = 0.058; cuff_m.rings = 14; cuff_m.ring_segments = 8
	var tab_m := BoxMesh.new()
	tab_m.size = Vector3(0.044, 0.046, 0.022)
	var tongue_m := BoxMesh.new()
	tongue_m.size = Vector3(0.062, 0.024, 0.112)
	var lace_m := CapsuleMesh.new()
	lace_m.radius = 0.0075; lace_m.height = 0.068; lace_m.radial_segments = 8
	var stripe_m := CapsuleMesh.new()
	stripe_m.radius = 0.009; stripe_m.height = 0.115; stripe_m.radial_segments = 8
	_foot_meshes = {
		"sole": sole_m, "bumper": toe_bumper_m, "toe": toe_m, "mid": mid_m, "heel": heel_m,
		"cuff": cuff_m, "tab": tab_m, "tongue": tongue_m, "lace": lace_m, "stripe": stripe_m,
	}

	_left_foot = _build_sculpted_foot(false)
	_left_foot.name = "LeftFoot"
	_legs_root.add_child(_left_foot)

	_right_foot = _build_sculpted_foot(true)
	_right_foot.name = "RightFoot"
	_legs_root.add_child(_right_foot)


func _build_sculpted_foot(is_right: bool) -> Node3D:
	var root := Node3D.new()
	var side := 1.0 if is_right else -1.0

	# Sculpted white athletic rubber midsole & rounded front toe bumper
	_add_part(root, _foot_meshes["sole"] as Mesh, Vector3(0.0, 0.030, -0.020), _mat_sole, Vector3(90.0, 0.0, 0.0), Vector3(1.08, 1.04, 0.44))
	_add_part(root, _foot_meshes["bumper"] as Mesh, Vector3(-side * 0.004, 0.046, -0.106), _mat_sole, Vector3(-8.0, 0.0, 0.0), Vector3(0.98, 0.72, 1.02), false)

	# Sporty cobalt sneaker upper (forefoot + midfoot arch + heel cup)
	_add_part(root, _foot_meshes["toe"] as Mesh, Vector3(-side * 0.004, 0.056, -0.082), _mat_boot, Vector3(4.0, 0.0, 0.0), Vector3(1.01, 0.74, 1.24))
	_add_part(root, _foot_meshes["mid"] as Mesh, Vector3(0.0, 0.070, -0.012), _mat_boot, Vector3(-14.0, 0.0, 0.0), Vector3(0.96, 0.78, 1.32))
	_add_part(root, _foot_meshes["heel"] as Mesh, Vector3(0.0, 0.092, 0.058), _mat_boot, Vector3(10.0, 0.0, 0.0), Vector3(0.96, 1.0, 1.05))

	# Padded white ankle collar + bright orange heel stabilizer tab
	_add_part(root, _foot_meshes["cuff"] as Mesh, Vector3(0.0, 0.138, 0.064), _mat_sole, Vector3(8.0, 0.0, 0.0), Vector3(0.98, 0.62, 1.04), false)
	_add_part(root, _foot_meshes["tab"] as Mesh, Vector3(0.0, 0.118, 0.116), _mat_accent, Vector3(16.0, 0.0, 0.0), Vector3.ONE, false)

	# Dark mesh sneaker tongue ("язичок") + 3 white athletic shoelaces ("шнурівки")
	_add_part(root, _foot_meshes["tongue"] as Mesh, Vector3(0.0, 0.100, -0.024), _mat_tongue, Vector3(-28.0, 0.0, 0.0), Vector3.ONE, false)

	var lace_m := _foot_meshes["lace"] as Mesh
	for li: int in range(3):
		var u := float(li)
		var lz := -0.058 + u * 0.026
		var ly := 0.092 + u * 0.013
		_add_part(root, lace_m, Vector3(0.0, ly, lz), _mat_sole, Vector3(0.0, 12.0 if li % 2 == 0 else -12.0, 90.0), Vector3.ONE, false)

	# Side sporty accent stripes along sneaker sides
	var stripe_m := _foot_meshes["stripe"] as Mesh
	_add_part(root, stripe_m, Vector3(-0.058, 0.066, -0.008), _mat_accent, Vector3(82.0, -8.0, 0.0), Vector3.ONE, false)
	_add_part(root, stripe_m, Vector3(0.058, 0.066, -0.008), _mat_accent, Vector3(82.0, 8.0, 0.0), Vector3.ONE, false)

	return root


func _build_drop_ring() -> void:
	_drop_ring = MeshInstance3D.new()
	_drop_ring.name = "LandingTargetRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.56
	tm.rings = 24
	tm.ring_segments = 10
	_drop_ring.mesh = tm
	_drop_ring_mat = StandardMaterial3D.new()
	_drop_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drop_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_drop_ring_mat.albedo_color = Color(0.85, 0.96, 1.0, 0.46)
	_drop_ring.material_override = _drop_ring_mat
	_drop_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drop_ring.scale = Vector3(1.0, 0.16, 1.0)
	_drop_ring.top_level = true
	_drop_ring.visible = false
	add_child(_drop_ring)


func trigger_interact_reach() -> void:
	_reach_t = 1.0


func trigger_throw_gesture() -> void:
	_throw_t = 1.0


func trigger_lantern_tap() -> void:
	_left_tap_t = 1.0


func get_right_hand_reach() -> float:
	return _reach_t


func get_throw_progress() -> float:
	return _throw_t


func get_finger_open(is_right: bool, finger_idx: int = 0) -> float:
	var arr := _rh_open if is_right else _lh_open
	return arr[clampi(finger_idx, 0, arr.size() - 1)]


func get_feet_positions() -> Array[Vector3]:
	return [
		_left_foot.position if _left_foot else Vector3.ZERO,
		_right_foot.position if _right_foot else Vector3.ZERO
	]


func update_pose(
	delta: float,
	yaw: float,
	pitch: float,
	vel: Vector3,
	on_floor: bool,
	horiz_speed: float,
	sprinting: bool,
	is_gliding: bool,
	eye_height: float,
	world_space: PhysicsDirectSpaceState3D,
	exclude_rids: Array,
	visible_body: bool,
	in_water: bool = false,
	is_targeting: bool = false,
	is_dread: bool = false
) -> void:
	_idle_t += delta
	if _reach_t > 0.0:
		_reach_t = maxf(0.0, _reach_t - delta * 2.85)
	if _throw_t > 0.0:
		_throw_t = maxf(0.0, _throw_t - delta * 3.10)
	if _left_tap_t > 0.0:
		_left_tap_t = maxf(0.0, _left_tap_t - delta * 3.40)
	if on_floor and not _was_on_floor:
		_land_squash = 1.0
	_was_on_floor = on_floor
	if _land_squash > 0.0:
		_land_squash = maxf(0.0, _land_squash - delta * 5.2)

	if _legs_root:
		_legs_root.visible = visible_body
	if _arms_root:
		_arms_root.visible = visible_body

	var move_amt := clampf(horiz_speed / 5.6, 0.0, 1.85)
	if on_floor and move_amt > 0.05:
		_walk_phase += delta * (9.5 if not sprinting else 13.4) * clampf(move_amt, 0.55, 1.65)
	elif not on_floor:
		_walk_phase += delta * 4.5
	if in_water:
		_swim_phase += delta * (4.4 if horiz_speed > 0.8 else 2.2)

	var yaw_delta := wrapf(yaw - _prev_yaw, -PI, PI) if _pose_init else 0.0
	_prev_yaw = yaw
	var target_sway := clampf(yaw_delta * 2.2, -0.055, 0.055) if delta > 0.0001 else 0.0
	_yaw_sway = lerpf(_yaw_sway, target_sway, clampf(delta * 12.0, 0.0, 1.0))

	_ex_typed.clear()
	for r in exclude_rids:
		if r is RID:
			_ex_typed.append(r)
	_ray_query.collision_mask = 5
	_ray_query.exclude = _ex_typed

	# Feet track body yaw flat on ground/canopy and conform cleanly to local trail/cobble height
	if _legs_root:
		_legs_root.rotation = Vector3(0.0, yaw, 0.0)
		var l_off := Vector3(-0.145, 0.018, -0.21)
		var r_off := Vector3(0.145, 0.018, -0.21)
		var l_rot := Vector3.ZERO
		var r_rot := Vector3.ZERO
		var land_curve := sin(_land_squash * PI) if _land_squash > 0.0 else 0.0
		var squash_sc := 1.0 - land_curve * 0.24

		if on_floor:
			var stride_z := (0.24 if sprinting else 0.16) * minf(move_amt, 1.35)
			var lift_h := (0.13 if sprinting else 0.075) * minf(move_amt, 1.35)
			var sl := sin(_walk_phase)
			var sr := sin(_walk_phase + PI)
			l_off.z += sl * stride_z
			r_off.z += sr * stride_z
			l_off.y += maxf(0.0, cos(_walk_phase)) * lift_h + land_curve * 0.006
			r_off.y += maxf(0.0, cos(_walk_phase + PI)) * lift_h + land_curve * 0.006
			l_rot.x = sl * (0.34 if sprinting else 0.22) * minf(move_amt, 1.2) + land_curve * 0.26
			r_rot.x = sr * (0.34 if sprinting else 0.22) * minf(move_amt, 1.2) + land_curve * 0.26

			if world_space != null and visible_body and global_position.y > -72.0:
				var need_ray := horiz_speed >= 0.05 or _foot_ray_pos.distance_squared_to(global_position) >= 0.0004 or absf(yaw - _foot_ray_yaw) >= 0.01
				if need_ray:
					_foot_ray_pos = global_position
					_foot_ray_yaw = yaw
					var fy_basis := Basis(Vector3.UP, yaw)
					for fi: int in range(2):
						var loc_p := l_off if fi == 0 else r_off
						var w_foot := global_position + fy_basis * Vector3(loc_p.x, 0.0, loc_p.z)
						_ray_query.from = Vector3(w_foot.x, global_position.y + 0.58, w_foot.z)
						_ray_query.to = Vector3(w_foot.x, global_position.y - 0.52, w_foot.z)
						var fhit := world_space.intersect_ray(_ray_query)
						_cached_foot_dy[fi] = clampf((fhit["position"] as Vector3).y - global_position.y, -0.10, 0.28) if not fhit.is_empty() else 0.0
				l_off.y += _cached_foot_dy[0]
				r_off.y += _cached_foot_dy[1]
		else:
			var air_tuck := clampf(-vel.y * 0.014, -0.06, 0.09)
			var kick := sin(_walk_phase) * (0.04 if is_gliding else 0.07)
			var flare := 0.07 if is_gliding else 0.02
			l_off.x -= flare
			r_off.x += flare
			l_off.y = 0.11 + air_tuck + kick * 0.5
			r_off.y = 0.11 + air_tuck - kick * 0.5
			l_off.z -= 0.05 + kick
			r_off.z -= 0.05 - kick
			l_rot.x = -0.22 + kick * 2.2
			r_rot.x = -0.22 - kick * 2.2

		var foot_k := 1.0 if (not _pose_init or delta <= 0.0001) else clampf(delta * 18.0, 0.0, 1.0)
		_left_foot.position = _left_foot.position.lerp(l_off, foot_k)
		_right_foot.position = _right_foot.position.lerp(r_off, foot_k)
		_left_foot.rotation = _left_foot.rotation.lerp(l_rot, foot_k)
		_right_foot.rotation = _right_foot.rotation.lerp(r_rot, foot_k)
		_left_foot.scale = Vector3(1.0, squash_sc, 1.0)
		_right_foot.scale = Vector3(1.0, squash_sc, 1.0)

	# Hands follow yaw and damped downward pitch; smoothly blend posture & finger curls across every action
	if _arms_root:
		var reach_raw := (1.0 - _reach_t) / 0.30 if _reach_t > 0.70 else _reach_t / 0.70
		var reach_curve := sin(clampf(reach_raw, 0.0, 1.0) * PI * 0.5) if _reach_t > 0.0 else 0.0
		var throw_u := 1.0 - _throw_t
		var throw_active := _throw_t > 0.0
		var tap_curve := sin(clampf(_left_tap_t, 0.0, 1.0) * PI) if _left_tap_t > 0.0 else 0.0
		var aim_drive := maxf(reach_curve, (1.0 - absf(throw_u - 0.5) * 2.0) if throw_active else 0.0)

		var down_widen := clampf((-pitch - 0.35) / 0.9, 0.0, 1.0)
		var damped_pitch := clampf(pitch * 0.45, -0.58, 0.95)
		var eff_pitch := lerpf(damped_pitch, pitch, aim_drive)
		_arms_root.position = Vector3(0.0, eye_height, 0.0)
		_arms_root.rotation = Vector3(eff_pitch, yaw, 0.0)

		var land_curve := sin(_land_squash * PI) if _land_squash > 0.0 else 0.0
		var dread_shiver := sin(_idle_t * 26.0) * 0.004 if is_dread else 0.0

		# Default relaxed Idle posture (gentle asymmetric breathing + periodic finger flex gesture)
		var breath_y := sin(_idle_t * 2.1) * 0.011
		var sway_z := cos(_idle_t * 1.35) * 0.008
		var idle_cy := fposmod(_idle_t, 7.2)
		var idle_gest := sin(clampf((idle_cy - 4.8) / 1.8, 0.0, 1.0) * PI) if idle_cy > 4.8 and idle_cy < 6.6 else 0.0

		var lh_pos := Vector3(-0.32 - down_widen * 0.07, -0.275 + breath_y - down_widen * 0.04, -0.37 + sway_z + down_widen * 0.08)
		var rh_pos := Vector3(0.32 + down_widen * 0.07, -0.265 - breath_y * 0.8 + idle_gest * 0.028 - down_widen * 0.04, -0.37 - sway_z + down_widen * 0.08)
		var lh_rot := Vector3(0.10 + sin(_idle_t * 1.4) * 0.03, -0.42, 0.34)
		var rh_rot := Vector3(0.10 - sin(_idle_t * 1.4) * 0.03 + idle_gest * 0.16, 0.42, -0.34 - idle_gest * 0.14)
		var lf_tgt: Array[float] = [0.22 + idle_gest * 0.12, 0.25 + idle_gest * 0.15, 0.28 + idle_gest * 0.18, 0.30 + idle_gest * 0.20, 0.22]
		var rf_tgt: Array[float] = [0.26 + idle_gest * 0.45, 0.28 + idle_gest * 0.40, 0.30 + idle_gest * 0.35, 0.32 + idle_gest * 0.30, 0.24 + idle_gest * 0.25]

		if is_dread and horiz_speed < 0.8 and on_floor:
			lh_pos += Vector3(0.03, 0.04 + dread_shiver, -0.04)
			rh_pos += Vector3(-0.03, 0.04 - dread_shiver, -0.04)
			lh_rot.x += 0.16
			rh_rot.x += 0.16
			lf_tgt = [0.06, 0.06, 0.06, 0.06, 0.06]
			rf_tgt = [0.06, 0.06, 0.06, 0.06, 0.06]

		if in_water:
			# Breaststroke swimming paddle cycles (reach center -> sweep wide outward -> pull back)
			var sp := fposmod(_swim_phase, TAU)
			var reach_f := cos(sp)
			var sweep_w := sin(sp)
			var stroke_w := 0.14 + maxf(sweep_w, -0.25) * 0.24
			lh_pos = Vector3(-stroke_w, -0.20 + sweep_w * 0.04, -0.46 - reach_f * 0.14)
			rh_pos = Vector3(stroke_w, -0.20 + sweep_w * 0.04, -0.46 - reach_f * 0.14)
			lh_rot = Vector3(-0.18 + sweep_w * 0.32, -0.32 - sweep_w * 0.38, 0.18 - sweep_w * 0.25)
			rh_rot = Vector3(-0.18 + sweep_w * 0.32, 0.32 + sweep_w * 0.38, -0.18 + sweep_w * 0.25)
			var palm_o := clampf(0.55 + sweep_w * 0.40, 0.35, 0.95)
			lf_tgt = [palm_o, palm_o, palm_o, palm_o, 0.80]
			rf_tgt = [palm_o, palm_o, palm_o, palm_o, 0.80]
		elif is_gliding:
			# Wide aerodynamic wing spread with splayed open palms
			lh_pos = Vector3(-0.47, -0.17 + sin(_idle_t * 3.8) * 0.015, -0.35)
			rh_pos = Vector3(0.47, -0.17 - sin(_idle_t * 3.8) * 0.015, -0.35)
			lh_rot = Vector3(0.36, -0.34, 0.08)
			rh_rot = Vector3(0.36, 0.34, -0.08)
			lf_tgt = [0.92, 0.90, 0.88, 0.86, 0.85]
			rf_tgt = [0.92, 0.90, 0.88, 0.86, 0.85]
		elif not on_floor:
			if horiz_speed >= 4.5:
				# Running long-jump / parkour leap: asymmetric diagonal stride drive!
				var sky_boost := clampf((vel.y - 6.0) * 0.008, 0.0, 0.08)
				lh_pos = Vector3(-0.27, -0.17 + sky_boost, -0.50)
				rh_pos = Vector3(0.34, -0.30 + sky_boost * 0.5, -0.26)
				lh_rot = Vector3(0.48, -0.36, 0.24)
				rh_rot = Vector3(-0.34, 0.44, -0.20)
				lf_tgt = [0.34, 0.36, 0.38, 0.40, 0.32]
				rf_tgt = [0.14, 0.14, 0.16, 0.18, 0.14]
			else:
				# Standing jump (upward hop tuck) vs vertical drop (spread balance)
				if vel.y > 0.6:
					var hop := clampf(vel.y * 0.012, 0.02, 0.10)
					lh_pos = Vector3(-0.28, -0.20 + hop, -0.40)
					rh_pos = Vector3(0.28, -0.20 + hop, -0.40)
					lh_rot = Vector3(0.34, -0.40, 0.28)
					rh_rot = Vector3(0.34, 0.40, -0.28)
					lf_tgt = [0.16, 0.16, 0.18, 0.18, 0.15]
					rf_tgt = [0.16, 0.16, 0.18, 0.18, 0.15]
				else:
					var fall_lift := clampf(-vel.y * 0.008, 0.02, 0.12)
					var bal := sin(_idle_t * 5.2) * 0.025
					lh_pos = Vector3(-0.37, -0.22 + fall_lift + bal, -0.35)
					rh_pos = Vector3(0.37, -0.22 + fall_lift - bal, -0.35)
					lh_rot = Vector3(0.24 + bal, -0.38, 0.18)
					rh_rot = Vector3(0.24 - bal, 0.38, -0.18)
					lf_tgt = [0.54, 0.52, 0.50, 0.48, 0.50]
					rf_tgt = [0.54, 0.52, 0.50, 0.48, 0.50]
		elif horiz_speed > 0.45:
			var swing := sin(_walk_phase + PI)
			var pump := cos(_walk_phase)
			if sprinting and horiz_speed > 5.8:
				# Vigorous sprinter pump: hands raised inward near chest, tight athletic fists!
				lh_pos = Vector3(-0.26, -0.20 + maxf(0.0, -swing) * 0.045 + pump * 0.014, -0.39 - swing * 0.145)
				rh_pos = Vector3(0.26, -0.20 + maxf(0.0, swing) * 0.045 - pump * 0.014, -0.39 + swing * 0.145)
				lh_rot = Vector3(0.28 + swing * 0.44, -0.46, 0.42)
				rh_rot = Vector3(0.28 - swing * 0.44, 0.46, -0.42)
				lf_tgt = [0.05, 0.04, 0.04, 0.04, 0.05]
				rf_tgt = [0.05, 0.04, 0.04, 0.04, 0.05]
			else:
				# Smooth walking swing
				var amp := 0.075 * minf(move_amt, 1.2)
				lh_pos = Vector3(-0.32 - down_widen * 0.06, -0.27 + absf(swing) * 0.014 - down_widen * 0.04, -0.37 + down_widen * 0.07 - swing * amp)
				rh_pos = Vector3(0.32 + down_widen * 0.06, -0.27 + absf(swing) * 0.014 - down_widen * 0.04, -0.37 + down_widen * 0.07 + swing * amp)
				lh_rot = Vector3(0.12 + swing * 0.22, -0.42, 0.34)
				rh_rot = Vector3(0.12 - swing * 0.22, 0.42, -0.34)
				lf_tgt = [0.16, 0.18, 0.20, 0.22, 0.18]
				rf_tgt = [0.16, 0.18, 0.20, 0.22, 0.18]

		# Soft landing impact cushion on hands
		if land_curve > 0.0:
			lh_pos.y -= land_curve * 0.060
			rh_pos.y -= land_curve * 0.060
			lh_rot.x -= land_curve * 0.26
			rh_rot.x -= land_curve * 0.26

		# Aiming close at interactive painting/prop subtly prepares index finger
		if is_targeting and _reach_t <= 0.0 and not throw_active:
			rh_pos = rh_pos.lerp(Vector3(0.27, -0.21, -0.44), 0.72)
			rh_rot = rh_rot.lerp(Vector3(-0.02, 0.36, -0.24), 0.72)
			rf_tgt = [0.85, 0.22, 0.20, 0.20, 0.38]

		# [F] Lantern switch tap with Left Hand
		if tap_curve > 0.0:
			lh_pos = lh_pos.lerp(Vector3(-0.18, -0.07, -0.45), tap_curve)
			lh_rot = lh_rot.lerp(Vector3(-0.34, -0.20, 0.12), tap_curve)
			lf_tgt[0] = maxf(lf_tgt[0], 0.90 * tap_curve)

		# Primary right-hand active gestures: Labyrinth Paint-Splat Throw OR Interact Reach
		if throw_active:
			var t_pos := rh_pos
			var t_rot := rh_rot
			var t_blend := 0.0
			if throw_u < 0.28:
				var k1 := sin((throw_u / 0.28) * PI * 0.5)
				t_pos = rh_pos.lerp(Vector3(0.39, -0.04, -0.14), k1)
				t_rot = rh_rot.lerp(Vector3(0.46, 0.52, -0.48), k1)
				t_blend = k1
				rf_tgt = [0.02, 0.02, 0.02, 0.02, 0.02]
			elif throw_u < 0.62:
				var k2 := clampf((throw_u - 0.28) / 0.34, 0.0, 1.0)
				var snap := sin(k2 * PI * 0.5)
				t_pos = Vector3(0.39, -0.04, -0.14).lerp(Vector3(0.04, -0.17, -0.78), snap)
				t_rot = Vector3(0.46, 0.52, -0.48).lerp(Vector3(-0.68, 0.10, -0.12), snap)
				t_blend = 1.0
				var open_k := clampf(k2 * 1.4, 0.0, 1.0)
				rf_tgt = [open_k, open_k, open_k, open_k, open_k * 0.9]
			else:
				var k3 := clampf((throw_u - 0.62) / 0.38, 0.0, 1.0)
				t_pos = Vector3(0.04, -0.17, -0.78).lerp(rh_pos, k3)
				t_rot = Vector3(-0.68, 0.10, -0.12).lerp(rh_rot, k3)
				t_blend = 1.0 - k3
				var ease_o := lerpf(0.95, rf_tgt[0], k3)
				rf_tgt = [ease_o, ease_o * 0.85, ease_o * 0.8, ease_o * 0.75, ease_o * 0.7]
			rh_pos = rh_pos.lerp(t_pos, clampf(t_blend, 0.0, 1.0))
			rh_rot = rh_rot.lerp(t_rot, clampf(t_blend, 0.0, 1.0))
		elif reach_curve > 0.0:
			var rh_reach := Vector3(0.10, -0.09, -0.72)
			var rh_reach_rot := Vector3(-0.18, 0.22, -0.18)
			rh_pos = rh_pos.lerp(rh_reach, reach_curve)
			rh_rot = rh_rot.lerp(rh_reach_rot, reach_curve)
			rf_tgt = [
				lerpf(rf_tgt[0], 1.0, reach_curve),
				lerpf(rf_tgt[1], 0.68, reach_curve),
				lerpf(rf_tgt[2], 0.62, reach_curve),
				lerpf(rf_tgt[3], 0.58, reach_curve),
				lerpf(rf_tgt[4], 0.72, reach_curve)
			]

		# Soft turn-inertia sway on hands when rotating camera
		if absf(_yaw_sway) > 0.0005:
			lh_pos.x += _yaw_sway * 0.42
			rh_pos.x += _yaw_sway * 0.42
			lh_rot.z -= _yaw_sway * 1.4
			rh_rot.z -= _yaw_sway * 1.4

		var hand_k := 1.0 if (not _pose_init or delta <= 0.0001) else clampf(delta * 15.0, 0.0, 1.0)
		var fast_act := throw_active or _reach_t > 0.0
		var rh_k := 1.0 if (not _pose_init or delta <= 0.0001) else clampf(delta * (24.0 if fast_act else 15.0), 0.0, 1.0)
		_left_hand.position = _left_hand.position.lerp(lh_pos, hand_k)
		_right_hand.position = _right_hand.position.lerp(rh_pos, rh_k)
		_left_hand.rotation = _left_hand.rotation.lerp(lh_rot, hand_k)
		_right_hand.rotation = _right_hand.rotation.lerp(rh_rot, rh_k)
		_pose_fingers(delta, _left_fingers, _left_thumb, false, lf_tgt, _lh_open, 16.0)
		_pose_fingers(delta, _right_fingers, _right_thumb, true, rf_tgt, _rh_open, 30.0 if fast_act else 16.0)
		_pose_init = true

	# Airborne downward Landing Target Ring
	if _drop_ring:
		if not visible_body or on_floor or world_space == null or (global_position.y < -4.0 and global_position.y > -36.0):
			_drop_ring.visible = false
		else:
			var from_p := global_position + Vector3(0.0, 0.25, 0.0)
			_ray_query.from = from_p
			_ray_query.to = from_p - Vector3(0.0, 32.0, 0.0)
			var hit := world_space.intersect_ray(_ray_query)
			if hit.is_empty():
				_drop_ring.visible = false
			else:
				var hp: Vector3 = hit["position"]
				var dist := global_position.y - hp.y
				if dist < 0.35:
					_drop_ring.visible = false
				else:
					_drop_ring.visible = true
					_drop_ring.global_position = hp + Vector3(0.0, 0.055, 0.0)
					var col_obj: Variant = hit.get("collider")
					var is_sky_plat := (col_obj is Object) and (col_obj as Object).has_meta("sky_cloud_idx")
					var pulse := 1.0 + sin(_idle_t * 6.5) * 0.06
					var ring_rad := clampf(0.55 + dist * 0.025, 0.55, 1.15) * pulse
					_drop_ring.scale = Vector3(ring_rad, 0.16, ring_rad)
					if is_sky_plat:
						_drop_ring_mat.albedo_color = Color(0.28, 1.0, 0.68, clampf(0.85 - dist * 0.015, 0.35, 0.85))
					else:
						_drop_ring_mat.albedo_color = Color(0.86, 0.94, 1.0, clampf(0.58 - dist * 0.014, 0.18, 0.58))


func _pose_fingers(delta: float, fingers: Array[Node3D], thumb: Node3D, is_right: bool, tgt: Array[float], cur: Array[float], speed_mul: float = 16.0) -> void:
	var k := 1.0 if (not _pose_init or delta <= 0.0001) else clampf(delta * speed_mul, 0.0, 1.0)
	var thumb_side := -1.0 if is_right else 1.0
	for fi: int in range(mini(4, fingers.size())):
		var v := lerpf(cur[fi], clampf(tgt[fi], 0.0, 1.0), k)
		cur[fi] = v
		fingers[fi].rotation = Vector3(v * 1.42, 0.0, thumb_side * SPLAY_WEIGHTS[fi] * v)
	if is_instance_valid(thumb):
		var tv := lerpf(cur[4], clampf(tgt[4], 0.0, 1.0), k)
		cur[4] = tv
		thumb.rotation = Vector3(tv * 0.52, -thumb_side * tv * 0.54, 0.0)
