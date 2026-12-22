class_name DesertLife
extends RefCounted

## Procedural photorealistic desert flora & fauna (0 KB new heavy assets):
## - Saguaro cacti (fluted 10-rib trunk, curved upward elbow arms, corked base)
## - Prickly pear / Opuntia (branching glaucous pads with crimson tuna fruit)
## - Golden barrel cacti (deeply ribbed spheres with golden crown & woolly apex)
## - Desert thorn bushes / creosote scrub + rolling wind-driven tumbleweeds
## - Desert collared lizards (broad head, double black/white neck collar, whip tail, darting AI)
## - Dromedary camels (single hump, S-curve neck, stilt legs, padded feet, Bedouin saddle packs)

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
	var pad_base := SphereMesh.new(); pad_base.radius = 0.36; pad_base.height = 0.90; pad_base.radial_segments = 9; pad_base.rings = 5
	var fruit_m := SphereMesh.new(); fruit_m.radius = 0.085; fruit_m.height = 0.17; fruit_m.radial_segments = 6; fruit_m.rings = 4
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
	var twig := CylinderMesh.new(); twig.top_radius = 0.018; twig.bottom_radius = 0.048; twig.height = 0.95; twig.radial_segments = 5; twig.rings = 1
	var tuft := SphereMesh.new(); tuft.radius = 0.24; tuft.height = 0.26; tuft.radial_segments = 6; tuft.rings = 4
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
	# Dromedary camel: 1.95m shoulder height, ~2.45m hump peak, ~2.9m length, S-curve neck, padded feet
	var root := Node3D.new()
	root.name = "DesertCamel"
	var coats := [Color(0.68, 0.52, 0.34), Color(0.78, 0.64, 0.46), Color(0.54, 0.38, 0.24)]
	var coat := _get_mat("camel_coat_%d" % coat_variant, coats[coat_variant % coats.size()], 0.90)
	var pad := _get_mat("camel_pad", Color(0.32, 0.24, 0.18), 0.92)
	var saddle := _get_mat("camel_saddle", Color(0.68, 0.18, 0.16), 0.86)
	var trim := _get_mat("camel_trim", Color(0.92, 0.70, 0.22), 0.58)

	var body := Node3D.new(); body.name = "Body"; root.add_child(body)
	var barrel := SphereMesh.new(); barrel.radius = 0.56; barrel.height = 1.95; barrel.radial_segments = 10; barrel.rings = 7
	_add_part(body, barrel, coat, Vector3(0, 1.56, 0), Vector3(90, 0, 0), Vector3(0.94, 1.0, 1.12))
	# Single iconic central-rear dromedary hump!
	var hump := SphereMesh.new(); hump.radius = 0.46; hump.height = 0.98; hump.radial_segments = 10; hump.rings = 6
	_add_part(body, hump, coat, Vector3(0, 2.08, 0.10), Vector3.ZERO, Vector3(0.86, 1.08, 1.15))
	# Deep chest pad
	var chest := SphereMesh.new(); chest.radius = 0.40; chest.height = 0.76; chest.radial_segments = 8; chest.rings = 5
	_add_part(body, chest, coat, Vector3(0, 1.44, -0.68))

	# Long muscular S-curved neck & head facing -Z
	var neck_piv := Node3D.new(); neck_piv.name = "NeckPivot"; neck_piv.position = Vector3(0, 1.56, -0.82); body.add_child(neck_piv)
	var n1 := CylinderMesh.new(); n1.top_radius = 0.19; n1.bottom_radius = 0.27; n1.height = 0.82; n1.radial_segments = 8
	_add_part(neck_piv, n1, coat, Vector3(0, 0.08, -0.34), Vector3(68, 0, 0))
	var n2 := CylinderMesh.new(); n2.top_radius = 0.15; n2.bottom_radius = 0.20; n2.height = 0.92; n2.radial_segments = 8
	_add_part(neck_piv, n2, coat, Vector3(0, 0.62, -0.68), Vector3(14, 0, 0))
	# Head + Roman nose muzzle + ears + dark eyes
	var skull := BoxMesh.new(); skull.size = Vector3(0.26, 0.26, 0.44)
	_add_part(neck_piv, skull, coat, Vector3(0, 1.06, -0.84), Vector3(12, 0, 0))
	var muzzle := BoxMesh.new(); muzzle.size = Vector3(0.20, 0.19, 0.28)
	_add_part(neck_piv, muzzle, pad, Vector3(0, 1.00, -1.14), Vector3(18, 0, 0))
	for ex: float in [-0.14, 0.14]:
		var ear := BoxMesh.new(); ear.size = Vector3(0.06, 0.13, 0.08)
		_add_part(neck_piv, ear, coat, Vector3(ex, 1.22, -0.72), Vector3(-16, 0, -ex * 2.2))

	# Tufted desert tail
	var tail := CylinderMesh.new(); tail.top_radius = 0.04; tail.bottom_radius = 0.025; tail.height = 0.68; tail.radial_segments = 5
	_add_part(body, tail, coat, Vector3(0, 1.32, 0.98), Vector3(-16, 0, 0))
	var tip := SphereMesh.new(); tip.radius = 0.065; tip.height = 0.15; tip.radial_segments = 5; tip.rings = 3
	_add_part(body, tip, pad, Vector3(0, 0.98, 1.08))

	# 4 long stilt legs with knees & broad padded sand feet
	var legs: Array[Node3D] = []
	var leg_pts := [Vector3(-0.34, 1.44, -0.58), Vector3(0.34, 1.44, -0.58), Vector3(-0.34, 1.44, 0.62), Vector3(0.34, 1.44, 0.62)]
	var leg_up := CylinderMesh.new(); leg_up.top_radius = 0.13; leg_up.bottom_radius = 0.08; leg_up.height = 0.78; leg_up.radial_segments = 6
	var leg_lo := CylinderMesh.new(); leg_lo.top_radius = 0.075; leg_lo.bottom_radius = 0.06; leg_lo.height = 0.72; leg_lo.radial_segments = 6
	var foot := CylinderMesh.new(); foot.top_radius = 0.11; foot.bottom_radius = 0.16; foot.height = 0.09; foot.radial_segments = 7
	for li in range(4):
		var piv := Node3D.new(); piv.position = leg_pts[li]; body.add_child(piv)
		_add_part(piv, leg_up, coat, Vector3(0, -0.36, 0))
		var kn := SphereMesh.new(); kn.radius = 0.095; kn.height = 0.16; kn.radial_segments = 6; kn.rings = 3
		_add_part(piv, kn, pad, Vector3(0, -0.74, -0.02))
		_add_part(piv, leg_lo, coat, Vector3(0, -1.08, 0.0))
		_add_part(piv, foot, pad, Vector3(0, -1.40, -0.04))
		legs.append(piv)

	# Optional Bedouin woven saddle blanket + gold trim + pack panniers
	if with_saddle:
		var rug := BoxMesh.new(); rug.size = Vector3(1.12, 0.42, 0.96)
		_add_part(body, rug, saddle, Vector3(0, 1.88, 0.10))
		var band := BoxMesh.new(); band.size = Vector3(1.16, 0.09, 0.99)
		_add_part(body, band, trim, Vector3(0, 1.72, 0.10))
		for sx: float in [-0.62, 0.62]:
			var pack := BoxMesh.new(); pack.size = Vector3(0.28, 0.48, 0.56)
			_add_part(body, pack, pad, Vector3(sx, 1.66, 0.10))

	root.set_meta("legs", legs)
	root.set_meta("neck", neck_piv)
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
	return root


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

	# Animated dromedary camel caravan orbiting focus area
	var fp: Vector2 = spec["focus"]
	for ci in range(camel_cnt):
		var c := build_camel_node(ci % 3, ci % 2 == 0 or hub_id == "e")
		var orbit_r := 46.0 + float(ci) * 14.0 if hub_id != "e" else 88.0 + float(ci) * 9.0
		var ang := float(ci) * 0.28 + 0.5
		var cx := fp.x + cos(ang) * orbit_r
		var cz := fp.y + sin(ang) * orbit_r
		var cy := maxf(DesertMath.sample_desert_height(cx, cz), DesertMath.OCEAN_Y + 0.5)
		c.position = Vector3(cx, cy, cz)
		parent.add_child(c)
		actors.append({"kind": "camel", "node": c, "center": fp, "r": orbit_r, "ang": ang, "spd": 0.042 + float(ci % 2) * 0.008, "ph": float(ci) * 1.4})

	# Basking & darting desert collared lizards near rocks/perimeter (never inside buildings!)
	var bp: Vector3 = spec["beacon"]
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
			n.rotation.y = -ang
			var ph := anim_t * 3.8 + float(a["ph"])
			var legs: Array = n.get_meta("legs", [])
			for li in range(legs.size()):
				var lp := legs[li] as Node3D
				if is_instance_valid(lp):
					lp.rotation.x = sin(ph + (0.0 if (li == 0 or li == 3) else PI)) * 0.24
			var neck := n.get_meta("neck", null) as Node3D
			if is_instance_valid(neck):
				neck.rotation.x = sin(ph * 0.5) * 0.08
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
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 20.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mmi)
