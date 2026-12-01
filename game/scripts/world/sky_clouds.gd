class_name SkyClouds
extends Node3D

# Interactive 3D Sky Parkour Clouds (~100 floating clouds across the entire valley):
# - Starting cloud sits directly outside the top doorway of the Ferris Wheel
# - Standing on a cloud lets you rest stably; jumping from any cloud launches ~6.5x higher
# - Landing on each new cloud awards bonus chips and updates persistent state

signal cloud_bonus_awarded(cloud_idx: int, bonus: int, visited_count: int, total_count: int)

const TARGET_STEP_XZ := 13.4
const MAX_STEP_DY := 4.7
const BASE_BONUS := 25
const TIER_BONUS := 10

var clouds: Array[Dictionary] = [] # {"pos": Vector3, "radius": float, "tier": int, "parent": int, "puff_start": int, "puff_count": int}
var _visited: Dictionary = {}
var _puff_mm: MultiMeshInstance3D
var _beacon_mm: MultiMeshInstance3D
var _puff_tfs: Array[Transform3D] = []
var _anim_t: float = 0.0
var _bounce_t: Dictionary = {} # cloud_idx -> float remaining squash/pulse time


func setup(ferris_pos: Vector3, ferris_rot_y: float) -> void:
	_build_layout(ferris_pos, ferris_rot_y)
	_build_geometry_and_colliders()
	_refresh_visual_states()


func _build_layout(ferris_pos: Vector3, ferris_rot_y: float) -> void:
	clouds.clear()
	var door_dir := Vector3(sin(ferris_rot_y), 0.0, cos(ferris_rot_y)).normalized()
	var start_pos := ferris_pos + door_dir * 6.4 + Vector3(0.0, 20.9, 0.0) # Top cabin floor is ~21.56m above ferris_pos
	clouds.append({
		"pos": start_pos,
		"radius": 3.4,
		"tier": 0,
		"parent": -1,
		"puff_start": 0,
		"puff_count": 0
	})

	# Main Spine: Ferris Top -> West Mirror Lake -> Casino Sky-Deck -> High Summit Crown Spiral (y = 35m..130m)
	var spine_end := _append_chain(0, [
		Vector3(-60.0, 41.0, 14.0),
		Vector3(-64.0, 47.0, -22.0),
		Vector3(-22.0, 55.0, -8.0),
		Vector3(16.0, 65.0, 10.0),
		Vector3(38.0, 77.0, -18.0),
		Vector3(12.0, 91.0, 20.0),
		Vector3(-24.0, 105.0, 8.0),
		Vector3(-8.0, 118.0, -20.0),
		Vector3(4.0, 130.0, 0.0)
	], 3.3)

	# Branch A: North & North-East Mountain Rim (from Spine Lake cloud)
	var lake_branch := _find_nearest_cloud(Vector3(-64.0, 47.0, -22.0))
	_append_chain(lake_branch, [
		Vector3(-22.0, 54.0, -76.0),
		Vector3(58.0, 68.0, -130.0),
		Vector3(146.0, 82.0, -74.0)
	], 3.2)

	# Branch B: East Forest Lake & South-East Corkscrew Sky-Way (from Casino Sky-Deck)
	var east_branch := _find_nearest_cloud(Vector3(16.0, 65.0, 10.0))
	_append_chain(east_branch, [
		Vector3(78.0, 74.0, 48.0),
		Vector3(136.0, 86.0, 116.0),
		Vector3(168.0, 97.0, 46.0)
	], 3.2)

	# Branch C: South Scenic Pond & West Cliff Loop (from Starter Stairway)
	var south_branch := mini(1, clouds.size() - 1)
	_append_chain(south_branch, [
		Vector3(-26.0, 46.0, 74.0),
		Vector3(6.0, 54.0, 128.0),
		Vector3(-76.0, 67.0, 134.0),
		Vector3(-150.0, 81.0, 66.0)
	], 3.2)

	# Branch D: High Cross-Valley Sky Bridge linking Summit Crown Westward
	if spine_end >= 0:
		_append_chain(spine_end, [
			Vector3(-30.0, 128.0, -12.0),
			Vector3(-58.0, 125.0, -20.0)
		], 3.35)


func _find_nearest_cloud(target: Vector3) -> int:
	var best_i := 0
	var best_d := 1e9
	for i: int in range(clouds.size()):
		var d := (clouds[i]["pos"] as Vector3).distance_to(target)
		if d < best_d:
			best_d = d
			best_i = i
	return best_i


func _tier_for_height(y: float) -> int:
	if y >= 115.0:
		return 3
	if y >= 85.0:
		return 2
	if y >= 58.0:
		return 1
	return 0


func _append_chain(start_parent: int, waypoints: Array[Vector3], base_rad: float) -> int:
	var prev_idx := start_parent
	for wp: Vector3 in waypoints:
		var p_from: Vector3 = clouds[prev_idx]["pos"]
		var clamped_wp := Vector3(clampf(wp.x, -206.0, 206.0), wp.y, clampf(wp.z, -206.0, 206.0))
		var d_xz := Vector2(clamped_wp.x - p_from.x, clamped_wp.z - p_from.z).length()
		var dy := absf(clamped_wp.y - p_from.y)
		var steps := maxi(1, maxi(int(ceil(d_xz / TARGET_STEP_XZ)), int(ceil(dy / MAX_STEP_DY))))
		var perp := Vector3(-(clamped_wp.z - p_from.z), 0.0, clamped_wp.x - p_from.x)
		if perp.length_squared() > 0.01:
			perp = perp.normalized()
		for s: int in range(1, steps + 1):
			var u := float(s) / float(steps)
			var pos := p_from.lerp(clamped_wp, u)
			if s < steps:
				var sway := sin(float(clouds.size()) * 1.15) * 0.75
				pos.x = clampf(pos.x + perp.x * sway, -206.0, 206.0)
				pos.z = clampf(pos.z + perp.z * sway, -206.0, 206.0)
			var idx := clouds.size()
			var r := clampf(base_rad - float(_tier_for_height(pos.y)) * 0.08 + fposmod(float(idx) * 0.37, 0.4), 2.75, 3.45)
			clouds.append({
				"pos": pos,
				"radius": r,
				"tier": _tier_for_height(pos.y),
				"parent": prev_idx,
				"puff_start": 0,
				"puff_count": 0
			})
			prev_idx = idx
	return prev_idx


func _build_geometry_and_colliders() -> void:
	_puff_tfs.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210

	for i: int in range(clouds.size()):
		var c: Dictionary = clouds[i]
		var pos: Vector3 = c["pos"]
		var rad: float = float(c["radius"])

		# Solid walkable disk collider (top surface at pos.y)
		var sb := StaticBody3D.new()
		sb.name = "SkyCloudCol_%d" % i
		sb.collision_layer = 1
		sb.collision_mask = 0
		sb.position = pos - Vector3(0.0, 0.32, 0.0)
		sb.set_meta("sky_cloud_idx", i)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = rad * 0.94
		cyl.height = 0.64
		cs.shape = cyl
		sb.add_child(cs)
		add_child(sb)

		# 5 overlapping decorative puffs per cloud rendered via a single MultiMeshInstance3D
		var p_start := _puff_tfs.size()
		_puff_tfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(rad * 1.04, 0.56, rad * 1.04)), pos - Vector3(0.0, 0.26, 0.0)))
		for k: int in range(4):
			var ang := float(k) * (TAU * 0.25) + rng.randf_range(-0.35, 0.35)
			var off_r := rad * rng.randf_range(0.38, 0.56)
			var sub_r := rad * rng.randf_range(0.46, 0.62)
			var p_sub := pos + Vector3(cos(ang) * off_r, -0.34 + rng.randf_range(-0.10, 0.04), sin(ang) * off_r)
			_puff_tfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(sub_r, sub_r * 0.52, sub_r)), p_sub))
		c["puff_start"] = p_start
		c["puff_count"] = _puff_tfs.size() - p_start

	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 16
	sph.rings = 8

	var c_mat := StandardMaterial3D.new()
	c_mat.vertex_color_use_as_albedo = true
	c_mat.roughness = 0.92
	c_mat.metallic = 0.0
	c_mat.emission_enabled = true
	c_mat.emission = Color(0.55, 0.64, 0.78)
	c_mat.emission_energy_multiplier = 0.22

	var p_mm := MultiMesh.new()
	p_mm.transform_format = MultiMesh.TRANSFORM_3D
	p_mm.use_colors = true
	p_mm.mesh = sph
	p_mm.instance_count = _puff_tfs.size()
	for pi: int in range(_puff_tfs.size()):
		p_mm.set_instance_transform(pi, _puff_tfs[pi])
		p_mm.set_instance_color(pi, Color(0.98, 0.97, 0.94))

	_puff_mm = MultiMeshInstance3D.new()
	_puff_mm.name = "SkyCloudsMultiMesh"
	_puff_mm.multimesh = p_mm
	_puff_mm.material_override = c_mat
	_puff_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_puff_mm)

	# Glowing golden halo beacons over unvisited clouds (hidden via zero-scale once collected)
	var ring_m := TorusMesh.new()
	ring_m.inner_radius = 0.62
	ring_m.outer_radius = 0.80
	ring_m.rings = 18
	ring_m.ring_segments = 8
	var r_mat := StandardMaterial3D.new()
	r_mat.albedo_color = Color(1.0, 0.86, 0.28)
	r_mat.emission_enabled = true
	r_mat.emission = Color(1.0, 0.82, 0.22)
	r_mat.emission_energy_multiplier = 2.4
	r_mat.roughness = 0.25

	var b_mm := MultiMesh.new()
	b_mm.transform_format = MultiMesh.TRANSFORM_3D
	b_mm.mesh = ring_m
	b_mm.instance_count = clouds.size()
	_beacon_mm = MultiMeshInstance3D.new()
	_beacon_mm.name = "SkyCloudBeaconsMultiMesh"
	_beacon_mm.multimesh = b_mm
	_beacon_mm.material_override = r_mat
	_beacon_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beacon_mm)


func _refresh_visual_states() -> void:
	if _puff_mm and _puff_mm.multimesh:
		for i: int in range(clouds.size()):
			var c: Dictionary = clouds[i]
			var is_vis := _visited.has(i)
			var base_col := Color(0.76, 0.94, 1.0) if is_vis else Color(0.99, 0.97, 0.92)
			var ps := int(c["puff_start"])
			var pc := int(c["puff_count"])
			for j: int in range(ps, ps + pc):
				var shade := base_col if j == ps else base_col.darkened(0.05)
				_puff_mm.multimesh.set_instance_color(j, shade)
	_sync_beacons()


func _sync_beacons() -> void:
	if _beacon_mm == null or _beacon_mm.multimesh == null:
		return
	for i: int in range(clouds.size()):
		if _visited.has(i):
			_beacon_mm.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
		else:
			var pos: Vector3 = clouds[i]["pos"]
			var bob := sin(_anim_t * 2.4 + float(i) * 0.65) * 0.14
			var rot := Basis(Vector3.UP, _anim_t * 1.35 + float(i) * 0.4) * Basis(Vector3.RIGHT, 0.35)
			_beacon_mm.multimesh.set_instance_transform(i, Transform3D(rot, pos + Vector3(0.0, 0.72 + bob, 0.0)))


func _process(delta: float) -> void:
	if not visible:
		return
	_anim_t += delta
	_sync_beacons()
	if not _bounce_t.is_empty() and _puff_mm and _puff_mm.multimesh:
		var keys := _bounce_t.keys()
		for k in keys:
			var ci := int(k)
			var rem := float(_bounce_t[ci]) - delta
			var c: Dictionary = clouds[ci]
			var ps := int(c["puff_start"])
			var pc := int(c["puff_count"])
			if rem <= 0.0:
				_bounce_t.erase(ci)
				for j: int in range(ps + 1, ps + pc):
					_puff_mm.multimesh.set_instance_transform(j, _puff_tfs[j])
			else:
				_bounce_t[ci] = rem
				var u := 1.0 - rem / 0.36
				var stretch := 1.0 + sin(u * PI) * 0.14
				var cp: Vector3 = c["pos"]
				for j: int in range(ps + 1, ps + pc):
					var tf: Transform3D = _puff_tfs[j]
					var rel := tf.origin - cp
					_puff_mm.multimesh.set_instance_transform(j, Transform3D(tf.basis.scaled(Vector3(stretch, 1.0 / stretch, stretch)), cp + Vector3(rel.x * stretch, rel.y, rel.z * stretch)))


func trigger_jump_puff(idx: int) -> void:
	if idx >= 0 and idx < clouds.size():
		_bounce_t[idx] = 0.36


func visit_cloud(idx: int) -> int:
	if idx < 0 or idx >= clouds.size():
		return 0
	if _visited.has(idx):
		return 0
	_visited[idx] = true
	_bounce_t[idx] = 0.36
	_refresh_visual_states()
	var bonus := BASE_BONUS + int(clouds[idx]["tier"]) * TIER_BONUS
	cloud_bonus_awarded.emit(idx, bonus, _visited.size(), clouds.size())
	return bonus


func get_visited_count() -> int:
	return _visited.size()


func get_total_count() -> int:
	return clouds.size()


func is_all_reachable_from_start() -> bool:
	if clouds.is_empty():
		return false
	var seen := {0: true}
	var queue: Array[int] = [0]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var p0: Vector3 = clouds[cur]["pos"]
		for j: int in range(clouds.size()):
			if seen.has(j):
				continue
			var p1: Vector3 = clouds[j]["pos"]
			var dy := p1.y - p0.y
			var d_xz := Vector2(p1.x - p0.x, p1.z - p0.z).length()
			# Max walk+cloud-jump peak height is ~8.3m (v=15.8); require comfortable dy <= 4.9m & d_xz <= 14.0m
			if dy <= 4.9 and dy >= -14.0 and d_xz <= 14.0:
				seen[j] = true
				queue.append(j)
	return seen.size() == clouds.size()


func reset_state() -> void:
	_visited.clear()
	_bounce_t.clear()
	_refresh_visual_states()


func get_save_state() -> Dictionary:
	var vis_arr: Array[int] = []
	for k in _visited.keys():
		vis_arr.append(int(k))
	vis_arr.sort()
	return {"visited": vis_arr}


func apply_save_state(st: Dictionary) -> void:
	_visited.clear()
	_bounce_t.clear()
	var arr: Variant = st.get("visited", [])
	if arr is Array:
		for v in (arr as Array):
			var idx := int(v)
			if idx >= 0 and idx < clouds.size():
				_visited[idx] = true
	_refresh_visual_states()
