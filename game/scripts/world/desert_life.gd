class_name DesertLife
extends RefCounted

## Procedural photorealistic desert flora & fauna (0 KB new heavy assets):
## - Saguaro cacti (fluted 10-rib trunk, curved upward elbow arms, corked base)
## - Prickly pear / Opuntia (branching glaucous pads with crimson tuna fruit)
## - Golden barrel cacti (deeply ribbed spheres with golden crown & woolly apex)
## - Desert thorn bushes / creosote scrub + rolling wind-driven tumbleweeds
## - Desert collared lizards (broad head, double black/white neck collar, whip tail, darting AI)
## - Dromedary camels (single hump, S-curve neck, stilt legs, padded feet, Bedouin saddle packs)
## - Bare gnarled dead desert trees (flared roots, bleached driftwood bark, skeletal forked twigs)
## - Desert vultures (two-tone dihedral soaring wings, fingered tips, ruff collar, bald head; circle, swoop near player & perch on tree branches)

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}


static func clear_cache() -> void:
	_mesh_cache.clear()
	_mat_cache.clear()


static func _get_mat(key: String, col: Color, rough: float = 0.88, metal: float = 0.0, use_vcol: bool = false) -> StandardMaterial3D:
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.vertex_color_use_as_albedo = use_vcol
	if use_vcol:
		m.vertex_color_is_srgb = true
	_mat_cache[key] = m
	return m


static func _append_mesh(st: SurfaceTool, mesh: Mesh, tf: Transform3D, col: Color) -> void:
	var arr := mesh.surface_get_arrays(0) if mesh.get_surface_count() > 0 else []
	if arr.is_empty():
		return
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var has_idx := not idx.is_empty()
	var cnt := idx.size() if has_idx else verts.size()
	for i in range(cnt):
		var vi := idx[i] if has_idx else i
		st.set_color(col)
		if norms.size() > vi:
			st.set_normal((tf.basis * norms[vi]).normalized())
		st.add_vertex(tf * verts[vi])


static func _add_ribbed_seg(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, ribs: int, rib_amp: float, col_bot: Color, col_top: Color) -> void:
	var axis := p1 - p0
	var h := maxf(axis.length(), 0.001)
	var up := axis / h
	var ref := Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.FORWARD
	var rx := up.cross(ref).normalized()
	var rz := up.cross(rx).normalized()
	var segs := ribs * 2
	for i in range(segs):
		var a0 := float(i) * TAU / float(segs)
		var a1 := float(i + 1) * TAU / float(segs)
		var k0 := 1.0 + rib_amp if (i % 2 == 0) else 1.0 - rib_amp * 0.72
		var k1 := 1.0 + rib_amp if ((i + 1) % 2 == 0) else 1.0 - rib_amp * 0.72
		var v00 := p0 + (rx * cos(a0) + rz * sin(a0)) * (r0 * k0)
		var v10 := p0 + (rx * cos(a1) + rz * sin(a1)) * (r0 * k1)
		var v01 := p1 + (rx * cos(a0) + rz * sin(a0)) * (r1 * k0)
		var v11 := p1 + (rx * cos(a1) + rz * sin(a1)) * (r1 * k1)
		var n := (v10 - v00).cross(v01 - v00).normalized()
		if n.dot((v00 + v10) * 0.5 - p0) < 0.0:
			n = -n
		st.set_normal(n); st.set_color(col_bot); st.add_vertex(v00)
		st.set_normal(n); st.set_color(col_top); st.add_vertex(v11)
		st.set_normal(n); st.set_color(col_bot); st.add_vertex(v10)
		st.set_normal(n); st.set_color(col_bot); st.add_vertex(v00)
		st.set_normal(n); st.set_color(col_top); st.add_vertex(v01)
		st.set_normal(n); st.set_color(col_top); st.add_vertex(v11)


static func get_saguaro_mesh(variant: int = 0) -> ArrayMesh:
	var k := "saguaro_%d" % variant
	if _mesh_cache.has(k):
		return _mesh_cache[k] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_cork := Color(0.32, 0.27, 0.18)
	var col_body := Color(0.14, 0.26, 0.11)
	var col_tip := Color(0.20, 0.34, 0.14)
	var col_bloom := Color(0.94, 0.88, 0.64)
	var h := 5.8 if variant == 0 else (4.8 if variant == 1 else 6.6)
	# Corked base -> swollen fluted mid-trunk -> slightly tapered crown
	_add_ribbed_seg(st, Vector3(0, -0.35, 0), Vector3(0, 0.9, 0), 0.34, 0.36, 9, 0.14, col_cork, col_body)
	_add_ribbed_seg(st, Vector3(0, 0.9, 0), Vector3(0, h * 0.72, 0), 0.36, 0.38, 9, 0.15, col_body, col_body)
	_add_ribbed_seg(st, Vector3(0, h * 0.72, 0), Vector3(0, h, 0), 0.38, 0.26, 9, 0.14, col_body, col_tip)
	var cap := SphereMesh.new(); cap.radius = 0.27; cap.height = 0.50; cap.radial_segments = 10; cap.rings = 5
	_append_mesh(st, cap, Transform3D(Basis.IDENTITY, Vector3(0, h, 0)), col_tip)
	# Subtle cream blossom tuft on mature variants
	if variant != 1:
		var fl := SphereMesh.new(); fl.radius = 0.14; fl.height = 0.18; fl.radial_segments = 7; fl.rings = 4
		_append_mesh(st, fl, Transform3D(Basis.IDENTITY, Vector3(0.06, h + 0.24, 0.04)), col_bloom)
	# Iconic curved upward elbow arms with seamless elbow joint spheres
	var arm_specs: Array = [
		{"y": h * 0.40, "dir": Vector3(1, 0, 0.12).normalized(), "out": 1.05, "up": 1.85},
		{"y": h * 0.52, "dir": Vector3(-0.96, 0, -0.26).normalized(), "out": 0.92, "up": 1.55},
	]
	if variant == 2:
		arm_specs.append({"y": h * 0.62, "dir": Vector3(0.18, 0, 0.98).normalized(), "out": 0.85, "up": 1.35})
	elif variant == 1:
		arm_specs.remove_at(1)
	var jnt := SphereMesh.new(); jnt.radius = 0.22; jnt.height = 0.44; jnt.radial_segments = 8; jnt.rings = 4
	for asp: Dictionary in arm_specs:
		var ay := float(asp["y"])
		var adir: Vector3 = asp["dir"]
		var aout := float(asp["out"])
		var aup := float(asp["up"])
		var p_root := Vector3(0, ay, 0) + adir * 0.14
		var p_elbow := p_root + adir * (aout * 0.68) + Vector3(0, -0.05, 0)
		var p_bend := p_root + adir * aout + Vector3(0, 0.42, 0)
		var p_top := p_root + adir * (aout * 1.02) + Vector3(0, aup, 0)
		_add_ribbed_seg(st, p_root, p_elbow, 0.19, 0.21, 7, 0.14, col_body, col_body)
		_append_mesh(st, jnt, Transform3D(Basis.IDENTITY, p_elbow), col_body)
		_add_ribbed_seg(st, p_elbow, p_bend, 0.21, 0.24, 7, 0.14, col_body, col_body)
		_append_mesh(st, jnt, Transform3D(Basis.IDENTITY, p_bend), col_body)
		_add_ribbed_seg(st, p_bend, p_top, 0.24, 0.19, 7, 0.14, col_body, col_tip)
		var acap := SphereMesh.new(); acap.radius = 0.20; acap.height = 0.36; acap.radial_segments = 8; acap.rings = 4
		_append_mesh(st, acap, Transform3D(Basis.IDENTITY, p_top), col_tip)
	var mesh := st.commit()
	_mesh_cache[k] = mesh
	return mesh


static func get_prickly_pear_mesh() -> ArrayMesh:
	if _mesh_cache.has("prickly_pear"):
		return _mesh_cache["prickly_pear"] as ArrayMesh
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pad_base := SphereMesh.new(); pad_base.radius = 0.36; pad_base.height = 0.90; pad_base.radial_segments = 7; pad_base.rings = 4
	var fruit_m := SphereMesh.new(); fruit_m.radius = 0.085; fruit_m.height = 0.17; fruit_m.radial_segments = 5; fruit_m.rings = 3
	var col_glaucous := Color(0.18, 0.31, 0.14)
	var col_edge := Color(0.24, 0.38, 0.17)
	var col_fruit := Color(0.68, 0.10, 0.16)
	var pads := [
		{"pos": Vector3(0.0, 0.30, 0.0), "rot": Vector3(0.05, 0.2, 0.08), "sc": Vector3(1.0, 1.0, 0.26), "c": col_glaucous},
		{"pos": Vector3(-0.32, 0.72, 0.08), "rot": Vector3(0.18, 0.75, 0.48), "sc": Vector3(0.92, 0.94, 0.24), "c": col_glaucous},
		{"pos": Vector3(0.34, 0.70, -0.06), "rot": Vector3(-0.14, -0.5, -0.45), "sc": Vector3(0.90, 0.92, 0.24), "c": col_edge},
		{"pos": Vector3(0.04, 0.78, 0.24), "rot": Vector3(0.45, 0.15, 0.08), "sc": Vector3(0.82, 0.85, 0.24), "c": col_glaucous},
		{"pos": Vector3(-0.48, 1.24, 0.18), "rot": Vector3(0.10, 1.1, 0.22), "sc": Vector3(0.76, 0.78, 0.22), "c": col_edge},
		{"pos": Vector3(0.46, 1.18, -0.18), "rot": Vector3(-0.12, -0.8, -0.25), "sc": Vector3(0.74, 0.80, 0.22), "c": col_edge},
		{"pos": Vector3(-0.12, 1.28, -0.14), "rot": Vector3(-0.22, 0.35, -0.16), "sc": Vector3(0.72, 0.74, 0.22), "c": col_glaucous},
	]
	for pd: Dictionary in pads:
		var tf := Transform3D(Basis.from_euler(pd["rot"] as Vector3).scaled(pd["sc"] as Vector3), pd["pos"] as Vector3)
		_append_mesh(st, pad_base, tf, pd["c"] as Color)
	# Ripe crimson tuna fruits on upper pad rims
	for fp: Vector3 in [Vector3(-0.56, 1.56, 0.18), Vector3(-0.40, 1.60, 0.22), Vector3(0.50, 1.52, -0.20), Vector3(-0.12, 1.62, -0.14), Vector3(0.18, 1.12, 0.38)]:
		_append_mesh(st, fruit_m, Transform3D(Basis.IDENTITY, fp), col_fruit)
	var mesh := st.commit()
	_mesh_cache["prickly_pear"] = mesh
	return mesh


static func get_barrel_cactus_mesh() -> ArrayMesh:
	if _mesh_cache.has("barrel"):
		return _mesh_cache["barrel"] as ArrayMesh
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_green := Color(0.22, 0.36, 0.09)
	var col_spine := Color(0.78, 0.60, 0.14)
	var col_wool := Color(0.84, 0.76, 0.44)
	_add_ribbed_seg(st, Vector3(0, -0.05, 0), Vector3(0, 0.28, 0), 0.32, 0.50, 12, 0.18, col_green, col_green)
	_add_ribbed_seg(st, Vector3(0, 0.28, 0), Vector3(0, 0.68, 0), 0.50, 0.44, 12, 0.18, col_green, col_spine)
	_add_ribbed_seg(st, Vector3(0, 0.68, 0), Vector3(0, 0.86, 0), 0.44, 0.22, 12, 0.16, col_spine, col_spine)
	var cap := SphereMesh.new(); cap.radius = 0.22; cap.height = 0.16; cap.radial_segments = 8; cap.rings = 3
	_append_mesh(st, cap, Transform3D(Basis.IDENTITY, Vector3(0, 0.88, 0)), col_wool)
	var mesh := st.commit()
	_mesh_cache["barrel"] = mesh
	return mesh


static func get_thorn_bush_mesh() -> ArrayMesh:
	if _mesh_cache.has("thorn_bush"):
		return _mesh_cache["thorn_bush"] as ArrayMesh
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var twig := CylinderMesh.new(); twig.top_radius = 0.018; twig.bottom_radius = 0.048; twig.height = 0.95; twig.radial_segments = 4; twig.rings = 1
	var tuft := SphereMesh.new(); tuft.radius = 0.24; tuft.height = 0.26; tuft.radial_segments = 5; tuft.rings = 3
	var col_wood := Color(0.24, 0.16, 0.10)
	var col_leaf := Color(0.26, 0.30, 0.12)
	var col_dry := Color(0.38, 0.30, 0.14)
	for i in range(9):
		var a := float(i) * TAU / 9.0 + 0.22
		var tilt := 0.82 + float(i % 3) * 0.18
		var basis := Basis.from_euler(Vector3(cos(a) * tilt, a, sin(a) * tilt))
		var p := Vector3(sin(a) * 0.12, 0.22, cos(a) * 0.12)
		_append_mesh(st, twig, Transform3D(basis, p), col_wood)
		var mid := p + basis.y * 0.24
		var tip := p + basis.y * 0.46
		_append_mesh(st, tuft, Transform3D(Basis.from_scale(Vector3(1.1, 0.65, 0.95)), mid), col_leaf if (i % 2 == 0) else col_dry)
		_append_mesh(st, tuft, Transform3D(Basis.from_scale(Vector3(0.85, 0.58, 0.80)), tip), col_dry if (i % 3 == 0) else col_leaf)
	var mesh := st.commit()
	_mesh_cache["thorn_bush"] = mesh
	return mesh


static func get_agave_mesh() -> ArrayMesh:
	# Desert Agave / Yucca rosette: 18 tapered pointed blue-green sword blades in 3 spiraling tiers + flower stalk
	if _mesh_cache.has("agave"):
		return _mesh_cache["agave"] as ArrayMesh
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_core := Color(0.14, 0.30, 0.24)
	var col_mid := Color(0.24, 0.44, 0.34)
	var col_tip := Color(0.46, 0.38, 0.20)
	var tiers := [[6, 0.0, 0.34, 0.90, col_core], [6, 0.52, 0.72, 1.22, col_mid], [6, 0.26, 1.12, 1.32, col_mid]]
	for tr: Array in tiers:
		var cnt := int(tr[0]); var ph := float(tr[1]); var tilt := float(tr[2]); var sc := float(tr[3])
		var bc: Color = tr[4]
		for i in range(cnt):
			var a := float(i) * TAU / float(cnt) + ph
			var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, tilt)
			var tf := Transform3D(b.scaled(Vector3(1.0, sc, 1.0)), Vector3.ZERO)
			var bl := tf * Vector3(-0.11, 0.0, 0.0)
			var br := tf * Vector3(0.11, 0.0, 0.0)
			var bm := tf * Vector3(0.0, 0.04, 0.05)
			var mid_l := tf * Vector3(-0.085, 0.58, -0.02)
			var mid_r := tf * Vector3(0.085, 0.58, -0.02)
			var mid_c := tf * Vector3(0.0, 0.58, 0.03)
			var tip := tf * Vector3(0.0, 1.08, -0.07)
			var add_tri := func(p0: Vector3, p1: Vector3, p2: Vector3, c0: Color, c1: Color, c2: Color) -> void:
				var n := (p1 - p0).cross(p2 - p0).normalized()
				st.set_normal(n); st.set_color(c0); st.add_vertex(p0)
				st.set_normal(n); st.set_color(c1); st.add_vertex(p1)
				st.set_normal(n); st.set_color(c2); st.add_vertex(p2)
			add_tri.call(bl, mid_l, bm, bc, bc.lightened(0.05), bc)
			add_tri.call(bm, mid_l, mid_c, bc, bc.lightened(0.05), bc.lightened(0.06))
			add_tri.call(bm, mid_c, br, bc, bc.lightened(0.06), bc)
			add_tri.call(br, mid_c, mid_r, bc, bc.lightened(0.06), bc.lightened(0.05))
			add_tri.call(mid_l, tip, mid_c, bc.lightened(0.05), col_tip, bc.lightened(0.06))
			add_tri.call(mid_c, tip, mid_r, bc.lightened(0.06), col_tip, bc.lightened(0.05))
	var stalk := CylinderMesh.new(); stalk.top_radius = 0.025; stalk.bottom_radius = 0.062; stalk.height = 2.3; stalk.radial_segments = 6
	_append_mesh(st, stalk, Transform3D(Basis.IDENTITY, Vector3(0, 1.15, 0)), Color(0.56, 0.50, 0.30))
	var mesh := st.commit()
	_mesh_cache["agave"] = mesh
	return mesh


static func _get_driftwood_mesh() -> ArrayMesh:
	if _mesh_cache.has("driftwood"):
		return _mesh_cache["driftwood"] as ArrayMesh
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_b := Color(0.92, 0.88, 0.82)
	var c0 := CylinderMesh.new(); c0.top_radius = 0.16; c0.bottom_radius = 0.28; c0.height = 3.2; c0.radial_segments = 7; c0.rings = 2
	_append_mesh(st, c0, Transform3D(Basis.from_euler(Vector3(0.06, 0.0, 0.04)), Vector3.ZERO), col_b)
	var b1 := CylinderMesh.new(); b1.top_radius = 0.06; b1.bottom_radius = 0.14; b1.height = 1.45; b1.radial_segments = 5; b1.rings = 1
	_append_mesh(st, b1, Transform3D(Basis.from_euler(Vector3(0.55, 0.4, 0.72)), Vector3(0.32, 0.55, 0.18)), col_b)
	var b2 := CylinderMesh.new(); b2.top_radius = 0.05; b2.bottom_radius = 0.11; b2.height = 1.15; b2.radial_segments = 5; b2.rings = 1
	_append_mesh(st, b2, Transform3D(Basis.from_euler(Vector3(-0.48, 0.2, -0.68)), Vector3(-0.28, -0.42, -0.14)), col_b)
	var mesh := st.commit()
	_mesh_cache["driftwood"] = mesh
	return mesh


static func _find_glb_mesh(path: String) -> Mesh:
	var k := "glb_m:" + path
	if _mesh_cache.has(k):
		return _mesh_cache[k] as Mesh
	var ps := load(path) as PackedScene
	if not ps:
		return null
	var tmp := ps.instantiate()
	var found: Mesh = null
	var stack: Array[Node] = [tmp]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is MeshInstance3D and not nd.name.to_lower().contains("lod1"):
			found = (nd as MeshInstance3D).mesh
			break
		for ch in nd.get_children():
			stack.append(ch)
	tmp.queue_free()
	if found:
		_mesh_cache[k] = found
	return found


static func _hide_lod1_recursive(n: Node) -> void:
	if n is MeshInstance3D and n.name.to_lower().contains("lod1"):
		(n as MeshInstance3D).visible = false
	for c in n.get_children():
		_hide_lod1_recursive(c)


static func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var ap := _find_anim_player(c)
		if ap: return ap
	return null


static func get_tumbleweed_mesh() -> ArrayMesh:
	if _mesh_cache.has("tumbleweed"):
		return _mesh_cache["tumbleweed"] as ArrayMesh
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_t := Color(0.38, 0.25, 0.12)
	var col_d := Color(0.28, 0.18, 0.09)
	var ring := TorusMesh.new(); ring.inner_radius = 0.40; ring.outer_radius = 0.43; ring.rings = 10; ring.ring_segments = 4
	for i in range(8):
		var rot := Vector3(float(i) * 0.62, float(i) * 1.18, float(i) * 0.47)
		var sc := 0.78 + float(i % 3) * 0.14
		_append_mesh(st, ring, Transform3D(Basis.from_euler(rot).scaled(Vector3(sc, sc * 0.92, sc)), Vector3(sin(float(i)) * 0.05, cos(float(i)) * 0.04, 0)), col_t if i % 2 == 0 else col_d)
	var mesh := st.commit()
	_mesh_cache["tumbleweed"] = mesh
	return mesh


static func build_camel_node(coat_variant: int = 0, with_saddle: bool = true) -> Node3D:
	# Organic dromedary camel (Camelus dromedarius): warm chestnut/amber coat, seamless S-curved neck
	# with throat mane, sloped Roman nose, sculpted haunches/shoulders, blended single hump,
	# calloused knees, broad two-toed sand pads, draped Bedouin blanket & rounded leather bags.
	var root := Node3D.new()
	root.name = "DesertCamel"
	var coats := [Color(0.56, 0.36, 0.19), Color(0.66, 0.46, 0.27), Color(0.43, 0.26, 0.13)]
	var coat := _get_mat("camel_coat_%d" % coat_variant, coats[coat_variant % coats.size()], 0.95)
	var coat_dk := _get_mat("camel_dk_%d" % coat_variant, (coats[coat_variant % coats.size()] as Color).darkened(0.28), 0.96)
	var pad := _get_mat("camel_pad", Color(0.24, 0.17, 0.12), 0.94)
	var saddle := _get_mat("camel_saddle", Color(0.62, 0.14, 0.13), 0.90)
	var trim := _get_mat("camel_trim", Color(0.86, 0.62, 0.18), 0.62)
	var leather := _get_mat("camel_leather", Color(0.32, 0.18, 0.10), 0.84)
	var eye_m := _get_mat("camel_eye", Color(0.04, 0.04, 0.05), 0.24)

	var body := Node3D.new(); body.name = "Body"; root.add_child(body)
	# Blended torso: deep barrel, muscular chest, sloped hindquarters & seamless single teardrop hump
	var rib := SphereMesh.new(); rib.radius = 0.50; rib.height = 1.68; rib.radial_segments = 12; rib.rings = 8
	_add_part(body, rib, coat, Vector3(0.0, 1.56, -0.05), Vector3(88, 0, 0), Vector3(0.92, 1.0, 1.12))
	var chest := SphereMesh.new(); chest.radius = 0.42; chest.height = 0.92; chest.radial_segments = 10; chest.rings = 6
	_add_part(body, chest, coat, Vector3(0.0, 1.48, -0.62), Vector3(72, 0, 0), Vector3(0.88, 1.0, 1.08))
	var rump := SphereMesh.new(); rump.radius = 0.43; rump.height = 0.94; rump.radial_segments = 10; rump.rings = 6
	_add_part(body, rump, coat, Vector3(0.0, 1.50, 0.58), Vector3(106, 0, 0), Vector3(0.90, 1.0, 1.04))
	# Single smooth teardrop dromedary hump (no pinched tier step!)
	var hump := SphereMesh.new(); hump.radius = 0.48; hump.height = 1.24; hump.radial_segments = 14; hump.rings = 8
	_add_part(body, hump, coat, Vector3(0.0, 2.02, 0.06), Vector3(4, 0, 0), Vector3(0.80, 1.0, 1.14))

	# Seamless S-curved neck built from overlapping tapered capsules + joint spheres (facing -Z!)
	var neck_piv := Node3D.new(); neck_piv.name = "NeckPivot"; neck_piv.position = Vector3(0.0, 1.50, -0.78); body.add_child(neck_piv)
	var n_pts := [
		Vector3(0.0, 0.06, 0.12),
		Vector3(0.0, -0.04, -0.26),
		Vector3(0.0, 0.24, -0.58),
		Vector3(0.0, 0.72, -0.76),
		Vector3(0.0, 1.08, -0.84),
	]
	var n_rads := [0.27, 0.22, 0.18, 0.15, 0.13]
	var j_sp := SphereMesh.new(); j_sp.radius = 1.0; j_sp.height = 2.0; j_sp.radial_segments = 10; j_sp.rings = 6
	var n_st := SurfaceTool.new(); n_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	n_st.set_smooth_group(0)
	for ni in range(n_pts.size() - 1):
		_add_taper_limb(n_st, n_pts[ni], n_pts[ni + 1], n_rads[ni], n_rads[ni + 1], 12, coats[coat_variant % coats.size()], coats[coat_variant % coats.size()])
		_append_mesh(n_st, j_sp, Transform3D(Basis.from_scale(Vector3.ONE * n_rads[ni + 1] * 0.98), n_pts[ni + 1]), coats[coat_variant % coats.size()])
	_append_mesh(n_st, j_sp, Transform3D(Basis.from_scale(Vector3.ONE * n_rads[0] * 0.98), n_pts[0]), coats[coat_variant % coats.size()])
	n_st.generate_normals()
	# Soft throat hair / mane tuft along lower S-curve
	var neck_mi := MeshInstance3D.new()
	neck_mi.mesh = n_st.commit()
	neck_mi.material_override = coat
	neck_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	neck_piv.add_child(neck_mi)
	var mane := SphereMesh.new(); mane.radius = 0.085; mane.height = 0.44; mane.radial_segments = 7; mane.rings = 4
	_add_part(neck_piv, mane, coat_dk, Vector3(0.0, -0.10, -0.34), Vector3(68, 0, 0), Vector3(0.55, 1.0, 1.15))

	# Sculpted camel head: tapered cranium, brow ridge, sloped Roman nose, rounded lips, ears & eyes
	var head := Node3D.new(); head.position = Vector3(0.0, 1.10, -0.88); head.rotation_degrees = Vector3(14, 0, 0); neck_piv.add_child(head)
	var cran := SphereMesh.new(); cran.radius = 0.145; cran.height = 0.34; cran.radial_segments = 10; cran.rings = 6
	_add_part(head, cran, coat, Vector3(0.0, 0.04, -0.02), Vector3(88, 0, 0), Vector3(0.86, 1.0, 0.95))
	var bridge := CapsuleMesh.new(); bridge.radius = 0.092; bridge.height = 0.36; bridge.radial_segments = 9; bridge.rings = 4
	_add_part(head, bridge, coat, Vector3(0.0, -0.02, -0.22), Vector3(76, 0, 0), Vector3(0.82, 1.0, 0.92))
	var muzzle := SphereMesh.new(); muzzle.radius = 0.092; muzzle.height = 0.20; muzzle.radial_segments = 9; muzzle.rings = 5
	_add_part(head, muzzle, pad, Vector3(0.0, -0.075, -0.37), Vector3(86, 0, 0), Vector3(0.86, 1.0, 0.88))
	for sx: float in [-0.115, 0.115]:
		var eye := SphereMesh.new(); eye.radius = 0.022; eye.height = 0.044; eye.radial_segments = 6; eye.rings = 4
		_add_part(head, eye, eye_m, Vector3(sx, 0.075, -0.08))
		var ear := CapsuleMesh.new(); ear.radius = 0.032; ear.height = 0.14; ear.radial_segments = 6; ear.rings = 2
		_add_part(head, ear, coat, Vector3(sx * 0.92, 0.175, 0.08), Vector3(-24, 0, -sx * 165.0))

	# Smooth tapering tail hanging behind rump with dark switch tuft
	var tail := CapsuleMesh.new(); tail.radius = 0.032; tail.height = 0.68; tail.radial_segments = 6; tail.rings = 2
	_add_part(body, tail, coat, Vector3(0.0, 1.24, 0.98), Vector3(-14, 0, 0))
	var tip := SphereMesh.new(); tip.radius = 0.068; tip.height = 0.19; tip.radial_segments = 7; tip.rings = 4
	_add_part(body, tip, coat_dk, Vector3(0.0, 0.90, 1.07))

	# 4 articulated dromedary legs: muscular shoulders/thighs, slender cannon bones, calloused knees, split sand pads
	var legs: Array[Node3D] = []
	var leg_pts := [Vector3(-0.25, 1.44, -0.52), Vector3(0.25, 1.44, -0.52), Vector3(-0.25, 1.44, 0.56), Vector3(0.25, 1.44, 0.56)]
	var thigh := CapsuleMesh.new(); thigh.radius = 0.118; thigh.height = 0.66; thigh.radial_segments = 10; thigh.rings = 4
	var up_sh := CylinderMesh.new(); up_sh.top_radius = 0.105; up_sh.bottom_radius = 0.068; up_sh.height = 0.78; up_sh.radial_segments = 10
	var lo_cn := CylinderMesh.new(); lo_cn.top_radius = 0.064; lo_cn.bottom_radius = 0.052; lo_cn.height = 0.68; lo_cn.radial_segments = 10
	var knee := SphereMesh.new(); knee.radius = 0.082; knee.height = 0.15; knee.radial_segments = 8; knee.rings = 4
	var foot := CylinderMesh.new(); foot.top_radius = 0.088; foot.bottom_radius = 0.145; foot.height = 0.095; foot.radial_segments = 10
	for li in range(4):
		var piv := Node3D.new(); piv.position = leg_pts[li]; body.add_child(piv)
		_add_part(piv, thigh, coat, Vector3(0.0, -0.22, 0.0), Vector3(6 if li < 2 else -8, 0, 0), Vector3(0.88, 1.0, 1.08))
		_add_part(piv, up_sh, coat, Vector3(0.0, -0.40, -0.02 if li < 2 else 0.04))
		_add_part(piv, knee, pad, Vector3(0.0, -0.74, -0.02 if li < 2 else 0.06))
		_add_part(piv, lo_cn, coat, Vector3(0.0, -1.07, -0.01 if li < 2 else 0.03))
		_add_part(piv, foot, pad, Vector3(0.0, -1.39, -0.04 if li < 2 else 0.00))
		legs.append(piv)

	# Draped Bedouin saddle blanket hugging hump curve + gold girth strap + rounded leather panniers
	if with_saddle:
		var blk_top := SphereMesh.new(); blk_top.radius = 0.49; blk_top.height = 0.88; blk_top.radial_segments = 12; blk_top.rings = 6
		_add_part(body, blk_top, saddle, Vector3(0.0, 1.88, 0.08), Vector3(90, 0, 0), Vector3(0.95, 1.0, 0.90))
		var trim_ring := TorusMesh.new(); trim_ring.inner_radius = 0.43; trim_ring.outer_radius = 0.50; trim_ring.rings = 14; trim_ring.ring_segments = 5
		_add_part(body, trim_ring, trim, Vector3(0.0, 1.72, 0.08), Vector3(0, 0, 0), Vector3(0.95, 0.65, 1.12))
		var bag := CapsuleMesh.new(); bag.radius = 0.14; bag.height = 0.56; bag.radial_segments = 8; bag.rings = 3
		for sx: float in [-0.50, 0.50]:
			_add_part(body, bag, leather, Vector3(sx, 1.66, 0.08), Vector3(90, 0, 0), Vector3(0.82, 1.0, 1.25))

	# Solid body collider so buggy, horse & player bump off camels cleanly!
	var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0
	var cs := CollisionShape3D.new(); var cy := CylinderShape3D.new()
	cy.radius = 0.85; cy.height = 2.2; cs.shape = cy; cs.position = Vector3(0.0, 1.1, 0.0)
	sb.add_child(cs); root.add_child(sb)

	root.set_meta("legs", legs)
	root.set_meta("neck", neck_piv)
	_apply_vis_range(root, 260.0, false)
	return root


static func build_lizard_node(is_male: bool = true) -> Node3D:
	# Desert collared lizard: broad head, double black/white collar, splayed legs, long whip tail
	var root := Node3D.new()
	root.name = "DesertLizard"
	var body_c := Color(0.16, 0.56, 0.48) if is_male else Color(0.62, 0.50, 0.34)
	var mat := _get_mat("liz_body_%s" % ("m" if is_male else "f"), body_c, 0.62)
	var blk := _get_mat("liz_blk", Color(0.08, 0.08, 0.09), 0.72)
	var wht := _get_mat("liz_wht", Color(0.92, 0.88, 0.76), 0.70)
	var tail_m := _get_mat("liz_tail_%s" % ("m" if is_male else "f"), Color(0.32, 0.62, 0.46) if is_male else Color(0.56, 0.44, 0.30), 0.68)

	var torso := SphereMesh.new(); torso.radius = 0.085; torso.height = 0.34; torso.radial_segments = 7; torso.rings = 5
	_add_part(root, torso, mat, Vector3(0, 0.145, 0), Vector3(90, 0, 0), Vector3(1.1, 1.0, 0.72))
	# Iconic double black-and-white collared lizard neck bands
	for cz: float in [-0.12, -0.17]:
		var cr := TorusMesh.new(); cr.inner_radius = 0.056; cr.outer_radius = 0.072; cr.rings = 8; cr.ring_segments = 4
		_add_part(root, cr, blk, Vector3(0, 0.15, cz), Vector3(90, 0, 0))
	var cw := TorusMesh.new(); cw.inner_radius = 0.054; cw.outer_radius = 0.068; cw.rings = 8; cw.ring_segments = 4
	_add_part(root, cw, wht, Vector3(0, 0.15, -0.145), Vector3(90, 0, 0))
	# Broad triangular head + dark eyes
	var hd := BoxMesh.new(); hd.size = Vector3(0.11, 0.065, 0.14)
	_add_part(root, hd, mat, Vector3(0, 0.16, -0.24), Vector3(6, 0, 0))
	var eye_m := SphereMesh.new(); eye_m.radius = 0.015; eye_m.height = 0.03; eye_m.radial_segments = 5; eye_m.rings = 3
	for ex: float in [-0.052, 0.052]:
		_add_part(root, eye_m, blk, Vector3(ex, 0.185, -0.25))
	# Long tapering whip tail (>55% of total length)
	var t_piv := Node3D.new(); t_piv.position = Vector3(0, 0.14, 0.15); root.add_child(t_piv)
	var tl := CylinderMesh.new(); tl.top_radius = 0.008; tl.bottom_radius = 0.048; tl.height = 0.48; tl.radial_segments = 6
	_add_part(t_piv, tl, tail_m, Vector3(0, -0.025, 0.24), Vector3(84, 0, 0))
	# 4 splayed reptilian legs clearly standing above the sand
	var lg := CylinderMesh.new(); lg.top_radius = 0.019; lg.bottom_radius = 0.015; lg.height = 0.16; lg.radial_segments = 5
	for lp: Vector3 in [Vector3(-0.105, 0.10, -0.08), Vector3(0.105, 0.10, -0.08), Vector3(-0.105, 0.10, 0.09), Vector3(0.105, 0.10, 0.09)]:
		_add_part(root, lg, mat, lp, Vector3(0, 0, 42 if lp.x < 0 else -42))
	root.set_meta("tail", t_piv)
	root.scale = Vector3.ONE * 1.45 # Readable in 3rd-person world view while still lizard-proportioned
	_apply_vis_range(root, 110.0, true)
	return root


static func _add_taper_limb(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, segs: int, col0: Color, col1: Color) -> void:
	var axis := p1 - p0
	var ln := maxf(axis.length(), 0.001)
	var up := axis / ln
	var ref := Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.FORWARD
	var rx := up.cross(ref).normalized()
	var rz := up.cross(rx).normalized()
	for i in range(segs):
		var a0 := float(i) * TAU / float(segs)
		var a1 := float(i + 1) * TAU / float(segs)
		var v00 := p0 + (rx * cos(a0) + rz * sin(a0)) * r0
		var v10 := p0 + (rx * cos(a1) + rz * sin(a1)) * r0
		var v01 := p1 + (rx * cos(a0) + rz * sin(a0)) * r1
		var v11 := p1 + (rx * cos(a1) + rz * sin(a1)) * r1
		var n := (v10 - v00).cross(v01 - v00).normalized()
		if n.dot((v00 + v10) * 0.5 - p0) < 0.0:
			n = -n
		st.set_normal(n); st.set_color(col0); st.add_vertex(v00)
		st.set_normal(n); st.set_color(col1); st.add_vertex(v11)
		st.set_normal(n); st.set_color(col0); st.add_vertex(v10)
		st.set_normal(n); st.set_color(col0); st.add_vertex(v00)
		st.set_normal(n); st.set_color(col1); st.add_vertex(v01)
		st.set_normal(n); st.set_color(col1); st.add_vertex(v11)


static func build_dead_tree_node(variant: int = 0) -> Dictionary:
	# Solitary weathered desert snag (Sossusvlei / Sonoran mesquite silhouette):
	# exposed flared taproots, twisted driftwood trunk, jagged horizontal limbs & claw-like bare twigs.
	var key := "dead_tree_%d" % variant
	var perches: Array[Vector3] = []
	var mesh: ArrayMesh
	if _mesh_cache.has(key) and _mesh_cache.has(key + "_perches"):
		mesh = _mesh_cache[key] as ArrayMesh
		var cached_p: Array = _mesh_cache[key + "_perches"]
		for cp in cached_p:
			perches.append(cp as Vector3)
	else:
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var c_base := Color(0.28, 0.22, 0.16)
		var c_mid := Color(0.45, 0.39, 0.30)
		var c_tip := Color(0.60, 0.54, 0.44)
		var jnt := SphereMesh.new(); jnt.radius = 1.0; jnt.height = 2.0; jnt.radial_segments = 7; jnt.rings = 4
		var add_seg := func(a: Vector3, b: Vector3, r0: float, r1: float, c0: Color, c1: Color, segs: int = 7) -> void:
			_add_taper_limb(st, a, b, r0, r1, segs, c0, c1)
			_append_mesh(st, jnt, Transform3D(Basis.from_scale(Vector3.ONE * r1 * 0.96), b), c1)

		var lean := 0.58 if variant == 0 else (-0.52 if variant == 1 else 0.36)
		var h_top := 6.4 if variant == 0 else (5.6 if variant == 1 else 7.2)
		# Flared gnarled roots hugging & disappearing deeply into the sand slope
		for ri in range(5):
			var ra := float(ri) * TAU / 5.0 + float(variant) * 0.42
			var r_dir := Vector3(cos(ra), 0.0, sin(ra))
			var r_mid := r_dir * 0.72 + Vector3(0.0, -0.02, 0.0)
			var r_end := r_dir * 1.48 + Vector3(0.0, -0.78, 0.0)
			add_seg.call(Vector3(0.0, 0.42, 0.0) + r_dir * 0.12, r_mid, 0.28, 0.18, c_base, c_base, 6)
			add_seg.call(r_mid, r_end, 0.18, 0.09, c_base, c_base, 5)
		# Twisted tapered main trunk with gnarled elbow bends
		var t0 := Vector3(0.0, -0.72, 0.0)
		var t1 := Vector3(lean * 0.28, 1.35, 0.18 if variant != 1 else -0.22)
		var t2 := Vector3(lean * 0.78, 3.05, -0.20 if variant == 0 else 0.26)
		var t3 := Vector3(lean * 0.92, h_top * 0.76, 0.14)
		var t4 := Vector3(lean * 1.24, h_top, -0.18)
		add_seg.call(t0, t1, 0.52, 0.36, c_base, c_base, 8)
		add_seg.call(t1, t2, 0.36, 0.26, c_base, c_mid, 8)
		add_seg.call(t2, t3, 0.26, 0.17, c_mid, c_mid, 7)
		add_seg.call(t3, t4, 0.17, 0.065, c_mid, c_tip, 6)
		# Crooked wide-spreading desert limbs (extra elbow bend for organic camelthorn snag silhouette!)
		var limbs: Array[Dictionary] = [
			{"root": t2, "kink": t2 + Vector3(0.85, 0.22, 0.38), "mid": t2 + Vector3(1.72, 0.68, 0.52), "end": t2 + Vector3(2.92, 1.56, 0.98), "r0": 0.20, "perch": true},
			{"root": t2 + Vector3(0, 0.35, 0), "kink": t2 + Vector3(-0.78, 0.58, -0.22), "mid": t2 + Vector3(-1.58, 0.88, -0.62), "end": t2 + Vector3(-2.62, 2.02, -0.78), "r0": 0.18, "perch": true},
			{"root": t3, "kink": t3 + Vector3(0.32, 0.34, -0.78), "mid": t3 + Vector3(0.68, 0.88, -1.52), "end": t3 + Vector3(1.12, 1.88, -2.38), "r0": 0.13, "perch": true},
		]
		if variant == 2:
			limbs.append({"root": t3, "kink": t3 + Vector3(-0.38, 0.28, 0.68), "mid": t3 + Vector3(-0.82, 0.78, 1.38), "end": t3 + Vector3(-1.28, 1.72, 2.28), "r0": 0.12, "perch": false})
		for l_idx in range(limbs.size()):
			var lb: Dictionary = limbs[l_idx]
			var lr: Vector3 = lb["root"]
			var lk: Vector3 = lb["kink"]
			var lm: Vector3 = lb["mid"]
			var le: Vector3 = lb["end"]
			var r0 := float(lb["r0"])
			add_seg.call(lr, lk, r0, r0 * 0.82, c_mid, c_mid, 6)
			add_seg.call(lk, lm, r0 * 0.82, r0 * 0.60, c_mid, c_mid, 6)
			add_seg.call(lm, le, r0 * 0.60, 0.046, c_mid, c_tip, 5)
			if bool(lb["perch"]):
				# Exact perch spot right on top of sturdy horizontal mid-elbow!
				var p_pt := lk.lerp(lm, 0.55) + Vector3(0.0, r0 * 0.70 + 0.04, 0.0)
				perches.append(p_pt)
			# Jagged skeletal fork twigs radiating off mid & outer limb
			var out_d := (le - lm).normalized()
			var fork_a := lm + Vector3(-out_d.z * 0.85, 0.95, out_d.x * 0.85)
			var fork_b := le.lerp(lm, 0.35) + Vector3(out_d.z * 0.68, 0.88, -out_d.x * 0.68)
			var fork_c := le + Vector3(out_d.x * 0.55, 0.72, out_d.z * 0.55)
			add_seg.call(lm, fork_a, r0 * 0.42, 0.025, c_mid, c_tip, 4)
			add_seg.call(le.lerp(lm, 0.35), fork_b, r0 * 0.30, 0.022, c_tip, c_tip, 4)
			add_seg.call(le, fork_c, 0.046, 0.016, c_tip, c_tip, 4)
		# Small crown fork twigs at top snag tip
		add_seg.call(t4, t4 + Vector3(0.58, 0.88, 0.32), 0.062, 0.018, c_tip, c_tip, 4)
		add_seg.call(t4, t4 + Vector3(-0.52, 0.78, -0.38), 0.055, 0.018, c_tip, c_tip, 4)
		mesh = st.commit()
		_mesh_cache[key] = mesh
		_mesh_cache[key + "_perches"] = perches.duplicate()

	var node := Node3D.new()
	node.name = "DesertDeadTree_%d" % variant
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _get_mat("dead_wood_vcol", Color.WHITE, 0.94, 0.0, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	node.add_child(mi)
	# Slim trunk collider on layer 1 so player/vehicles can't clip through main snag trunk
	var sb := StaticBody3D.new(); sb.collision_layer = 1; sb.collision_mask = 0
	var cs := CollisionShape3D.new(); var cy := CylinderShape3D.new()
	cy.radius = 0.42; cy.height = 5.4; cs.shape = cy; cs.position = Vector3(0.0, 2.7, 0.0)
	sb.add_child(cs); node.add_child(sb)
	return {"node": node, "perches": perches}


static func build_vulture_node(variant: int = 0) -> Node3D:
	# Turkey vulture (variant 0: crimson bald head, dark plumage, silver-gray wing trailing edges)
	# or Griffon-inspired desert vulture (variant 1: dusty pink-gray head, tawny brown coverts, prominent cream ruff).
	var root := Node3D.new()
	root.name = "DesertVulture"
	var is_griffon := (variant % 2 == 1)
	var body_m := _get_mat("vult_body_%d" % (variant % 2), Color(0.28, 0.21, 0.14) if is_griffon else Color(0.14, 0.11, 0.10), 0.88)
	var flight_m := _get_mat("vult_flight_%d" % (variant % 2), Color(0.14, 0.11, 0.10) if is_griffon else Color(0.42, 0.40, 0.38), 0.86)
	var ruff_m := _get_mat("vult_ruff", Color(0.86, 0.80, 0.68), 0.92)
	var head_m := _get_mat("vult_head_%d" % (variant % 2), Color(0.74, 0.60, 0.52) if is_griffon else Color(0.62, 0.13, 0.11), 0.72)
	var beak_m := _get_mat("vult_beak", Color(0.86, 0.80, 0.60), 0.62)
	var leg_m := _get_mat("vult_leg", Color(0.70, 0.62, 0.56), 0.82)
	var eye_m := _get_mat("vult_eye", Color(0.05, 0.05, 0.06), 0.25)

	var body := Node3D.new(); body.name = "Body"; root.add_child(body)
	var torso := SphereMesh.new(); torso.radius = 0.21; torso.height = 0.66; torso.radial_segments = 8; torso.rings = 5
	_add_part(body, torso, body_m, Vector3(0.0, 0.24, 0.0), Vector3(84, 0, 0), Vector3(0.95, 1.0, 0.88))
	# Prominent fluffy cream/white vulture neck ruff
	var ruff := TorusMesh.new(); ruff.inner_radius = 0.085; ruff.outer_radius = 0.175; ruff.rings = 9; ruff.ring_segments = 5
	_add_part(body, ruff, ruff_m, Vector3(0.0, 0.29, -0.24), Vector3(72, 0, 0))
	# Tail fan extending back (+Z)
	var tail := BoxMesh.new(); tail.size = Vector3(0.28, 0.04, 0.44)
	_add_part(body, tail, body_m, Vector3(0.0, 0.20, 0.44), Vector3(-6, 0, 0))

	# Head pivot (facing -Z): slender bare neck emerging from ruff + bald head + forward-hooked ivory bill
	var head_piv := Node3D.new(); head_piv.name = "HeadPivot"; head_piv.position = Vector3(0.0, 0.30, -0.24); body.add_child(head_piv)
	var nk := CylinderMesh.new(); nk.top_radius = 0.048; nk.bottom_radius = 0.064; nk.height = 0.20; nk.radial_segments = 7
	_add_part(head_piv, nk, head_m, Vector3(0.0, 0.02, -0.07), Vector3(-76, 0, 0))
	var skull := SphereMesh.new(); skull.radius = 0.074; skull.height = 0.15; skull.radial_segments = 8; skull.rings = 5
	_add_part(head_piv, skull, head_m, Vector3(0.0, 0.055, -0.175), Vector3(90, 0, 0), Vector3(0.92, 1.15, 0.88))
	var bill := CylinderMesh.new(); bill.top_radius = 0.008; bill.bottom_radius = 0.032; bill.height = 0.12; bill.radial_segments = 6
	_add_part(head_piv, bill, beak_m, Vector3(0.0, 0.035, -0.285), Vector3(-96, 0, 0))
	var eye_s := SphereMesh.new(); eye_s.radius = 0.014; eye_s.height = 0.028; eye_s.radial_segments = 5; eye_s.rings = 3
	for ex: float in [-0.050, 0.050]:
		_add_part(head_piv, eye_s, eye_m, Vector3(ex, 0.070, -0.205))

	# Articulated broad two-tone soaring wings with 4 spread primary wingtip fingers per side (~2.3m span)
	var wings: Array[Node3D] = []
	var cov_in := BoxMesh.new(); cov_in.size = Vector3(0.56, 0.042, 0.34)
	var fl_in := BoxMesh.new(); fl_in.size = Vector3(0.56, 0.026, 0.24)
	var cov_out := BoxMesh.new(); cov_out.size = Vector3(0.48, 0.034, 0.28)
	var fl_out := BoxMesh.new(); fl_out.size = Vector3(0.48, 0.022, 0.20)
	var finger_m := BoxMesh.new(); finger_m.size = Vector3(0.28, 0.018, 0.052)
	for side: float in [-1.0, 1.0]:
		var wp := Node3D.new(); wp.name = "WingL" if side < 0 else "WingR"
		wp.position = Vector3(side * 0.15, 0.28, -0.04)
		body.add_child(wp)
		_add_part(wp, cov_in, body_m, Vector3(side * 0.26, 0.0, -0.04))
		_add_part(wp, fl_in, flight_m, Vector3(side * 0.26, -0.006, 0.20))
		_add_part(wp, cov_out, body_m, Vector3(side * 0.72, 0.028, 0.01), Vector3(0, -side * 8.0, side * 6.0))
		_add_part(wp, fl_out, flight_m, Vector3(side * 0.72, 0.020, 0.21), Vector3(0, -side * 8.0, side * 6.0))
		for fi in range(4):
			var fa := lerpf(-20.0, 24.0, float(fi) / 3.0)
			_add_part(wp, finger_m, flight_m, Vector3(side * 0.96, 0.05, -0.05 + float(fi) * 0.088), Vector3(0.0, side * fa, side * (8.0 + float(fi) * 2.0)))
		wings.append(wp)

	# Weak pale vulture legs gripping the perch branch when landed
	var legs := Node3D.new(); legs.name = "Legs"; body.add_child(legs)
	var lm := CylinderMesh.new(); lm.top_radius = 0.022; lm.bottom_radius = 0.018; lm.height = 0.22; lm.radial_segments = 5
	for lx: float in [-0.075, 0.075]:
		_add_part(legs, lm, leg_m, Vector3(lx, 0.10, 0.02))
		_add_part(legs, BoxMesh.new(), leg_m, Vector3(lx, 0.0, -0.02), Vector3.ZERO, Vector3(0.065, 0.025, 0.11))

	root.set_meta("body", body)
	root.set_meta("wings", wings)
	root.set_meta("head", head_piv)
	root.set_meta("legs", legs)
	root.set_meta("is_griffon", is_griffon)
	_apply_vis_range(root, 220.0, false)
	return root


static func _apply_vis_range(node: Node, max_dist: float, disable_shadow: bool) -> void:
	var stk: Array[Node] = [node]
	while not stk.is_empty():
		var nd: Node = stk.pop_back()
		if nd is MeshInstance3D:
			var mi := nd as MeshInstance3D
			mi.visibility_range_end = max_dist
			if disable_shadow:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for ch in nd.get_children():
			stk.append(ch)


static func _add_part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


static func populate_hub_life(parent: Node3D, hub_id: String, spec: Dictionary, anim_out: Array[Dictionary]) -> Array[Dictionary]:
	# Spawns cacti, thorn bushes, tumbleweeds, collared lizards & dromedary camels per biome.
	# Returns Array[Dictionary] of animated actors for DesertHubBase._hub_tick().
	var actors: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hub_id.hash() ^ 0x51A7B
	var inner := bool(spec["inner"])
	var ang0 := float(spec["ang0"])
	var ang1 := float(spec["ang1"])
	var vcol_mat := _get_mat("flora_vcol", Color.WHITE, 0.86, 0.0, true)

	var sag_cnt := 22 if hub_id == "n" else (16 if hub_id == "s" else (8 if inner else (10 if hub_id in ["se", "sw"] else 4)))
	var pear_cnt := 28 if hub_id in ["n", "s", "se"] else 14
	var barrel_cnt := 24 if hub_id in ["n", "s", "e"] else 12
	var bush_cnt := 48 if hub_id != "nw" else 16
	var tw_cnt := 5 if hub_id in ["n", "s", "w", "e"] else 2
	var camel_cnt := 4 if hub_id == "e" else (3 if hub_id == "se" else (2 if hub_id in ["s", "sw"] else 1))
	var liz_cnt := 5 if hub_id in ["n", "s", "e"] else 3

	var sag_tfs: Array[Array] = [[], [], []]
	var pear_tfs: Array[Transform3D] = []
	var barrel_tfs: Array[Transform3D] = []
	var bush_tfs: Array[Transform3D] = []
	var agave_tfs: Array[Transform3D] = []
	var oat_tfs: Array[Transform3D] = []
	var rock_b_tfs: Array[Transform3D] = []
	var rock_c_tfs: Array[Transform3D] = []
	var agave_cnt := 24 if hub_id in ["n", "s", "w", "ne"] else (18 if hub_id in ["e", "se", "sw"] else 8)
	var oat_cnt := 44 if hub_id in ["se", "sw", "ne", "n"] else 20
	var rock_cnt := 18 if hub_id in ["n", "ne", "sw", "w"] else 10

	var try_pos := func(min_r: float, max_r: float) -> Vector3:
		for _t in range(12):
			var a := rng.randf_range(ang0 + 0.06, ang1 - 0.06)
			var rr := rng.randf_range(min_r, max_r)
			var wx := cos(a) * rr
			var wz := sin(a) * rr
			if DesertMath.is_near_pass(wx, wz, 14.0): continue
			if hub_id == "s" and DesertMath.is_on_salt_flat(wx, wz): continue
			if hub_id == "se" and Vector2(wx - DesertMath.OASIS_CENTER.x, wz - DesertMath.OASIS_CENTER.y).length() < DesertMath.OASIS_LAG_R + 6.0: continue
			if hub_id == "w" and Vector2(wx - DesertMath.CRATER_CENTER.x, wz - DesertMath.CRATER_CENTER.y).length() < 110.0: continue
			var h := DesertMath.sample_desert_height(wx, wz)
			if h < DesertMath.OCEAN_Y + 2.2: continue
			return Vector3(wx, h, wz)
		return Vector3.ZERO

	var r_lo := 315.0 if inner else DesertMath.HUB_RING_SPLIT_R + 30.0
	var r_hi := 1110.0 if inner else 1640.0

	for i in range(sag_cnt):
		var p: Vector3 = try_pos.call(r_lo, r_hi)
		if p == Vector3.ZERO: continue
		var sc := rng.randf_range(0.82, 1.38)
		sag_tfs[i % 3].append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, rng.randf_range(-0.04, 0.04))).scaled(Vector3.ONE * sc), p))
	for i in range(pear_cnt):
		var p: Vector3 = try_pos.call(r_lo, r_hi)
		if p == Vector3.ZERO: continue
		var sc := rng.randf_range(0.85, 1.45)
		pear_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * sc), p - Vector3(0, 0.08, 0)))
	for i in range(barrel_cnt):
		var p: Vector3 = try_pos.call(r_lo, r_hi)
		if p == Vector3.ZERO: continue
		var sc := rng.randf_range(0.75, 1.35)
		barrel_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * sc), p - Vector3(0, 0.05, 0)))
	for i in range(bush_cnt):
		var p: Vector3 = try_pos.call(r_lo, r_hi)
		if p == Vector3.ZERO: continue
		var sc := rng.randf_range(0.75, 1.75)
		bush_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * sc), p - Vector3(0, 0.08, 0)))
	for i in range(agave_cnt):
		var p: Vector3 = try_pos.call(r_lo, r_hi)
		if p == Vector3.ZERO: continue
		var sc := rng.randf_range(0.85, 1.48)
		agave_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * sc), p - Vector3(0, 0.06, 0)))
	for i in range(oat_cnt):
		var p: Vector3 = try_pos.call(r_lo, r_hi)
		if p == Vector3.ZERO: continue
		var sc := rng.randf_range(1.1, 2.2)
		oat_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * sc), p - Vector3(0, 0.06, 0)))
	for i in range(rock_cnt):
		var p: Vector3 = try_pos.call(r_lo + 25.0, r_hi)
		if p == Vector3.ZERO: continue
		var sc := rng.randf_range(1.6, 4.2)
		var tf := Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.15, 0.15), rng.randf() * TAU, rng.randf_range(-0.15, 0.15))).scaled(Vector3.ONE * sc), p - Vector3(0, sc * 0.65, 0))
		if i % 2 == 0: rock_b_tfs.append(tf)
		else: rock_c_tfs.append(tf)

	for v in range(3):
		var arr: Array[Transform3D] = []
		for tf in sag_tfs[v]:
			arr.append(tf as Transform3D)
		if not arr.is_empty():
			_add_mm(parent, "Saguaros_%d" % v, get_saguaro_mesh(v), vcol_mat, arr, 380.0, false)
	if not pear_tfs.is_empty():
		_add_mm(parent, "PricklyPears", get_prickly_pear_mesh(), vcol_mat, pear_tfs, 260.0, false)
	if not barrel_tfs.is_empty():
		_add_mm(parent, "BarrelCacti", get_barrel_cactus_mesh(), vcol_mat, barrel_tfs, 220.0, false)
	if not bush_tfs.is_empty():
		_add_mm(parent, "ThornBushes", get_thorn_bush_mesh(), vcol_mat, bush_tfs, 240.0, false)
	if not agave_tfs.is_empty():
		var ag_mat := _get_mat("agave_vcol", Color.WHITE, 0.82, 0.0, true)
		ag_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_add_mm(parent, "DesertAgaves", get_agave_mesh(), ag_mat, agave_tfs, 260.0, false)
	var oat_m := _find_glb_mesh("res://assets/models/generated/flora/GoldenOatGrass.glb")
	if oat_m and not oat_tfs.is_empty():
		_add_mm(parent, "DesertSeaOats", oat_m, null, oat_tfs, 180.0, false)
	var rock_tint := Color(0.76, 0.56, 0.38)
	if hub_id == "n": rock_tint = Color(0.78, 0.38, 0.22)
	elif hub_id == "w": rock_tint = Color(0.32, 0.30, 0.32)
	elif hub_id == "nw": rock_tint = Color(0.46, 0.42, 0.56)
	var rock_mat := PbrMat.make_shared("travertine", rock_tint, Vector3(0.45, 0.45, 0.45), 0.94, 0.0)
	var rb_m := _find_glb_mesh("res://assets/models/generated/RockB.glb")
	var rc_m := _find_glb_mesh("res://assets/models/generated/RockC.glb")
	if rb_m and not rock_b_tfs.is_empty():
		_add_mm(parent, "DesertRockB", rb_m, rock_mat, rock_b_tfs, 340.0, false)
	if rc_m and not rock_c_tfs.is_empty():
		_add_mm(parent, "DesertRockC", rc_m, rock_mat, rock_c_tfs, 340.0, false)

	# Single batched StaticBody3D giving solid collision to cacti (layer 1) for player, buggy & horse
	var flora_sb := StaticBody3D.new(); flora_sb.name = "FloraColliders"; flora_sb.collision_layer = 1; flora_sb.collision_mask = 0
	var sag_sh := CylinderShape3D.new(); sag_sh.radius = 0.44; sag_sh.height = 5.4
	var low_sh := CylinderShape3D.new(); low_sh.radius = 0.56; low_sh.height = 1.6
	for v in range(3):
		for tf in sag_tfs[v]:
			var t := tf as Transform3D
			var cs := CollisionShape3D.new(); cs.shape = sag_sh; cs.position = t.origin + Vector3(0.0, 2.7, 0.0); flora_sb.add_child(cs)
	for t: Transform3D in pear_tfs:
		var cs := CollisionShape3D.new(); cs.shape = low_sh; cs.position = t.origin + Vector3(0.0, 0.8, 0.0); flora_sb.add_child(cs)
	for t: Transform3D in barrel_tfs:
		var cs := CollisionShape3D.new(); cs.shape = low_sh; cs.position = t.origin + Vector3(0.0, 0.7, 0.0); flora_sb.add_child(cs)
	var rb_sh: ConvexPolygonShape3D = rb_m.create_convex_shape(true, true) if (rb_m and not rock_b_tfs.is_empty()) else null
	var rc_sh: ConvexPolygonShape3D = rc_m.create_convex_shape(true, true) if (rc_m and not rock_c_tfs.is_empty()) else null
	if rb_sh:
		for t: Transform3D in rock_b_tfs:
			var cs := CollisionShape3D.new(); cs.shape = rb_sh; cs.transform = t; flora_sb.add_child(cs)
	if rc_sh:
		for t: Transform3D in rock_c_tfs:
			var cs := CollisionShape3D.new(); cs.shape = rc_sh; cs.transform = t; flora_sb.add_child(cs)
	if flora_sb.get_child_count() > 0:
		parent.add_child(flora_sb)

	# Weathered animal skulls near snags + coastal driftwood logs on beaches
	var sk_sc := load("res://assets/models/generated/labyrinth/skull.glb") as PackedScene
	if sk_sc and hub_id in ["n", "e", "s", "sw", "w"]:
		for si in range(3):
			var sp_k: Vector3 = try_pos.call(r_lo, r_hi - 80.0)
			if sp_k == Vector3.ZERO: continue
			var sk := sk_sc.instantiate() as Node3D
			sk.position = sp_k + Vector3(0, 0.14, 0)
			sk.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))
			sk.scale = Vector3.ONE * rng.randf_range(0.75, 1.15)
			parent.add_child(sk)
	if hub_id in ["se", "sw"]:
		var dw_m := _get_driftwood_mesh()
		if dw_m:
			var dw_tfs: Array[Transform3D] = []
			for di in range(8):
				var dp: Vector3 = try_pos.call(DesertMath.HUB_RING_SPLIT_R + 120.0, 1700.0)
				if dp == Vector3.ZERO: continue
				dw_tfs.append(Transform3D(Basis.from_euler(Vector3(0.1, rng.randf() * TAU, 1.48)).scaled(Vector3.ONE * rng.randf_range(0.9, 1.6)), dp + Vector3(0, 0.25, 0)))
			if not dw_tfs.is_empty():
				_add_mm(parent, "CoastalDriftwood", dw_m, PbrMat.make_shared("bark_willow", Color(0.56, 0.48, 0.38), Vector3.ONE, 0.94, 0.0), dw_tfs, 220.0, false)

	# Rolling wind-driven tumbleweeds
	var tw_mesh := get_tumbleweed_mesh()
	for ti in range(tw_cnt):
		var p: Vector3 = try_pos.call(r_lo + 40.0, r_hi - 80.0)
		if p == Vector3.ZERO: continue
		var mi := MeshInstance3D.new()
		mi.mesh = tw_mesh
		mi.material_override = vcol_mat
		mi.position = p + Vector3(0, 0.48, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		actors.append({"kind": "tumbleweed", "node": mi, "home": p, "r": rng.randf_range(35.0, 95.0), "ang": rng.randf() * TAU, "spd": rng.randf_range(2.2, 4.2)})

	# Isolated bare dry desert trees (snags) with high branch perch anchors for circling vultures
	var tree_cnt := 5 if hub_id in ["n", "e", "w"] else (4 if hub_id in ["s", "sw", "ne"] else 3)
	var perches: Array[Dictionary] = []
	var bp: Vector3 = spec["beacon"]
	var fp: Vector2 = spec["focus"]
	for ti in range(tree_cnt):
		var p_tree := Vector3.ZERO
		for _t in range(16):
			var ta := float(ti) * TAU / float(tree_cnt) + rng.randf_range(-0.35, 0.35)
			var tr := rng.randf_range(30.0, 96.0) if ti < 3 else rng.randf_range(75.0, 145.0)
			var tx := fp.x + cos(ta) * tr if ti >= 2 else bp.x + cos(ta) * tr
			var tz := fp.y + sin(ta) * tr if ti >= 2 else bp.z + sin(ta) * tr
			if DesertMath.is_near_pass(tx, tz, 18.0): continue
			if hub_id == "s" and (DesertMath.is_on_salt_flat(tx, tz) or (absf(tx - 12.0) < 20.0 and absf(tz - 520.0) < 18.0)): continue
			if hub_id == "n" and absf(tx + 10.0) < 28.0 and absf(tz + 540.0) < 22.0: continue
			if hub_id == "se" and Vector2(tx - DesertMath.OASIS_CENTER.x, tz - DesertMath.OASIS_CENTER.y).length() < DesertMath.OASIS_LAG_R + 22.0: continue
			if hub_id == "w" and Vector2(tx - DesertMath.CRATER_CENTER.x, tz - DesertMath.CRATER_CENTER.y).length() < 120.0: continue
			var ty := DesertMath.sample_desert_height(tx, tz)
			if ty < DesertMath.OCEAN_Y + 2.5: continue
			p_tree = Vector3(tx, ty, tz)
			break
		if p_tree == Vector3.ZERO:
			continue
		var built := build_dead_tree_node(ti % 3)
		var tn := built["node"] as Node3D
		var sc := rng.randf_range(0.95, 1.32)
		var yaw := rng.randf() * TAU
		tn.position = p_tree
		tn.rotation.y = yaw
		tn.scale = Vector3.ONE * sc
		parent.add_child(tn)
		var tf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), p_tree)
		for lp: Vector3 in (built["perches"] as Array):
			perches.append({"pos": tf * lp, "yaw": yaw + rng.randf_range(-0.6, 0.6), "busy": false})

	# Desert vultures circling thermals, swooping close to the player & landing on dead tree branches
	var vult_cnt := 5 if hub_id in ["n", "e", "w"] else (4 if hub_id in ["s", "sw", "ne"] else 3)
	for vi in range(vult_cnt):
		var v := build_vulture_node(vi % 2)
		var vc := Vector2(bp.x, bp.z) if (vi % 2 == 0) else fp
		var vr := rng.randf_range(22.0, 46.0)
		var va := float(vi) * TAU / float(vult_cnt)
		var valt := rng.randf_range(16.0, 29.0)
		var vx := vc.x + cos(va) * vr
		var vz := vc.y + sin(va) * vr
		var vy := maxf(DesertMath.sample_desert_height(vx, vz), DesertMath.OCEAN_Y + 2.0) + valt
		v.position = Vector3(vx, vy, vz)
		parent.add_child(v)
		# Start one vulture already perched on a high branch so players see the iconic silhouette immediately!
		var init_state := "circle"
		var p_idx := -1
		if vi == 0 and not perches.is_empty():
			init_state = "perch"
			p_idx = 0
			perches[0]["busy"] = true
			v.position = perches[0]["pos"] as Vector3
			v.rotation.y = float(perches[0]["yaw"])
			var b0 := v.get_meta("body", null) as Node3D
			var l0 := v.get_meta("legs", null) as Node3D
			var w0: Array = v.get_meta("wings", [])
			if is_instance_valid(b0): b0.rotation_degrees = Vector3(36.0, 0.0, 0.0)
			if is_instance_valid(l0): l0.visible = true; l0.rotation_degrees = Vector3(-36.0, 0.0, 0.0)
			for wi in range(w0.size()):
				var wp := w0[wi] as Node3D
				if is_instance_valid(wp): wp.rotation_degrees = Vector3(-12.0, (-1.0 if wi == 0 else 1.0) * -78.0, (-1.0 if wi == 0 else 1.0) * -26.0)
		actors.append({
			"kind": "vulture", "node": v, "center": vc, "r": vr, "ang": va, "alt": valt,
			"spd": rng.randf_range(0.24, 0.36), "state": init_state, "timer": rng.randf_range(6.0, 14.0),
			"perches": perches, "perch_idx": p_idx, "swoop_cd": rng.randf_range(8.0, 15.0),
			"target": Vector3(vx, vy, vz), "ph": float(vi) * 1.9, "flap_t": 0.0,
		})

	# Animated dromedary camel caravan orbiting open scenic dunes clear of buildings/pyramid/causeway/labyrinth
	var camel_ctr := fp
	var base_r := 46.0
	var r_step := 14.0
	match hub_id:
		"e":
			camel_ctr = Vector2(760.0, 128.0); base_r = 32.0; r_step = 5.5
		"se":
			camel_ctr = DesertMath.OASIS_CENTER; base_r = 138.0; r_step = 6.5
		"n":
			camel_ctr = Vector2(-85.0, -490.0); base_r = 28.0; r_step = 6.0
		"w":
			camel_ctr = Vector2(-600.0, -75.0); base_r = 32.0; r_step = 6.0
		"sw":
			camel_ctr = Vector2(-1185.0, 1345.0); base_r = 32.0; r_step = 7.0
		"ne":
			camel_ctr = Vector2(1075.0, -1105.0); base_r = 30.0; r_step = 6.0
		"nw":
			camel_ctr = Vector2(-1225.0, -1225.0); base_r = 28.0; r_step = 6.0
	for ci in range(camel_cnt):
		var c := build_camel_node(ci % 3, ci % 2 == 0 or hub_id == "e")
		var orbit_r := base_r + float(ci) * r_step
		var ang := float(ci) * 0.28 + 0.5
		var cx := camel_ctr.x + cos(ang) * orbit_r
		var cz := camel_ctr.y + sin(ang) * orbit_r
		var cy := maxf(DesertMath.sample_desert_height(cx, cz), DesertMath.OCEAN_Y + 0.5)
		c.position = Vector3(cx, cy, cz)
		c.rotation.y = PI - ang
		parent.add_child(c)
		actors.append({"kind": "camel", "node": c, "center": camel_ctr, "r": orbit_r, "ang": ang, "spd": 0.042 + float(ci % 2) * 0.008, "ph": float(ci) * 1.4})

	# Basking & darting desert collared lizards near rocks/perimeter (never inside buildings!)
	for li in range(liz_cnt):
		var lz := build_lizard_node(li % 2 == 0)
		var l_ang := float(li) * TAU / float(liz_cnt) + 0.55
		var lr := rng.randf_range(16.0, 32.0)
		var lx := bp.x + cos(l_ang) * lr
		var lz_z := bp.z + sin(l_ang) * lr
		if hub_id == "n" and absf(lx + 10.0) < 16.0 and absf(lz_z + 540.0) < 14.0:
			lx -= 28.0
		if hub_id == "s" and absf(lx - 12.0) < 16.0 and absf(lz_z - 520.0) < 14.0:
			lx += 24.0
		var ly := DesertMath.sample_desert_height(lx, lz_z)
		lz.position = Vector3(lx, ly + 0.02, lz_z)
		lz.rotation.y = rng.randf() * TAU
		parent.add_child(lz)
		actors.append({"kind": "lizard", "node": lz, "home": Vector3(lx, ly, lz_z), "target": Vector3(lx, ly, lz_z), "wait": rng.randf_range(1.2, 4.5), "ph": float(li) * 2.1})

	# Desert Fennec/Kit Foxes (real animated animal_fox.glb from wildlife_controller.gd!)
	if hub_id in ["n", "e", "s", "w", "ne"]:
		var fox_ps := load("res://assets/models/animals/animal_fox.glb") as PackedScene
		if fox_ps:
			var f_cnt := 2 if hub_id in ["n", "e"] else 1
			for fi in range(f_cnt):
				var fx_n := fox_ps.instantiate() as Node3D
				fx_n.scale = Vector3.ONE * 0.92
				_hide_lod1_recursive(fx_n)
				var f_ap := _find_anim_player(fx_n)
				if f_ap and f_ap.has_animation("walk"):
					f_ap.get_animation("walk").loop_mode = Animation.LOOP_LINEAR
					f_ap.play("walk")
				var f_ang := rng.randf() * TAU
				var f_r := rng.randf_range(34.0, 68.0)
				var fx := bp.x + cos(f_ang) * f_r
				var fz := bp.z + sin(f_ang) * f_r
				var fy := DesertMath.sample_desert_height(fx, fz)
				fx_n.position = Vector3(fx, fy, fz)
				parent.add_child(fx_n)
				actors.append({"kind": "fox", "node": fx_n, "home": Vector3(fx, fy, fz), "target": Vector3(fx + 10.0, fy, fz), "r": 26.0, "ang": f_ang, "spd": 0.14 + float(fi) * 0.03, "ph": float(fi) * 2.4})

	# Reticulated Giraffes (sculpted, rigged, animated Blender GLB with pacing walk & idle browsing!)
	if hub_id in ["se", "e", "ne", "sw"] and ResourceLoader.exists("res://assets/models/animals/Giraffe.glb"):
		var gir_ps := load("res://assets/models/animals/Giraffe.glb") as PackedScene
		if gir_ps:
			var g_ctr := fp
			var g_base_r := 52.0
			var g_scales: Array[float] = [1.02, 0.88]
			match hub_id:
				"se":
					g_ctr = DesertMath.OASIS_CENTER; g_base_r = 152.0; g_scales = [1.06, 0.92, 0.68]
				"e":
					g_ctr = Vector2(692.0, 96.0); g_base_r = 38.0; g_scales = [1.02, 0.88]
				"ne":
					g_ctr = Vector2(1145.0, -1045.0); g_base_r = 42.0; g_scales = [0.98, 0.72]
				"sw":
					g_ctr = Vector2(-1125.0, 1285.0); g_base_r = 44.0; g_scales = [1.00, 0.86]
			for gi in range(g_scales.size()):
				var gn := gir_ps.instantiate() as Node3D
				gn.name = "Giraffe_%d" % gi
				gn.scale = Vector3.ONE * g_scales[gi]
				var g_ap := _find_anim_player(gn)
				if g_ap:
					for anm in ["walk", "idle"]:
						if g_ap.has_animation(anm):
							g_ap.get_animation(anm).loop_mode = Animation.LOOP_LINEAR
					if g_ap.has_animation("walk"):
						g_ap.play("walk")
				var g_r := g_base_r + float(gi) * 6.5
				var g_ang := float(gi) * 0.42 + 1.15
				var gx := g_ctr.x + cos(g_ang) * g_r
				var gz := g_ctr.y + sin(g_ang) * g_r
				var gy := maxf(DesertMath.sample_desert_height(gx, gz), DesertMath.OCEAN_Y + 0.45)
				gn.position = Vector3(gx, gy, gz)
				gn.rotation.y = PI - g_ang
				parent.add_child(gn)
				actors.append({
					"kind": "giraffe", "node": gn, "ap": g_ap, "center": g_ctr,
					"r": g_r, "ang": g_ang, "spd": 0.030 + float(gi % 2) * 0.005,
					"state": "walk", "timer": rng.randf_range(9.0, 16.0), "ph": float(gi) * 2.1,
				})

	# Soaring Coastal Storks (SW, SE, NE) & Desert Owls (E, NW, NE) reusing real GLBs!
	if hub_id in ["se", "sw", "ne"]:
		var st_ps := load("res://assets/models/animals/Stork.glb") as PackedScene
		if st_ps:
			for si in range(3):
				var sn := st_ps.instantiate() as Node3D
				sn.scale = Vector3.ONE * 0.0092
				_hide_lod1_recursive(sn)
				var s_ap := _find_anim_player(sn)
				if s_ap and s_ap.has_animation("storkFly_B_"):
					s_ap.get_animation("storkFly_B_").loop_mode = Animation.LOOP_LINEAR
					s_ap.play("storkFly_B_")
				var sa := float(si) * TAU / 3.0
				var sr := rng.randf_range(55.0, 110.0)
				var s_alt := rng.randf_range(24.0, 38.0)
				sn.position = Vector3(fp.x + cos(sa) * sr, DesertMath.OCEAN_Y + s_alt, fp.y + sin(sa) * sr)
				parent.add_child(sn)
				actors.append({"kind": "glider", "node": sn, "center": fp, "r": sr, "ang": sa, "alt": s_alt, "spd": rng.randf_range(0.18, 0.28), "ph": float(si) * 2.2})
	if hub_id in ["e", "nw", "ne"]:
		var ow_ps := load("res://assets/models/animals/animal_owl.glb") as PackedScene
		if ow_ps:
			for oi in range(2):
				var on := ow_ps.instantiate() as Node3D
				on.scale = Vector3.ONE * 0.95
				_hide_lod1_recursive(on)
				var o_ap := _find_anim_player(on)
				if o_ap and o_ap.has_animation("fly"):
					o_ap.get_animation("fly").loop_mode = Animation.LOOP_LINEAR
					o_ap.play("fly")
				var oa := float(oi) * PI + 0.4
				var or_r := rng.randf_range(28.0, 52.0)
				var o_alt := rng.randf_range(18.0, 26.0)
				on.position = Vector3(fp.x + cos(oa) * or_r, maxf(DesertMath.sample_desert_height(fp.x, fp.y), 12.0) + o_alt, fp.y + sin(oa) * or_r)
				parent.add_child(on)
				actors.append({"kind": "glider", "node": on, "center": fp, "r": or_r, "ang": oa, "alt": o_alt, "spd": rng.randf_range(0.28, 0.38), "ph": float(oi) * 3.1})

	# Also keep unused parameter warning silent
	var _unused_n := anim_out.size()
	return actors


static func tick_actors(actors: Array[Dictionary], delta: float, anim_t: float, player_pos: Vector3, wind_k: float) -> void:
	var spd_wind := 0.65 + wind_k * 2.8
	for a: Dictionary in actors:
		var n := a.get("node") as Node3D
		if not is_instance_valid(n):
			continue
		var kind := str(a["kind"])
		if kind == "camel":
			var c_pt: Vector2 = a["center"]
			if Vector2(player_pos.x - c_pt.x, player_pos.z - c_pt.y).length() > 360.0:
				continue
			var ang := float(a["ang"]) + float(a["spd"]) * delta
			a["ang"] = ang
			var rr := float(a["r"])
			var nx := c_pt.x + cos(ang) * rr
			var nz := c_pt.y + sin(ang) * rr
			var ny := maxf(DesertMath.sample_desert_height(nx, nz), DesertMath.OCEAN_Y + 0.3)
			n.global_position = Vector3(nx, ny, nz)
			n.rotation.y = PI - ang # Local -Z aligns cleanly with forward tangent (-sin(ang), +cos(ang))!
			var ph := anim_t * 3.8 + float(a["ph"])
			var legs: Array = n.get_meta("legs", [])
			for li in range(legs.size()):
				var lp := legs[li] as Node3D
				if is_instance_valid(lp):
					# Authentic camel pacing gait: both legs on same side swing forward together!
					lp.rotation.x = sin(ph + (0.0 if (li == 0 or li == 2) else PI)) * 0.24
			var neck := n.get_meta("neck", null) as Node3D
			if is_instance_valid(neck):
				neck.rotation.x = sin(ph * 0.5) * 0.08
		elif kind == "giraffe":
			var gc_pt: Vector2 = a["center"]
			if Vector2(player_pos.x - gc_pt.x, player_pos.z - gc_pt.y).length() > 420.0:
				continue
			var g_ap := a.get("ap", null) as AnimationPlayer
			var g_state := str(a["state"])
			var g_t := float(a["timer"]) - delta
			if g_t <= 0.0:
				if g_state == "walk":
					g_state = "idle"
					g_t = 5.0 + fmod(float(a["ph"]) * 2.3, 4.0)
					if is_instance_valid(g_ap) and g_ap.has_animation("idle"):
						g_ap.play("idle", 0.35)
				else:
					g_state = "walk"
					g_t = 11.0 + fmod(float(a["ph"]) * 3.1, 7.0)
					if is_instance_valid(g_ap) and g_ap.has_animation("walk"):
						g_ap.play("walk", 0.35)
				a["state"] = g_state
			a["timer"] = g_t
			if g_state == "walk":
				var g_ang := float(a["ang"]) + float(a["spd"]) * delta
				a["ang"] = g_ang
				var gr := float(a["r"])
				var gx := gc_pt.x + cos(g_ang) * gr
				var gz := gc_pt.y + sin(g_ang) * gr
				var gy := maxf(DesertMath.sample_desert_height(gx, gz), DesertMath.OCEAN_Y + 0.45)
				n.global_position = Vector3(gx, gy, gz)
				n.rotation.y = PI - g_ang
		elif kind == "fox":
			var hp: Vector3 = a["home"]
			if hp.distance_squared_to(player_pos) > 260.0 * 260.0:
				continue
			var ang := float(a["ang"]) + float(a["spd"]) * delta
			a["ang"] = ang
			var rr := float(a["r"])
			var nx := hp.x + cos(ang) * rr
			var nz := hp.z + sin(ang) * rr
			var ny := maxf(DesertMath.sample_desert_height(nx, nz), DesertMath.OCEAN_Y + 0.4)
			n.global_position = Vector3(nx, ny, nz)
			n.rotation.y = -ang # animal_fox.glb faces +Z -> align cleanly to CCW tangent (-sin(ang), +cos(ang))!
		elif kind == "glider":
			var gc: Vector2 = a["center"]
			if Vector2(player_pos.x - gc.x, player_pos.z - gc.y).length() > 420.0:
				continue
			var ang := float(a["ang"]) + float(a["spd"]) * delta
			a["ang"] = ang
			var rr := float(a["r"])
			var gx := gc.x + cos(ang) * rr
			var gz := gc.y + sin(ang) * rr
			var gy := maxf(DesertMath.sample_desert_height(gx, gz), DesertMath.OCEAN_Y + 2.0) + float(a["alt"]) + sin(anim_t * 0.9 + float(a["ph"])) * 2.2
			n.global_position = Vector3(gx, gy, gz)
			n.rotation.y = -ang
		elif kind == "tumbleweed":
			var hp: Vector3 = a["home"]
			if n.global_position.distance_squared_to(player_pos) > 320.0 * 320.0:
				continue
			var ang := float(a["ang"]) + delta * 0.22 * spd_wind
			a["ang"] = ang
			var rr := float(a["r"])
			var tx := hp.x + cos(ang) * rr
			var tz := hp.z + sin(ang) * rr
			var ty := maxf(DesertMath.sample_desert_height(tx, tz), DesertMath.OCEAN_Y + 0.5)
			n.global_position = Vector3(tx, ty + 0.48 + absf(sin(anim_t * 4.5 + ang)) * 0.14 * spd_wind, tz)
			n.rotate_x(delta * float(a["spd"]) * spd_wind)
		elif kind == "lizard":
			var cur := n.global_position
			var d_p := cur.distance_to(player_pos)
			if d_p > 85.0:
				continue
			var tail := n.get_meta("tail", null) as Node3D
			if is_instance_valid(tail):
				tail.rotation.y = sin(anim_t * 9.0 + float(a["ph"])) * 0.18
			var tgt: Vector3 = a["target"]
			var dist_t := Vector2(tgt.x - cur.x, tgt.z - cur.z).length()
			if d_p < 5.5 and dist_t < 0.8:
				var away := Vector2(cur.x - player_pos.x, cur.z - player_pos.z).normalized()
				var nx := cur.x + away.x * 5.2
				var nz := cur.z + away.y * 5.2
				a["target"] = Vector3(nx, DesertMath.sample_desert_height(nx, nz), nz)
				a["wait"] = 0.0
			elif dist_t > 0.35:
				var step := delta * (5.2 if d_p < 7.0 else 2.2)
				var d2 := Vector2(tgt.x - cur.x, tgt.z - cur.z).normalized()
				var nx := cur.x + d2.x * minf(step, dist_t)
				var nz := cur.z + d2.y * minf(step, dist_t)
				n.global_position = Vector3(nx, DesertMath.sample_desert_height(nx, nz) + 0.02, nz)
				n.rotation.y = atan2(-d2.x, -d2.y)
			else:
				var wt := float(a["wait"]) - delta
				if wt <= 0.0:
					var hp: Vector3 = a["home"]
					var ra := anim_t * 1.7 + float(a["ph"]) * 3.1
					var nx := hp.x + cos(ra) * 5.5
					var nz := hp.z + sin(ra) * 5.5
					a["target"] = Vector3(nx, DesertMath.sample_desert_height(nx, nz), nz)
					a["wait"] = 3.2
				else:
					a["wait"] = wt
		elif kind == "vulture":
			var vc: Vector2 = a["center"]
			if Vector2(player_pos.x - vc.x, player_pos.z - vc.y).length() > 420.0:
				continue
			var state := str(a["state"])
			var wings: Array = n.get_meta("wings", [])
			var body_n := n.get_meta("body", null) as Node3D
			var head_n := n.get_meta("head", null) as Node3D
			var legs_n := n.get_meta("legs", null) as Node3D
			var perches: Array = a["perches"]
			var cur := n.global_position
			var ph := float(a["ph"])
			var t_left := float(a["timer"]) - delta
			a["timer"] = t_left
			a["swoop_cd"] = float(a["swoop_cd"]) - delta

			if state == "perch":
				if is_instance_valid(body_n):
					body_n.rotation_degrees = Vector3(36.0, 0.0, 0.0)
				if is_instance_valid(legs_n):
					legs_n.visible = true
					legs_n.rotation_degrees = Vector3(-36.0, 0.0, 0.0)
				for wi in range(wings.size()):
					var wp := wings[wi] as Node3D
					var side := -1.0 if wi == 0 else 1.0
					if is_instance_valid(wp):
						var pose_open := (bool(n.get_meta("is_griffon", false)) and sin(anim_t * 0.25 + ph) > 0.35)
						# Fold wings smoothly BACK toward tail (+Z) & slightly down against body flanks (or horaltic open sunning!)
						var target_rot := Vector3(8.0, side * -18.0, side * -14.0) if pose_open else Vector3(-12.0, side * -78.0, side * -26.0)
						wp.rotation_degrees = wp.rotation_degrees.lerp(target_rot, clampf(delta * 5.0, 0.0, 1.0))
				if is_instance_valid(head_n):
					head_n.rotation_degrees = Vector3(-28.0, sin(anim_t * 0.85 + ph) * 32.0, 0.0)
				var near_p := cur.distance_to(player_pos) < 8.0
				if t_left <= 0.0 or near_p:
					var pi := int(a["perch_idx"])
					if pi >= 0 and pi < perches.size():
						perches[pi]["busy"] = false
					a["perch_idx"] = -1
					a["state"] = "circle"
					a["timer"] = 12.0 + fmod(ph * 3.7, 9.0)
					a["flap_t"] = 2.6
			else:
				if is_instance_valid(body_n):
					body_n.rotation_degrees = body_n.rotation_degrees.lerp(Vector3(0.0, 0.0, 0.0), clampf(delta * 5.0, 0.0, 1.0))
				if is_instance_valid(legs_n):
					legs_n.visible = false
					legs_n.rotation_degrees = Vector3.ZERO
				if is_instance_valid(head_n):
					head_n.rotation_degrees = head_n.rotation_degrees.lerp(Vector3(0.0, sin(anim_t * 1.4 + ph) * 14.0, 0.0), clampf(delta * 5.0, 0.0, 1.0))
				var flap_t := float(a["flap_t"]) - delta
				a["flap_t"] = maxf(0.0, flap_t)
				var do_flap := flap_t > 0.0 or fmod(anim_t + ph * 2.1, 10.5) < 2.1
				var target_pos := cur
				var move_spd := 11.5
				if state == "circle":
					var ang := float(a["ang"]) + float(a["spd"]) * delta
					a["ang"] = ang
					var rr := float(a["r"])
					var tx := vc.x + cos(ang) * rr
					var tz := vc.y + sin(ang) * rr
					var ty := maxf(DesertMath.sample_desert_height(tx, tz), DesertMath.OCEAN_Y + 2.0) + float(a["alt"]) + sin(anim_t * 0.6 + ph) * 2.5
					target_pos = Vector3(tx, ty, tz)
					move_spd = 14.0
					# Periodically swoop close past the outdoor player!
					var p_dist := Vector2(player_pos.x - vc.x, player_pos.z - vc.y).length()
					if float(a["swoop_cd"]) <= 0.0 and p_dist < 135.0 and player_pos.y > DesertMath.OCEAN_Y + 1.0 and (not DesertMath.is_in_valley_box(player_pos.x, player_pos.z)):
						var s_off := Vector2(cos(anim_t + ph), sin(anim_t + ph)) * 6.5
						var sx := player_pos.x + s_off.x; var sz := player_pos.z + s_off.y
						a["target"] = Vector3(sx, maxf(player_pos.y + 3.6, DesertMath.sample_desert_height(sx, sz) + 3.8), sz)
						a["state"] = "swoop"
						a["timer"] = 7.5
						a["swoop_cd"] = 14.0 + fmod(ph * 4.3, 10.0)
					elif t_left <= 0.0 and not perches.is_empty():
						for pi in range(perches.size()):
							if not bool(perches[pi]["busy"]):
								perches[pi]["busy"] = true
								a["perch_idx"] = pi
								a["target"] = perches[pi]["pos"] as Vector3
								a["state"] = "approach"
								a["timer"] = 16.0
								break
				elif state == "swoop":
					target_pos = a["target"] as Vector3
					move_spd = 16.5
					if cur.distance_to(target_pos) < 3.0 or t_left <= 0.0:
						a["state"] = "circle"
						a["timer"] = 9.0 + fmod(ph * 2.9, 6.0)
						a["flap_t"] = 2.0
				elif state == "approach":
					target_pos = a["target"] as Vector3
					move_spd = 9.5
					if cur.distance_to(target_pos) < 0.85:
						var pi := int(a["perch_idx"])
						n.global_position = target_pos
						if pi >= 0 and pi < perches.size():
							n.rotation.y = float(perches[pi]["yaw"])
						a["state"] = "perch"
						a["timer"] = 12.0 + fmod(ph * 5.1, 10.0)
						continue
					elif t_left <= 0.0:
						var pi := int(a["perch_idx"])
						if pi >= 0 and pi < perches.size():
							perches[pi]["busy"] = false
						a["perch_idx"] = -1
						a["state"] = "circle"
						a["timer"] = 10.0
				var diff := target_pos - cur
				var dlen := diff.length()
				if dlen > 0.05:
					var dir := diff / dlen
					n.global_position = cur + dir * minf(move_spd * delta, dlen)
					var want_yaw := atan2(-dir.x, -dir.z)
					n.rotation.y = lerp_angle(n.rotation.y, want_yaw, clampf(delta * 3.8, 0.0, 1.0))
					# Subtle soaring roll wobble (classic turkey vulture flight!)
					var roll := (sin(anim_t * 1.45 + ph) * 11.0 + (12.0 if state == "circle" else 0.0))
					n.rotation.z = lerpf(n.rotation.z, deg_to_rad(roll), clampf(delta * 3.5, 0.0, 1.0))
				for wi in range(wings.size()):
					var wp := wings[wi] as Node3D
					var side := -1.0 if wi == 0 else 1.0
					if is_instance_valid(wp):
						# Characteristic Turkey Vulture shallow dihedral V (+13 deg) with occasional slow flaps
						var flap_ang := sin(anim_t * 6.8 + ph) * 28.0 if do_flap else 13.0
						wp.rotation_degrees = wp.rotation_degrees.lerp(Vector3(0.0, 0.0, side * flap_ang), clampf(delta * 8.0, 0.0, 1.0))


static func _add_mm(parent: Node3D, m_name: String, mesh: Mesh, mat: Material, tfs: Array[Transform3D], vis_end: float, shadow: bool) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = tfs.size()
	for i in range(tfs.size()):
		mm.set_instance_transform(i, tfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = m_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Do not set visibility_range_end on hub-wide MultiMesh nodes (origin sits at (0,0,0), culling instances far from origin!)
	var _unused_vis := vis_end
	parent.add_child(mmi)
