class_name PlayerBodyRig
extends Node3D

# Stylized rounded 3D first-person character body rig:
# - Sculpted rounded 3D palms/hands (wrist cuff, contoured palm, thumb, 4 curved fingers)
# - Sculpted rounded 3D feet/shoes (sole cushion, toe dome, arch bridge, ankle collar)
# - Procedural animations for idle breathing, walking, sprinting, jumping/falling,
#   air gliding, landing squash, and extending the right hand on [E] / Left Mouse Click
# - Floating downward Landing Target Ring when airborne above balloons, clouds, or terrain

var _arms_root: Node3D
var _legs_root: Node3D
var _left_hand: Node3D
var _right_hand: Node3D
var _left_foot: Node3D
var _right_foot: Node3D
var _drop_ring: MeshInstance3D
var _drop_ring_mat: StandardMaterial3D

var _walk_phase: float = 0.0
var _idle_t: float = 0.0
var _reach_t: float = 0.0
var _land_squash: float = 0.0
var _was_on_floor: bool = true

var _mat_skin: StandardMaterial3D
var _mat_cuff: StandardMaterial3D
var _mat_boot: StandardMaterial3D
var _mat_sole: StandardMaterial3D
var _mat_tongue: StandardMaterial3D
var _mat_accent: StandardMaterial3D


func _ready() -> void:
	_init_materials()
	_build_hands()
	_build_feet()
	_build_drop_ring()


func _init_materials() -> void:
	_mat_skin = StandardMaterial3D.new()
	_mat_skin.albedo_color = Color(0.95, 0.81, 0.70)
	_mat_skin.roughness = 0.62
	_mat_skin.metallic = 0.02

	_mat_cuff = StandardMaterial3D.new()
	_mat_cuff.albedo_color = Color(0.16, 0.36, 0.56)
	_mat_cuff.roughness = 0.58
	_mat_cuff.metallic = 0.08

	_mat_boot = StandardMaterial3D.new()
	_mat_boot.albedo_color = Color(0.18, 0.42, 0.78)
	_mat_boot.roughness = 0.50
	_mat_boot.metallic = 0.05

	_mat_sole = StandardMaterial3D.new()
	_mat_sole.albedo_color = Color(0.96, 0.96, 0.94)
	_mat_sole.roughness = 0.68
	_mat_sole.metallic = 0.03

	_mat_tongue = StandardMaterial3D.new()
	_mat_tongue.albedo_color = Color(0.10, 0.16, 0.30)
	_mat_tongue.roughness = 0.74
	_mat_tongue.metallic = 0.04

	_mat_accent = StandardMaterial3D.new()
	_mat_accent.albedo_color = Color(0.98, 0.54, 0.14)
	_mat_accent.roughness = 0.46
	_mat_accent.metallic = 0.08


func _add_part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.ignore_occlusion_culling = true
	parent.add_child(mi)
	return mi


func _build_hands() -> void:
	_arms_root = Node3D.new()
	_arms_root.name = "ArmsRoot"
	_arms_root.position = Vector3(0.0, 1.68, 0.0)
	add_child(_arms_root)

	_left_hand = _build_sculpted_hand(false)
	_left_hand.name = "LeftHand"
	_arms_root.add_child(_left_hand)

	_right_hand = _build_sculpted_hand(true)
	_right_hand.name = "RightHand"
	_arms_root.add_child(_right_hand)


func _build_sculpted_hand(is_right: bool) -> Node3D:
	var root := Node3D.new()
	var thumb_side := -1.0 if is_right else 1.0

	# Rounded wrist cuff
	var cuff_m := CapsuleMesh.new()
	cuff_m.radius = 0.032
	cuff_m.height = 0.082
	cuff_m.radial_segments = 12
	_add_part(root, cuff_m, Vector3(0.0, -0.004, 0.056), _mat_cuff, Vector3(88.0, 0.0, 0.0), Vector3(1.06, 1.0, 0.84))

	# Rounded sculpted clenched-fist palm core
	var palm_m := SphereMesh.new()
	palm_m.radius = 0.048
	palm_m.height = 0.092
	palm_m.radial_segments = 14
	palm_m.rings = 8
	_add_part(root, palm_m, Vector3(0.0, 0.002, -0.004), _mat_skin, Vector3.ZERO, Vector3(1.00, 0.62, 0.96))

	# Front knuckle ridge
	var knuck_m := CapsuleMesh.new()
	knuck_m.radius = 0.021
	knuck_m.height = 0.078
	knuck_m.radial_segments = 10
	_add_part(root, knuck_m, Vector3(0.0, 0.004, -0.044), _mat_skin, Vector3(0.0, 0.0, 90.0), Vector3(1.0, 1.0, 0.92))

	# 4 tightly curled fingers folded down and tucked under palm into a clean fist ("кулак")
	var finger_specs := [
		[-thumb_side * 0.030, 0.0145, 0.044], # Index
		[-thumb_side * 0.010, 0.0155, 0.048], # Middle
		[ thumb_side * 0.011, 0.0145, 0.045], # Ring
		[ thumb_side * 0.030, 0.0128, 0.038], # Pinky
	]
	for spec: Array in finger_specs:
		var fx: float = spec[0]
		var frad: float = spec[1]
		var flen: float = spec[2]

		# Upper knuckle drop (curling nearly vertical downwards around the fist front)
		var prox := CapsuleMesh.new()
		prox.radius = frad
		prox.height = flen
		prox.radial_segments = 10
		_add_part(root, prox, Vector3(fx, -0.014, -0.048), _mat_skin, Vector3(18.0, 0.0, 0.0))

		# Tucked fingertip pad curled smoothly inward beneath the palm
		var tip := SphereMesh.new()
		tip.radius = frad * 0.98
		tip.height = frad * 2.1
		tip.radial_segments = 10
		tip.rings = 6
		_add_part(root, tip, Vector3(fx, -0.030, -0.028), _mat_skin, Vector3(72.0, 0.0, 0.0), Vector3(0.95, 1.05, 1.12))

	# Thumb folded firmly across the outer/front edge of the curled index & middle fingers
	var th_prox := CapsuleMesh.new()
	th_prox.radius = 0.0155
	th_prox.height = 0.048
	th_prox.radial_segments = 10
	_add_part(root, th_prox, Vector3(thumb_side * 0.044, -0.014, -0.016), _mat_skin, Vector3(78.0, -thumb_side * 42.0, 0.0))

	var th_wrap := CapsuleMesh.new()
	th_wrap.radius = 0.0145
	th_wrap.height = 0.042
	th_wrap.radial_segments = 10
	_add_part(root, th_wrap, Vector3(thumb_side * 0.022, -0.025, -0.044), _mat_skin, Vector3(12.0, 0.0, thumb_side * 72.0))

	return root


func _build_feet() -> void:
	_legs_root = Node3D.new()
	_legs_root.name = "LegsRoot"
	add_child(_legs_root)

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
	var sole_m := CapsuleMesh.new()
	sole_m.radius = 0.064
	sole_m.height = 0.275
	sole_m.radial_segments = 14
	_add_part(root, sole_m, Vector3(0.0, 0.030, -0.020), _mat_sole, Vector3(90.0, 0.0, 0.0), Vector3(1.08, 1.04, 0.44))

	var toe_bumper_m := SphereMesh.new()
	toe_bumper_m.radius = 0.064
	toe_bumper_m.height = 0.072
	toe_bumper_m.radial_segments = 14
	toe_bumper_m.rings = 6
	_add_part(root, toe_bumper_m, Vector3(-side * 0.004, 0.046, -0.106), _mat_sole, Vector3(-8.0, 0.0, 0.0), Vector3(0.98, 0.72, 1.02))

	# Sporty cobalt sneaker upper (forefoot + midfoot arch + heel cup)
	var toe_m := SphereMesh.new()
	toe_m.radius = 0.062
	toe_m.height = 0.088
	toe_m.radial_segments = 14
	toe_m.rings = 8
	_add_part(root, toe_m, Vector3(-side * 0.004, 0.056, -0.082), _mat_boot, Vector3(4.0, 0.0, 0.0), Vector3(1.01, 0.74, 1.24))

	var mid_m := SphereMesh.new()
	mid_m.radius = 0.060
	mid_m.height = 0.11
	mid_m.radial_segments = 14
	mid_m.rings = 8
	_add_part(root, mid_m, Vector3(0.0, 0.070, -0.012), _mat_boot, Vector3(-14.0, 0.0, 0.0), Vector3(0.96, 0.78, 1.32))

	var heel_m := CapsuleMesh.new()
	heel_m.radius = 0.054
	heel_m.height = 0.135
	heel_m.radial_segments = 12
	_add_part(root, heel_m, Vector3(0.0, 0.092, 0.058), _mat_boot, Vector3(10.0, 0.0, 0.0), Vector3(0.96, 1.0, 1.05))

	# Padded white ankle collar + bright orange heel stabilizer tab
	var cuff_m := TorusMesh.new()
	cuff_m.inner_radius = 0.036
	cuff_m.outer_radius = 0.058
	cuff_m.rings = 14
	cuff_m.ring_segments = 8
	_add_part(root, cuff_m, Vector3(0.0, 0.138, 0.064), _mat_sole, Vector3(8.0, 0.0, 0.0), Vector3(0.98, 0.62, 1.04))

	var tab_m := BoxMesh.new()
	tab_m.size = Vector3(0.044, 0.046, 0.022)
	_add_part(root, tab_m, Vector3(0.0, 0.118, 0.116), _mat_accent, Vector3(16.0, 0.0, 0.0))

	# Dark mesh sneaker tongue ("язичок") + 3 white athletic shoelaces ("шнурівки")
	var tongue_m := BoxMesh.new()
	tongue_m.size = Vector3(0.062, 0.024, 0.112)
	_add_part(root, tongue_m, Vector3(0.0, 0.100, -0.024), _mat_tongue, Vector3(-28.0, 0.0, 0.0))

	var lace_m := CapsuleMesh.new()
	lace_m.radius = 0.0075
	lace_m.height = 0.068
	lace_m.radial_segments = 8
	for li: int in range(3):
		var u := float(li)
		var lz := -0.058 + u * 0.026
		var ly := 0.092 + u * 0.013
		_add_part(root, lace_m, Vector3(0.0, ly, lz), _mat_sole, Vector3(0.0, 12.0 if li % 2 == 0 else -12.0, 90.0))

	# Side sporty accent stripes along sneaker sides
	var stripe_m := CapsuleMesh.new()
	stripe_m.radius = 0.009
	stripe_m.height = 0.115
	stripe_m.radial_segments = 8
	_add_part(root, stripe_m, Vector3(-0.058, 0.066, -0.008), _mat_accent, Vector3(82.0, -8.0, 0.0))
	_add_part(root, stripe_m, Vector3(0.058, 0.066, -0.008), _mat_accent, Vector3(82.0, 8.0, 0.0))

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


func get_right_hand_reach() -> float:
	return _reach_t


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
	visible_body: bool
) -> void:
	_idle_t += delta
	if _reach_t > 0.0:
		_reach_t = maxf(0.0, _reach_t - delta * 2.85)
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

	var ex_typed: Array[RID] = []
	for r in exclude_rids:
		if r is RID:
			ex_typed.append(r)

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
				var fy_basis := Basis(Vector3.UP, yaw)
				for fi: int in range(2):
					var loc_p := l_off if fi == 0 else r_off
					var w_foot := global_position + fy_basis * Vector3(loc_p.x, 0.0, loc_p.z)
					var fq := PhysicsRayQueryParameters3D.create(
						Vector3(w_foot.x, global_position.y + 0.58, w_foot.z),
						Vector3(w_foot.x, global_position.y - 0.52, w_foot.z),
						5
					)
					fq.exclude = ex_typed
					var fhit := world_space.intersect_ray(fq)
					if not fhit.is_empty():
						var fdy := clampf((fhit["position"] as Vector3).y - global_position.y, -0.10, 0.28)
						if fi == 0:
							l_off.y += fdy
						else:
							r_off.y += fdy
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

		_left_foot.position = _left_foot.position.lerp(l_off, clampf(delta * 18.0, 0.0, 1.0))
		_right_foot.position = _right_foot.position.lerp(r_off, clampf(delta * 18.0, 0.0, 1.0))
		_left_foot.rotation = l_rot
		_right_foot.rotation = r_rot
		_left_foot.scale = Vector3(1.0, squash_sc, 1.0)
		_right_foot.scale = Vector3(1.0, squash_sc, 1.0)

	# Hands follow yaw and damped downward pitch so looking steeply down keeps feet clear,
	# while interact reach drives directly along camera aim.
	if _arms_root:
		var reach_raw := (1.0 - _reach_t) / 0.30 if _reach_t > 0.70 else _reach_t / 0.70
		var reach_curve := sin(clampf(reach_raw, 0.0, 1.0) * PI * 0.5) if _reach_t > 0.0 else 0.0
		var down_widen := clampf((-pitch - 0.35) / 0.9, 0.0, 1.0)
		var damped_pitch := clampf(pitch * 0.45, -0.58, 0.95)
		var eff_pitch := lerpf(damped_pitch, pitch, reach_curve)
		_arms_root.position = Vector3(0.0, eye_height, 0.0)
		_arms_root.rotation = Vector3(eff_pitch, yaw, 0.0)

		var idle_bob := sin(_idle_t * 2.2) * 0.008
		var swing := sin(_walk_phase + PI) * (0.09 if sprinting else 0.055) * minf(move_amt, 1.2) if on_floor else 0.0
		var air_lift := (0.10 if is_gliding else clampf(absf(vel.y) * 0.006, 0.0, 0.07)) if not on_floor else 0.0
		var glide_spread := 0.14 if is_gliding else 0.0

		var lh_pos := Vector3(-0.32 - down_widen * 0.07 - glide_spread, -0.27 + idle_bob + air_lift - down_widen * 0.04, -0.37 + down_widen * 0.08 - swing)
		var rh_base := Vector3(0.32 + down_widen * 0.07 + glide_spread, -0.27 - idle_bob + air_lift - down_widen * 0.04, -0.37 + down_widen * 0.08 + swing)
		var rh_reach := Vector3(0.11, -0.10, -0.70)
		var rh_pos := rh_base.lerp(rh_reach, reach_curve)

		_left_hand.position = lh_pos
		_right_hand.position = rh_pos

		# Left hand at -X rotates negative yaw (-0.42) inward toward center & +0.34 roll (thumb edge up-inward)
		# Right hand at +X rotates positive yaw (+0.42) inward toward center & -0.34 roll
		_left_hand.rotation = Vector3(0.12 + swing * 2.4 + (0.28 if is_gliding else 0.0), -0.42, 0.34 - (0.25 if is_gliding else 0.0))
		var rh_rest_rot := Vector3(0.12 - swing * 2.4 + (0.28 if is_gliding else 0.0), 0.42, -0.34 + (0.25 if is_gliding else 0.0))
		var rh_reach_rot := Vector3(-0.16, 0.24, -0.18)
		_right_hand.rotation = rh_rest_rot.lerp(rh_reach_rot, reach_curve)

	# Airborne downward Landing Target Ring
	if _drop_ring:
		if not visible_body or on_floor or world_space == null or (global_position.y < -4.0 and global_position.y > -36.0):
			_drop_ring.visible = false
		else:
			var from_p := global_position + Vector3(0.0, 0.25, 0.0)
			var to_p := from_p - Vector3(0.0, 32.0, 0.0)
			var rq := PhysicsRayQueryParameters3D.create(from_p, to_p, 5)
			rq.exclude = ex_typed
			var hit := world_space.intersect_ray(rq)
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
