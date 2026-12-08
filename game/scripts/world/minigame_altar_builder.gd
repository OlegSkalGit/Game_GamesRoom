extends RefCounted

## Builds reusable obsidian crystal minigame altars for world realms.
static func create_altar(
	parent: Node3D,
	world_pos: Vector3,
	aid: String,
	title: String,
	accent_col: Color,
	claimed_col: Color,
	stone_col: Color = Color(0.11, 0.10, 0.13)
) -> Dictionary:
	var root := Node3D.new()
	root.name = "GameAltar_%s" % aid
	root.position = world_pos
	parent.add_child(root)

	var st_mat := StandardMaterial3D.new()
	st_mat.albedo_color = stone_col
	st_mat.roughness = 0.78

	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.18, 0.22, 1.18)
	base.mesh = bm
	base.material_override = st_mat
	base.position = Vector3(0.0, 0.11, 0.0)
	root.add_child(base)

	var shaft := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.50, 0.84, 0.50)
	shaft.mesh = sm
	shaft.material_override = st_mat
	shaft.position = Vector3(0.0, 0.64, 0.0)
	root.add_child(shaft)

	var table := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.86, 0.14, 0.86)
	table.mesh = tm
	table.material_override = st_mat
	table.position = Vector3(0.0, 1.12, 0.0)
	root.add_child(table)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = accent_col
	ring_mat.emission_enabled = true
	ring_mat.emission = accent_col
	ring_mat.emission_energy_multiplier = 2.6

	var ring := MeshInstance3D.new()
	var trm := TorusMesh.new()
	trm.inner_radius = 0.68
	trm.outer_radius = 0.80
	trm.rings = 14
	trm.ring_segments = 8
	ring.mesh = trm
	ring.material_override = ring_mat
	ring.position = Vector3(0.0, 0.04, 0.0)
	root.add_child(ring)

	var crys_mat := StandardMaterial3D.new()
	crys_mat.albedo_color = accent_col.lerp(Color.WHITE, 0.25)
	crys_mat.emission_enabled = true
	crys_mat.emission = accent_col
	crys_mat.emission_energy_multiplier = 4.0
	crys_mat.roughness = 0.18

	var crystal := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.28
	cm.height = 0.68
	cm.radial_segments = 4
	cm.rings = 2
	crystal.mesh = cm
	crystal.material_override = crys_mat
	crystal.position = Vector3(0.0, 1.66, 0.0)
	root.add_child(crystal)

	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.position = Vector3(0.0, 1.0, 0.0)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.25, 2.1, 1.25)
	cs.shape = box
	body.add_child(cs)
	body.set_meta("interact_id", aid)
	body.set_meta("interact_title", title)
	root.add_child(body)

	return {
		"id": aid,
		"pos": world_pos,
		"used": false,
		"root": root,
		"crystal": crystal,
		"ring": ring,
		"crys_mat": crys_mat,
		"ring_mat": ring_mat,
		"body": body,
		"base_y": 1.66,
		"accent_col": accent_col,
		"claimed_col": claimed_col,
	}


static func set_altar_used(info: Dictionary, used: bool) -> void:
	info["used"] = used
	var col: Color = (info["claimed_col"] if used else info["accent_col"]) as Color
	var crys_mat: StandardMaterial3D = info.get("crys_mat")
	if crys_mat:
		crys_mat.albedo_color = col.lerp(Color.WHITE, 0.22)
		crys_mat.emission = col
		crys_mat.emission_energy_multiplier = 2.0 if used else 4.0
	var ring_mat: StandardMaterial3D = info.get("ring_mat")
	if ring_mat:
		ring_mat.albedo_color = col
		ring_mat.emission = col
		ring_mat.emission_energy_multiplier = 1.1 if used else 2.6
