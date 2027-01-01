class_name MountainRaceTrack
extends Node3D

# Multi-coil perimeter mountain-edge racing circuit:
# - Sweeps all 4 outermost valley edges (|X|,|Z| up to ~235m) in asymmetric multi-diameter spiral coils
# - Automatic curvature-proportional banked corners (up to +/-40 deg leaning strictly INTO turns)
# - 4 Clothoid 360-degree Vertical Loops (smooth C2 entry/exit at any speed) + Tabletop Crest Boost Jump
# - 3D Start/Finish Gantry with physical Red-Amber-Green Traffic Light ("Світлофор")
# - 4 Simultaneous AI Rivals + Procedural PBR Asphalt & Clearcoat Metallic Car Paint + Dynamic Shadows

const TRACK_WIDTH := 10.6
const PIT_POS := Vector3(-16.0, 6.2, 72.0)
const LAPS_TOTAL := 3
const CAR_LEN_SEP := 4.85
const CAR_LAT_SEP := 2.16

var frames: Array[Dictionary] = []
var total_length: float = 0.0
var rivals: Array[Dictionary] = []
var pit_parked_car: Node3D
var terrain_height_fn: Callable = Callable()

var _road_mesh_inst: MeshInstance3D
var _rail_mesh_inst: MeshInstance3D
var _pillar_mm: MultiMeshInstance3D
var _cap_mm: MultiMeshInstance3D
var _pillar_positions: Array[Dictionary] = []
var _gantry_light: OmniLight3D
var _tl_bulbs: Dictionary = {"red": [], "amber": [], "green": []}
var _tl_mats: Dictionary = {}
var _race_mode: String = "idle" # "idle", "countdown", "racing"
var player_progress_dist: float = 0.0
var player_driving: bool = false
var player_track_s: float = 0.0
var player_lat: float = 0.0
var player_speed: float = 0.0
var _race_elapsed: float = 0.0
var _idle_ai_accum: float = 0.0
static var _f1_tex_cache: Dictionary = {}


func prebuild_frames() -> void:
	if not frames.is_empty():
		return
	_build_track_frames()


func _ready() -> void:
	prebuild_frames()
	_build_track_geometry_and_collision()
	_build_pit_stop_station()
	_spawn_ai_rivals()
	ConfigManager.graphics_changed.connect(_apply_shadow_settings)
	_apply_shadow_settings()


func _exit_tree() -> void:
	if ConfigManager.graphics_changed.is_connected(_apply_shadow_settings):
		ConfigManager.graphics_changed.disconnect(_apply_shadow_settings)
	_f1_tex_cache.clear()


func _build_track_frames() -> void:
	frames.clear()

	# 2 Double Spirals (2.25 stacked turns each = 810 deg corkscrew climb & corkscrew descent!)
	var spiral1 := _sample_spiral_helix(Vector3(126.0, 12.0, 134.0), Vector3(0.0, 0.0, 1.0), -1.0, 2.25, 42.0, 34.0, 54.0, 336)
	var end_s1: Vector3 = spiral1[spiral1.size() - 1]
	var dir_s1 := Vector3(1.0, 0.0, 0.0)

	var spiral2 := _sample_spiral_helix(Vector3(-176.0, 58.0, -212.0), Vector3(-1.0, 0.0, 0.0), -1.0, 2.25, 40.0, 32.0, 18.0, 336)
	var end_s2: Vector3 = spiral2[spiral2.size() - 1]
	var dir_s2 := Vector3(0.0, 0.0, 1.0)

	# 4 Clothoid 360-degree Vertical Loops placed around perimeter ridges & valleys
	var loop1 := _sample_clothoid_loop(Vector3(232.0, 22.0, -24.0), Vector3(0.0, 0.0, -1.0), 14.0, -16.0, 64)
	var end_l1: Vector3 = loop1[loop1.size() - 1]["pos"]
	var loop2 := _sample_clothoid_loop(Vector3(76.0, 24.0, -234.0), Vector3(-1.0, 0.0, 0.0), 14.0, -16.0, 64)
	var end_l2: Vector3 = loop2[loop2.size() - 1]["pos"]
	var loop3 := _sample_clothoid_loop(Vector3(-234.0, 20.0, -32.0), Vector3(0.0, 0.0, 1.0), 14.5, -16.0, 64)
	var end_l3: Vector3 = loop3[loop3.size() - 1]["pos"]
	var loop4 := _sample_clothoid_loop(Vector3(-20.0, 18.0, 224.0), Vector3(1.0, 0.0, 0.0), 14.5, -16.0, 64)
	var end_l4: Vector3 = loop4[loop4.size() - 1]["pos"]

	# Frame 0 starts strictly at PIT_POS (-16, 6.3, 72) heading +X (Start/Finish Gantry line -> s=0.0!)
	var sec0_pts: Array[Vector3] = [
		Vector3(-16.0, 6.3, 72.0),
		Vector3(18.0, 6.3, 72.0),
		Vector3(64.0, 12.5, 76.0),
		Vector3(106.0, 12.0, 90.0),
		Vector3(124.0, 12.0, 112.0),
		Vector3(126.0, 12.0, 134.0)
	]
	var sec1_pts: Array[Vector3] = [
		end_s1,
		Vector3(198.0, 56.5, 161.0),      # Keep left turn curving smoothly from Double Spiral 1 (no flat roll oscillation)
		Vector3(224.0, 60.0, 138.0),      # Wide sweeping SE corner onto East ridge (y>=60!)
		Vector3(234.0, 48.0, 106.0),      # Smooth crest entry
		Vector3(234.0, 22.0, 64.0),       # East canyon dip
		Vector3(234.0, 60.0, 20.0),       # Eagle Peak climb (y=60!)
		Vector3(232.0, 22.0, -24.0)       # Smooth dive into Loop 1
	]
	var sec2_pts: Array[Vector3] = [
		end_l1,
		Vector3(216.0, 52.0, -96.0),      # Steep NE climb
		Vector3(198.0, 20.0, -184.0),     # Fast drop into NE curve
		Vector3(144.0, 34.0, -228.0),
		Vector3(104.0, 24.5, -234.0),
		Vector3(76.0, 24.0, -234.0)
	]
	var sec3_pts: Array[Vector3] = [
		end_l2,
		Vector3(end_l2.x - 16.0, 24.8, end_l2.z),
		Vector3(0.0, 27.6, -212.5),        # Nearly straight 40m glide from z=-218 onto jump lane
		Vector3(-12.0, 28.5, -212.0),      # Straight approach entry aligned with jump chute
		Vector3(-24.0, 39.0, -212.0),      # Straight ramp incline along -X
		Vector3(-36.0, 41.5, -212.0),      # Tabletop Boost Jump Crest (level-straight along -X!)
		Vector3(-74.0, 30.0, -212.0),      # Straight downslope landing zone
		Vector3(-96.0, 30.0, -212.0),      # Straight landing runout holding exact z=-212
		Vector3(-116.0, 30.0, -212.0),     # Extended straight landing bay through max Nitro range
		Vector3(-148.0, 45.0, -212.0),     # Smooth collinear climb straight into NW Spiral 2!
		Vector3(-176.0, 58.0, -212.0)
	]
	var sec4_pts: Array[Vector3] = [
		end_s2,
		Vector3(end_s2.x - 2.0, 20.0, end_s2.z + 24.0), # Gentle upward transition out of Spiral 2 bottom
		Vector3(-220.0, 36.0, -112.0),     # Gradual West climb without steep ramp snap
		Vector3(-233.0, 34.0, -72.0),      # West ridge sweep toward Loop 3
		Vector3(-234.0, 20.0, -32.0)
	]
	var sec5_pts: Array[Vector3] = [
		end_l3,
		Vector3(-224.0, 52.0, 56.0),      # Steep SW mountain peak
		Vector3(-204.0, 20.0, 148.0),     # Steep 32m ocean-valley plunge
		Vector3(-154.0, 44.0, 214.0),     # South-West ridge climb
		Vector3(-78.0, 20.0, 224.0),
		Vector3(-20.0, 18.0, 224.0)
	]
	var sec6_pts: Array[Vector3] = [
		end_l4,
		Vector3(end_l4.x + 22.0, 20.8, end_l4.z),
		Vector3(56.0, 28.0, 198.0),       # Smooth sweeping curve straight out of Loop 4 exit (z~208)
		Vector3(70.0, 32.0, 170.0),       # Wide East turn
		Vector3(44.0, 32.0, 144.0),       # Broad entry onto elevated return bridge
		Vector3(-30.0, 28.0, 134.0),      # Elevated panoramic return bridge
		Vector3(-76.0, 18.0, 118.0),      # Smooth descent toward valley floor
		Vector3(-106.0, 11.0, 100.0),     # Wide sweeping West arc (no tight hairpin!)
		Vector3(-108.0, 8.2, 82.0),
		Vector3(-84.0, 6.6, 73.0),
		Vector3(-52.0, 6.3, 72.0),        # Straight Starting Grid approach
		Vector3(-16.0, 6.3, 72.0)
	]

	var road0 := _sample_hermite_road(sec0_pts, Vector3(1, 0, 0), Vector3(0, 0, 1), 1.6)
	var road1 := _sample_hermite_road(sec1_pts, dir_s1, Vector3(0, 0, -1), 1.6)
	var road2 := _sample_hermite_road(sec2_pts, Vector3(0, 0, -1), Vector3(-1, 0, 0), 1.6)
	var road3 := _sample_hermite_road(sec3_pts, Vector3(-1, 0, 0), Vector3(-1, 0, 0), 1.6)
	var road4 := _sample_hermite_road(sec4_pts, dir_s2, Vector3(0, 0, 1), 1.6)
	var road5 := _sample_hermite_road(sec5_pts, Vector3(0, 0, 1), Vector3(1, 0, 0), 1.6)
	var road6 := _sample_hermite_road(sec6_pts, Vector3(1, 0, 0), Vector3(1, 0, 0), 1.6)

	var empty_loop: Array[Dictionary] = []
	var sections: Array = [
		{"road": road0, "loop": empty_loop},
		{"road": spiral1, "loop": empty_loop},
		{"road": road1, "loop": loop1},
		{"road": road2, "loop": loop2},
		{"road": road3, "loop": empty_loop},
		{"road": spiral2, "loop": empty_loop},
		{"road": road4, "loop": loop3},
		{"road": road5, "loop": loop4},
		{"road": road6, "loop": empty_loop}
	]

	# Build unified ordered point & tangent sequence
	var raw_frames: Array[Dictionary] = []
	for sec in sections:
		var r_pts: Array = sec["road"]
		for ri: int in range(r_pts.size() - 1):
			var p: Vector3 = r_pts[ri]
			var flat_grid := (p.x > -58.0 and p.x < 22.0 and absf(p.z - 72.0) < 6.0)
			var flat_jump := (p.x <= -10.0 and p.x >= -120.0 and absf(p.z - (-212.0)) < 5.0)
			var crest_boost := (p.x <= -32.0 and p.x >= -39.0 and absf(p.z - (-212.0)) < 5.0)
			raw_frames.append({"pos": p, "is_loop": false, "loop_u": 0.0, "is_flat": flat_grid or flat_jump, "is_crest": crest_boost})
		var l_pts: Array = sec["loop"]
		for li: int in range(maxi(l_pts.size() - 1, 0)):
			raw_frames.append(l_pts[li])

	var n: int = raw_frames.size()

	# Relax curvature spikes along non-loop, non-flat track segments while preserving endpoints/ramps cleanly
	for _s_pass: int in range(8):
		var npos := PackedVector3Array()
		npos.resize(n)
		for i: int in range(n):
			var rf: Dictionary = raw_frames[i]
			var p: Vector3 = rf["pos"]
			var prev_f: Dictionary = raw_frames[(i - 1 + n) % n]
			var next_f: Dictionary = raw_frames[(i + 1) % n]
			var p2_f: Dictionary = raw_frames[(i - 2 + n) % n]
			var n2_f: Dictionary = raw_frames[(i + 2) % n]
			var near_loop := bool(rf["is_loop"]) or bool(prev_f["is_loop"]) or bool(next_f["is_loop"]) or bool(p2_f["is_loop"]) or bool(n2_f["is_loop"])
			var near_flat := bool(rf.get("is_flat", false)) or bool(prev_f.get("is_flat", false)) or bool(next_f.get("is_flat", false))
			# Keep spiral entries/exits & start/finish seams pinned too
			var near_pit := (absf(p.z - 72.0) < 3.0 and p.x >= -24.0 and p.x <= 6.0)
			if near_loop or near_flat or near_pit:
				npos[i] = p
			else:
				npos[i] = (prev_f["pos"] as Vector3) * 0.22 + p * 0.56 + (next_f["pos"] as Vector3) * 0.22
		for i: int in range(n):
			raw_frames[i]["pos"] = npos[i]

	# Compute smooth track tangents and automatic curvature-based bank angle
	var banks: PackedFloat32Array = PackedFloat32Array()
	banks.resize(n)

	for i: int in range(n):
		var rf: Dictionary = raw_frames[i]
		if bool(rf["is_loop"]) or bool(rf.get("is_flat", false)):
			banks[i] = 0.0
			continue
		var p_prev: Vector3 = raw_frames[(i - 2 + n) % n]["pos"]
		var p_cur: Vector3 = rf["pos"]
		var p_next: Vector3 = raw_frames[(i + 2) % n]["pos"]
		var f0 := Vector3(p_cur.x - p_prev.x, 0.0, p_cur.z - p_prev.z).normalized()
		var f1 := Vector3(p_next.x - p_cur.x, 0.0, p_next.z - p_cur.z).normalized()
		if f0.length_squared() < 0.01 or f1.length_squared() < 0.01:
			banks[i] = 0.0
			continue
		var f_mid := (f0 + f1).normalized()
		var right_xz := f_mid.cross(Vector3.UP).normalized()
		var ds_xz := maxf(Vector2(p_next.x - p_prev.x, p_next.z - p_prev.z).length(), 1.0)
		var kappa := (f1 - f0).dot(right_xz) / ds_xz
		# Right turn (kappa > 0) -> positive bank leaning right INTO the turn; Left turn -> negative bank!
		banks[i] = clampf(atan(kappa * 42.0), -deg_to_rad(40.0), deg_to_rad(40.0))

	# Multi-pass Gaussian smoothing on bank angles so every curve leans smoothly BEFORE & THROUGH apex
	for _pass: int in range(14):
		var nb := PackedFloat32Array()
		nb.resize(n)
		for i: int in range(n):
			var rf: Dictionary = raw_frames[i]
			if bool(rf["is_loop"]):
				nb[i] = 0.0
			else:
				var w := 0.25 * banks[(i - 1 + n) % n] + 0.50 * banks[i] + 0.25 * banks[(i + 1) % n]
				if bool(rf.get("is_flat", false)):
					w *= 0.25
				nb[i] = w
		banks = nb

	# Zero residual bank inside loop entries/exits cleanly (last ~4 frames fade smoothly)
	total_length = 0.0
	for i: int in range(n):
		var cur: Dictionary = raw_frames[i]
		var next_r: Dictionary = raw_frames[(i + 1) % n]
		var prev_r: Dictionary = raw_frames[(i - 1 + n) % n]
		var p: Vector3 = cur["pos"]
		var next_p: Vector3 = next_r["pos"]

		var fwd: Vector3
		var right: Vector3
		var up: Vector3
		if bool(cur["is_loop"]):
			fwd = cur["fwd"]
			right = cur["right"]
			up = cur["up"]
		else:
			fwd = (next_p - (prev_r["pos"] as Vector3)).normalized()
			if fwd.length_squared() < 0.01:
				fwd = Vector3.RIGHT
			var raw_right := fwd.cross(Vector3.UP).normalized()
			if raw_right.length_squared() < 0.01:
				raw_right = Vector3.RIGHT
			var raw_up := raw_right.cross(fwd).normalized()
			var b_rad := banks[i]
			var rot_b := Basis(fwd, b_rad)
			right = (rot_b * raw_right).normalized()
			up = (rot_b * raw_up).normalized()

		var is_crest := bool(cur.get("is_crest", false))
		var is_boost := is_crest or (not bool(cur["is_loop"]) and bool(next_r["is_loop"])) or (bool(cur["is_loop"]) and float(cur["loop_u"]) < 0.14)
		var is_grid := bool(cur.get("is_flat", false))
		frames.append({
			"pos": p,
			"fwd": fwd,
			"right": right,
			"up": up,
			"bank_deg": rad_to_deg(banks[i]),
			"width": TRACK_WIDTH + (1.8 if is_grid else 0.0),
			"is_gap": false,
			"is_boost": is_boost,
			"is_crest_boost": is_crest,
			"is_loop": bool(cur["is_loop"]),
			"loop_u": float(cur.get("loop_u", 0.0)),
			"is_pit": is_grid,
			"s": total_length
		})
		total_length += p.distance_to(next_p)


func _sample_spiral_helix(start_pos: Vector3, fwd_dir: Vector3, turn_sign: float, turns: float, r_start: float, r_end: float, y_end: float, steps: int = 168) -> Array[Vector3]:
	var fwd0 := Vector3(fwd_dir.x, 0.0, fwd_dir.z).normalized()
	var right0 := fwd0.cross(Vector3.UP).normalized()
	var center := start_pos + right0 * (turn_sign * r_start)
	var rad0 := -right0 * turn_sign
	var out: Array[Vector3] = []
	for i: int in range(steps + 1):
		var u := float(i) / float(steps)
		var su := u * u * (3.0 - 2.0 * u)
		var r := lerpf(r_start, r_end, su)
		var y := lerpf(start_pos.y, y_end, su)
		var theta := u * turns * TAU
		var radial := rad0.rotated(Vector3.UP, -turn_sign * theta)
		out.append(Vector3(center.x + radial.x * r, y, center.z + radial.z * r))
	return out


func _sample_hermite_road(ctrl_pts: Array[Vector3], entry_tan: Vector3, exit_tan: Vector3, step_m: float = 1.6) -> Array[Vector3]:
	var n := ctrl_pts.size()
	var tans: Array[Vector3] = []
	for i: int in range(n):
		if i == 0:
			var seg0 := ctrl_pts[0].distance_to(ctrl_pts[1])
			tans.append(entry_tan.normalized() * maxf(seg0 * 0.72, 3.5))
		elif i == n - 1:
			var seg_e := ctrl_pts[n - 2].distance_to(ctrl_pts[n - 1])
			tans.append(exit_tan.normalized() * maxf(seg_e * 0.72, 3.5))
		else:
			var d_prev := ctrl_pts[i].distance_to(ctrl_pts[i - 1])
			var d_next := ctrl_pts[i].distance_to(ctrl_pts[i + 1])
			var d := 0.5 * (d_prev + d_next)
			tans.append((ctrl_pts[i + 1] - ctrl_pts[i - 1]).normalized() * maxf(d * 0.78, 3.5))
	var dense: Array[Vector3] = []
	for i: int in range(n - 1):
		var p0 := ctrl_pts[i]
		var p1 := ctrl_pts[i + 1]
		var m0 := tans[i]
		var m1 := tans[i + 1]
		var seg_d := p0.distance_to(p1)
		var steps := maxi(10, int(round(seg_d / 0.35)))
		for s: int in range(steps):
			var t := float(s) / float(steps)
			var t2 := t * t
			var t3 := t2 * t
			var p := (2.0 * t3 - 3.0 * t2 + 1.0) * p0 + (t3 - 2.0 * t2 + t) * m0 + (-2.0 * t3 + 3.0 * t2) * p1 + (t3 - t2) * m1
			dense.append(p)
	dense.append(ctrl_pts[n - 1])
	# Resample by uniform arc length step_m so turns never bunch up or kink at knot boundaries
	var cum := PackedFloat32Array()
	cum.resize(dense.size())
	cum[0] = 0.0
	for k: int in range(1, dense.size()):
		cum[k] = cum[k - 1] + dense[k - 1].distance_to(dense[k])
	var total_d := cum[dense.size() - 1]
	var out_steps := maxi(4, int(round(total_d / step_m)))
	var out: Array[Vector3] = [dense[0]]
	var cur_k := 0
	for u_i: int in range(1, out_steps):
		var target_s := total_d * float(u_i) / float(out_steps)
		while cur_k + 1 < dense.size() - 1 and cum[cur_k + 1] < target_s:
			cur_k += 1
		var span := maxf(cum[cur_k + 1] - cum[cur_k], 0.0001)
		var frac := clampf((target_s - cum[cur_k]) / span, 0.0, 1.0)
		out.append(dense[cur_k].lerp(dense[cur_k + 1], frac))
	out.append(dense[dense.size() - 1])
	return out


func _sample_clothoid_loop(start_pos: Vector3, fwd_dir: Vector3, radius_avg: float, side_shift: float, steps: int = 64) -> Array[Dictionary]:
	# Smooth C2 teardrop clothoid vertical loop: gentle large radius at entry/exit, tighter crown, smoothstep lateral helix!
	var fwd := Vector3(fwd_dir.x, 0.0, fwd_dir.z).normalized()
	var up_w := Vector3.UP
	var right := fwd.cross(up_w).normalized()
	var arc_len := TAU * radius_avg
	var ds := arc_len / float(steps)
	var theta := 0.0
	var p_f := 0.0
	var p_u := 0.0
	var out: Array[Dictionary] = []

	for i: int in range(steps + 1):
		var u := float(i) / float(steps)
		var su := u * u * (3.0 - 2.0 * u)
		var dsu := 6.0 * u * (1.0 - u)
		var pos := start_pos + fwd * p_f + up_w * p_u + right * (side_shift * su)
		var tang := (fwd * cos(theta) + up_w * sin(theta) + right * ((side_shift * dsu) / arc_len)).normalized()
		var raw_inward := (-fwd * sin(theta) + up_w * cos(theta)).normalized()
		var f_right := tang.cross(raw_inward).normalized()
		var f_up := f_right.cross(tang).normalized()
		out.append({
			"pos": pos,
			"fwd": tang,
			"right": f_right,
			"up": f_up,
			"is_loop": true,
			"loop_u": u,
			"is_flat": false,
			"is_crest": false
		})
		if i < steps:
			var u_mid := (float(i) + 0.5) / float(steps)
			var w_mid := (0.30 + 0.70 * pow(sin(PI * u_mid), 2.0)) / 0.65
			var dth := (TAU * w_mid) / float(steps)
			var th_mid := theta + dth * 0.5
			p_f += ds * cos(th_mid)
			p_u += ds * sin(th_mid)
			theta += dth
	return out


func _build_asphalt_pbr_textures() -> Array[Texture2D]:
	const CUSTOM_ASPHALT := "res://assets/textures/pbr_custom/track_asphalt"
	if ResourceLoader.exists(CUSTOM_ASPHALT + "/diff.png") and ResourceLoader.exists(CUSTOM_ASPHALT + "/nor.png") and ResourceLoader.exists(CUSTOM_ASPHALT + "/rough.png"):
		return [
			load(CUSTOM_ASPHALT + "/diff.png") as Texture2D,
			load(CUSTOM_ASPHALT + "/nor.png") as Texture2D,
			load(CUSTOM_ASPHALT + "/rough.png") as Texture2D,
		]
	var sz := 256
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rgh := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var hgt := PackedFloat32Array()
	hgt.resize(sz * sz)

	var rng := RandomNumberGenerator.new()
	rng.seed = 42099

	for y: int in range(sz):
		var v := float(y) / float(sz)
		for x: int in range(sz):
			var u := float(x) / float(sz)
			var grain := rng.randf_range(-0.07, 0.07) + sin(u * TAU * 8.0 + v * TAU * 4.0) * 0.015
			hgt[y * sz + x] = grain
			# Tire track wear sheen along ~u=0.33 and u=0.67
			var tire_wear := exp(-pow((u - 0.34) / 0.11, 2.0)) + exp(-pow((u - 0.66) / 0.11, 2.0))
			var base_v := 0.28 + grain * 0.65 - tire_wear * 0.045
			var col := Color(base_v, base_v * 1.02, base_v * 1.07)

			# Subtle center dashed racing line & crisp edge shoulders
			if absf(u - 0.5) < 0.014 and fmod(v * 2.0, 1.0) < 0.55:
				col = Color(0.95, 0.80, 0.24)
			elif absf(u - 0.04) < 0.012 or absf(u - 0.96) < 0.012:
				col = Color(0.88, 0.90, 0.92)
			alb.set_pixel(x, y, col)

			var rough_v := clampf(0.76 - tire_wear * 0.34 - grain * 0.4, 0.32, 0.90)
			rgh.set_pixel(x, y, Color(rough_v, rough_v, rough_v, 1.0))

	var nor := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y: int in range(sz):
		var ym := (y - 1 + sz) % sz
		var yp := (y + 1) % sz
		for x: int in range(sz):
			var xm := (x - 1 + sz) % sz
			var xp := (x + 1) % sz
			var dx := (hgt[y * sz + xp] - hgt[y * sz + xm]) * 3.8
			var dy := (hgt[yp * sz + x] - hgt[ym * sz + x]) * 3.8
			var n := Vector3(-dx, -dy, 1.0).normalized() * 0.5 + Vector3(0.5, 0.5, 0.5)
			nor.set_pixel(x, y, Color(n.x, n.y, n.z, 1.0))

	alb.generate_mipmaps()
	nor.generate_mipmaps()
	rgh.generate_mipmaps()
	return [
		ImageTexture.create_from_image(alb),
		ImageTexture.create_from_image(nor),
		ImageTexture.create_from_image(rgh)
	]


func _build_track_geometry_and_collision() -> void:
	var pbr := _build_asphalt_pbr_textures()
	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_color = Color(0.86, 0.88, 0.92)
	road_mat.vertex_color_use_as_albedo = true
	road_mat.albedo_texture = pbr[0]
	road_mat.normal_enabled = true
	road_mat.normal_texture = pbr[1]
	road_mat.normal_scale = 0.72
	road_mat.roughness_texture = pbr[2]
	road_mat.roughness = 0.95
	road_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX

	var rail_mat := StandardMaterial3D.new()
	rail_mat.vertex_color_use_as_albedo = true
	rail_mat.metallic = 0.34
	rail_mat.roughness = 0.42
	var r_nor := load("res://assets/textures/pbr/steel_brushed/nor.jpg") as Texture2D
	var r_rgh := load("res://assets/textures/pbr/steel_brushed/rough.jpg") as Texture2D
	if r_nor:
		rail_mat.normal_enabled = true; rail_mat.normal_texture = r_nor; rail_mat.normal_scale = 0.55
	if r_rgh:
		rail_mat.roughness_texture = r_rgh

	var col_body := StaticBody3D.new()
	col_body.name = "RaceTrackCollider"
	col_body.collision_layer = 1
	add_child(col_body)
	var deck_box_tfs: Array[Dictionary] = []

	_pillar_positions.clear()
	var pillar_tfs: Array[Transform3D] = []
	var cap_tfs: Array[Transform3D] = []
	var cap_col_boxes: Array[Dictionary] = []
	var lamp_positions: Array[Vector3] = []

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rail_st := SurfaceTool.new()
	rail_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var n := frames.size()
	var rail_h_left := PackedFloat32Array()
	var rail_h_right := PackedFloat32Array()
	rail_h_left.resize(n)
	rail_h_right.resize(n)
	for i: int in range(n):
		var f_r: Dictionary = frames[i]
		var fp: Vector3 = f_r["pos"]
		var in_lp := bool(f_r["is_loop"])
		var pit_open := bool(f_r["is_pit"]) and fp.x >= -28.0 and fp.x <= 6.0 and absf(fp.z - 72.0) < 6.0
		rail_h_left[i] = 0.24 if in_lp else (0.12 if pit_open else 0.90)
		rail_h_right[i] = 0.24 if in_lp else 0.90
	for _rpass: int in range(3):
		var nl := PackedFloat32Array(); var nr := PackedFloat32Array()
		nl.resize(n); nr.resize(n)
		for i: int in range(n):
			nl[i] = 0.25 * rail_h_left[(i - 1 + n) % n] + 0.50 * rail_h_left[i] + 0.25 * rail_h_left[(i + 1) % n]
			nr[i] = 0.25 * rail_h_right[(i - 1 + n) % n] + 0.50 * rail_h_right[i] + 0.25 * rail_h_right[(i + 1) % n]
		rail_h_left = nl; rail_h_right = nr

	var uv_s := 0.0
	for i: int in range(n):
		var ni := (i + 1) % n
		var a: Dictionary = frames[i]
		var b: Dictionary = frames[ni]
		var pa: Vector3 = a["pos"]
		var pb: Vector3 = b["pos"]
		var seg_d := pa.distance_to(pb)
		var v0 := uv_s * 0.09
		var v1 := (uv_s + seg_d) * 0.09
		uv_s += seg_d

		var ra: Vector3 = a["right"] * (float(a["width"]) * 0.5)
		var rb: Vector3 = b["right"] * (float(b["width"]) * 0.5)
		var ra_u: Vector3 = a["right"]
		var rb_u: Vector3 = b["right"]
		var ua: Vector3 = a["up"]
		var ub: Vector3 = b["up"]

		var c_road := Color(0.92, 0.94, 0.96)
		if bool(a["is_crest_boost"]):
			c_road = Color(1.0, 0.62, 0.24)
		elif bool(a["is_boost"]):
			c_road = Color(0.95, 0.56, 0.18)
		elif bool(a["is_pit"]):
			c_road = Color(0.76, 0.80, 0.86)
		var c_curb := Color(0.92, 0.18, 0.16) if (i % 2 == 0) else Color(0.95, 0.95, 0.94)
		if bool(a["is_loop"]):
			c_curb = Color(0.14, 0.84, 1.0) if (i % 2 == 0) else Color(1.0, 0.80, 0.22)

		var ra_in: Vector3 = ra * 0.86
		var rb_in: Vector3 = rb * 0.86
		_add_quad_uv(st, pa - ra_in, pa + ra_in, pb + rb_in, pb - rb_in, ua, ub, c_road, Vector2(0.05, v0), Vector2(0.95, v0), Vector2(0.95, v1), Vector2(0.05, v1), true)
		_add_quad_uv(st, pa - ra, pa - ra_in, pb - rb_in, pb - rb, ua, ub, c_curb, Vector2(0.0, v0), Vector2(0.04, v0), Vector2(0.04, v1), Vector2(0.0, v1), true)
		_add_quad_uv(st, pa + ra_in, pa + ra, pb + rb, pb + rb_in, ua, ub, c_curb, Vector2(0.96, v0), Vector2(1.0, v0), Vector2(1.0, v1), Vector2(0.96, v1), true)

		var thick_a: Vector3 = -ua * 0.78
		var thick_b: Vector3 = -ub * 0.78
		_add_quad_uv(st, pb - rb + thick_b, pb + rb + thick_b, pa + ra + thick_a, pa - ra + thick_a, -ub, -ua, Color(0.38, 0.40, 0.44), Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, true)
		_add_quad_uv(st, pa - ra + thick_a, pa - ra, pb - rb, pb - rb + thick_b, -ra_u, -rb_u, Color(0.42, 0.44, 0.48), Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, true)
		_add_quad_uv(st, pa + ra, pa + ra + thick_a, pb + rb + thick_b, pb + rb, ra_u, rb_u, Color(0.42, 0.44, 0.48), Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, true)

		if seg_d > 0.05:
			var fwd_d := (pb - pa) / seg_d
			var up_d := (ua + ub).normalized()
			var right_d := fwd_d.cross(up_d).normalized() if absf(fwd_d.dot(up_d)) < 0.99 else ra_u
			up_d = right_d.cross(fwd_d).normalized()
			var seg_b := Basis(right_d, up_d, -fwd_d)
			var w_max := maxf(float(a["width"]), float(b["width"])) + 0.42
			deck_box_tfs.append({"tf": Transform3D(seg_b, (pa + pb) * 0.5 - up_d * 0.44), "sz": Vector3(w_max, 0.76, seg_d + 0.36)})

		for s_dir: float in [-1.0, 1.0]:
			var h_a := rail_h_left[i] if s_dir < 0.0 else rail_h_right[i]
			var h_b := rail_h_left[ni] if s_dir < 0.0 else rail_h_right[ni]
			var ea := pa + ra * s_dir
			var eb := pb + rb * s_dir
			var dir_out_a := ra_u * s_dir
			var dir_out_b := rb_u * s_dir

			var a_ib := ea - dir_out_a * 0.34
			var a_it := ea - dir_out_a * 0.18 + ua * h_a
			var a_ot := ea + dir_out_a * 0.08 + ua * h_a
			var a_ob := ea + dir_out_a * 0.08 - ua * 0.78

			var b_ib := eb - dir_out_b * 0.34
			var b_it := eb - dir_out_b * 0.18 + ub * h_b
			var b_ot := eb + dir_out_b * 0.08 + ub * h_b
			var b_ob := eb + dir_out_b * 0.08 - ub * 0.78

			var wall_c := Color(0.68, 0.72, 0.77) if not bool(a["is_loop"]) else Color(0.24, 0.34, 0.44)
			var cap_c := Color(0.92, 0.30, 0.18) if (bool(a["is_crest_boost"]) or bool(a["is_boost"])) else (Color(0.20, 0.86, 1.0) if bool(a["is_loop"]) else Color(0.86, 0.88, 0.92))
			var flip_r := (s_dir > 0.0)
			_add_quad_uv(rail_st, a_ib, a_it, b_it, b_ib, -dir_out_a, -dir_out_b, wall_c, Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1), flip_r)
			_add_quad_uv(rail_st, a_it, a_ot, b_ot, b_it, ua, ub, cap_c, Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1), flip_r)
			_add_quad_uv(rail_st, a_ot, a_ob, b_ob, b_ot, dir_out_a, dir_out_b, wall_c.darkened(0.14), Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1), flip_r)

		if not bool(a["is_loop"]) and i % 6 == 0:
			var ground_c := _query_terrain_height(pa.x, pa.z)
			if pa.y <= ground_c + 1.8:
				continue
			var fwd_a := (a["fwd"] as Vector3).normalized()
			var cap_basis := Basis(ra_u, ua, -fwd_a).orthonormalized()
			var tilt_sin := Vector2(ua.x, ua.z).length()
			var slope_sin := absf(fwd_a.y)
			var uy := maxf(ua.y, 0.35)
			var hw := float(a["width"]) * 0.5
			var placed_under := false
			var target_center_h := minf(0.84, 1.18 - 0.62 * tilt_sin)
			for lat: float in [0.0, -2.5, 2.5, -3.5, 3.5]:
				if absf(lat) > hw - 1.35:
					continue
				var p_deck := pa + ra_u * lat
				var col_xz := Vector2(p_deck.x, p_deck.z)
				var gh := _query_terrain_height(col_xz.x, col_xz.y)
				var top_y := p_deck.y - target_center_h / uy
				if top_y <= gh + 0.85:
					continue
				var cap_pos := p_deck - ua * 1.12
				var cap_sz := Vector3(2.0, 0.68, 1.35)
				var cap_tf := Transform3D(cap_basis, cap_pos)
				if _can_place_pillar(col_xz, top_y, gh, i, false) and _can_place_box_3d(cap_tf, cap_sz, i):
					var p_h := maxf(top_y - gh + 2.6, 2.2)
					pillar_tfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, p_h, 1.0)), Vector3(col_xz.x, top_y - p_h * 0.5, col_xz.y)))
					cap_tfs.append(Transform3D(cap_basis.scaled_local(cap_sz), cap_pos))
					cap_col_boxes.append({"tf": cap_tf, "sz": cap_sz})
					_pillar_positions.append({"xz": col_xz, "top_y": top_y, "bot_y": gh, "idx": i, "outrigger": false, "lat": lat})
					placed_under = true
					break
			if not placed_under:
				var horiz_r := maxf(Vector2(ra_u.x, ra_u.z).length(), 0.45)
				var out_lat := (hw + 1.8) / horiz_r
				var p_L := pa - ra_u * out_lat
				var p_R := pa + ra_u * out_lat
				var c_L := Vector2(p_L.x, p_L.z)
				var c_R := Vector2(p_R.x, p_R.z)
				var gh_L := _query_terrain_height(c_L.x, c_L.y)
				var gh_R := _query_terrain_height(c_R.x, c_R.y)
				var top_L := p_L.y - target_center_h / uy
				var top_R := p_R.y - target_center_h / uy
				var ok_L := top_L > gh_L + 1.0 and _can_place_pillar(c_L, top_L, gh_L, i, true)
				var ok_R := top_R > gh_R + 1.0 and _can_place_pillar(c_R, top_R, gh_R, i, true)
				if ok_L and ok_R:
					var beam_pos := pa - ua * 1.12
					var beam_sz := Vector3((out_lat + 0.85) * 2.0, 0.68, 1.35)
					var beam_tf := Transform3D(cap_basis, beam_pos)
					if _can_place_box_3d(beam_tf, beam_sz, i):
						for leg_i in range(2):
							var l_xz := c_L if leg_i == 0 else c_R
							var l_top := top_L if leg_i == 0 else top_R
							var l_gh := gh_L if leg_i == 0 else gh_R
							var p_h := maxf(l_top - l_gh + 2.6, 2.2)
							pillar_tfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, p_h, 1.0)), Vector3(l_xz.x, l_top - p_h * 0.5, l_xz.y)))
							_pillar_positions.append({"xz": l_xz, "top_y": l_top, "bot_y": l_gh, "idx": i, "outrigger": true, "lat": -out_lat if leg_i == 0 else out_lat})
						cap_tfs.append(Transform3D(cap_basis.scaled_local(beam_sz), beam_pos))
						cap_col_boxes.append({"tf": beam_tf, "sz": beam_sz})
				elif ok_L != ok_R:
					var side := -1.0 if ok_L else 1.0
					var l_xz := c_L if ok_L else c_R
					var l_top := top_L if ok_L else top_R
					var l_gh := gh_L if ok_L else gh_R
					var b_lat_end := side * (out_lat + 0.85)
					var b_lat_in := -side * 2.4
					var beam_pos := pa + ra_u * ((b_lat_end + b_lat_in) * 0.5) - ua * 1.12
					var beam_sz := Vector3(absf(b_lat_end - b_lat_in), 0.68, 1.35)
					var beam_tf := Transform3D(cap_basis, beam_pos)
					if _can_place_box_3d(beam_tf, beam_sz, i):
						var p_h := maxf(l_top - l_gh + 2.6, 2.2)
						pillar_tfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, p_h, 1.0)), Vector3(l_xz.x, l_top - p_h * 0.5, l_xz.y)))
						_pillar_positions.append({"xz": l_xz, "top_y": l_top, "bot_y": l_gh, "idx": i, "outrigger": true, "lat": side * out_lat})
						cap_tfs.append(Transform3D(cap_basis.scaled_local(beam_sz), beam_pos))
						cap_col_boxes.append({"tf": beam_tf, "sz": beam_sz})

		if bool(a["is_loop"]) and i % 28 == 14:
			lamp_positions.append(pa + ua * 4.0)

	var road_mesh := st.commit()
	var rail_mesh := rail_st.commit()
	var road_col := road_mesh.create_trimesh_shape()
	road_col.backface_collision = true
	var rail_col := rail_mesh.create_trimesh_shape()
	rail_col.backface_collision = true

	var road_cs := CollisionShape3D.new()
	road_cs.shape = road_col
	col_body.add_child(road_cs)
	var rail_cs := CollisionShape3D.new()
	rail_cs.shape = rail_col
	col_body.add_child(rail_cs)

	# Solid volumetric deck slabs ensure player/vehicles can never pass through underside or deck seams
	for db: Dictionary in deck_box_tfs:
		var d_cs := CollisionShape3D.new()
		var d_box := BoxShape3D.new()
		d_box.size = db["sz"] as Vector3
		d_cs.shape = d_box
		d_cs.transform = db["tf"] as Transform3D
		col_body.add_child(d_cs)

	_road_mesh_inst = MeshInstance3D.new()
	_road_mesh_inst.name = "RaceTrackRoadMesh"
	_road_mesh_inst.mesh = road_mesh
	_road_mesh_inst.material_override = road_mat
	add_child(_road_mesh_inst)

	_rail_mesh_inst = MeshInstance3D.new()
	_rail_mesh_inst.name = "RaceTrackBarrierMesh"
	_rail_mesh_inst.mesh = rail_mesh
	_rail_mesh_inst.material_override = rail_mat
	add_child(_rail_mesh_inst)

	if pillar_tfs.size() > 0:
		var pm := CylinderMesh.new(); pm.top_radius = 0.62; pm.bottom_radius = 0.85; pm.height = 1.0; pm.radial_segments = 12; pm.rings = 1
		var p_mat := PbrMat.make("concrete_clean", Color(0.76, 0.78, 0.82), Vector3(2.0, 2.0, 1.0), 0.90, 0.0, true, 0.80)
		_pillar_mm = _add_mm(pm, p_mat, pillar_tfs)
		var pil_cyl := CylinderShape3D.new()
		pil_cyl.radius = 0.78
		pil_cyl.height = 1.0
		for p_tf: Transform3D in pillar_tfs:
			var p_cs := CollisionShape3D.new()
			p_cs.shape = pil_cyl
			p_cs.transform = p_tf
			col_body.add_child(p_cs)
		if cap_tfs.size() > 0:
			var cm := BoxMesh.new(); cm.size = Vector3.ONE
			_cap_mm = _add_mm(cm, p_mat, cap_tfs)
			for cb: Dictionary in cap_col_boxes:
				var c_cs := CollisionShape3D.new()
				var c_box := BoxShape3D.new()
				c_box.size = cb["sz"] as Vector3
				c_cs.shape = c_box
				c_cs.transform = cb["tf"] as Transform3D
				col_body.add_child(c_cs)

	_build_loop_neon_rings(lamp_positions)


func _can_place_pillar(col_xz: Vector2, top_y: float, ground_h: float, own_idx: int, is_outrigger: bool = false) -> bool:
	if absf(col_xz.x) < 26.0 and absf(col_xz.y) < 18.0:
		return false
	if col_xz.distance_to(Vector2(-16.0, 64.0)) < 16.0:
		return false
	if col_xz.distance_to(Vector2(-58.0, 34.0)) < 18.0:
		return false
	if col_xz.y >= 10.0 and col_xz.y <= 70.0 and absf(col_xz.x) < 26.0:
		return false
	var bot_y := minf(top_y - maxf(top_y - ground_h + 2.6, 2.2), ground_h)
	var n := frames.size()
	var own_s := float(frames[own_idx]["s"])
	for j: int in range(n):
		var sj := float(frames[j]["s"])
		var arc_d := minf(absf(sj - own_s), maxf(total_length - absf(sj - own_s), 0.0))
		var qf: Dictionary = frames[j]
		var qp: Vector3 = qf["pos"]
		var hw := float(qf["width"]) * 0.5
		if arc_d < 8.0:
			# On own local deck segment, reject if pillar rim reaches within 32cm of top asphalt surface
			var dx_own := Vector2(qp.x - col_xz.x, qp.z - col_xz.y).length()
			if dx_own < hw + 1.0:
				var qup := qf["up"] as Vector3
				var max_cos := 0.65 * Vector2(qup.x, qup.z).length()
				var rim_up := (Vector3(col_xz.x, top_y, col_xz.y) - qp).dot(qup) + max_cos
				if rim_up > -0.32:
					return false
			continue
		var q_clear := hw + (2.5 if not is_outrigger else 1.85)
		if Vector2(qp.x - col_xz.x, qp.z - col_xz.y).length() < q_clear:
			if bot_y <= qp.y + 6.0 and top_y >= qp.y - 1.6:
				return false
	return true


func _can_place_box_3d(box_tf: Transform3D, box_sz: Vector3, own_idx: int) -> bool:
	var n := frames.size()
	var own_s := float(frames[own_idx]["s"])
	var half := box_sz * 0.5
	var nx := clampi(int(ceilf(box_sz.x / 1.5)), 2, 9)
	for ix in range(nx + 1):
		var lx := lerpf(-half.x, half.x, float(ix) / float(nx))
		for iy: float in [-1.0, 1.0]:
			for iz: float in [-1.0, 1.0]:
				var wp: Vector3 = box_tf * Vector3(lx, iy * half.y, iz * half.z)
				for j: int in range(n):
					var qf: Dictionary = frames[j]
					var qp: Vector3 = qf["pos"]
					if wp.distance_squared_to(qp) > 100.0:
						continue
					var sj := float(qf["s"])
					var arc_d := minf(absf(sj - own_s), maxf(total_length - absf(sj - own_s), 0.0))
					var df := wp - qp
					var rx := absf(df.dot(qf["right"] as Vector3))
					var fx := absf(df.dot(qf["fwd"] as Vector3))
					var ux := df.dot(qf["up"] as Vector3)
					var hw := float(qf["width"]) * 0.5 + 0.35
					if arc_d < 8.0:
						# Own local segment: NEVER poke into/above underside concrete (-0.76..+3.5)
						if rx <= hw and fx <= 1.8 and ux > -0.76 and ux < 3.5:
							return false
					else:
						# Any other turn/tier: reject if touching deck, barrier wall, or airspace!
						if rx <= hw + 0.45 and fx <= 1.8 and ux > -1.05 and ux < 3.6:
							return false
	return true


func _query_terrain_height(x: float, z: float) -> float:
	if terrain_height_fn.is_valid():
		return float(terrain_height_fn.call(x, z))
	var dist := Vector2(x, z).length()
	var rim := clampf((dist - 120.0) / 110.0, 0.0, 1.0)
	return 2.5 + rim * rim * 28.0


func _add_mm(mesh: Mesh, mat: Material, tfs: Array[Transform3D]) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = tfs.size()
	for i: int in range(tfs.size()):
		mm.set_instance_transform(i, tfs[i])
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)
	return mmi


func _add_quad_uv(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, n0: Vector3, n1: Vector3, col: Color, uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2, flip_face: bool = false) -> void:
	if flip_face:
		st.set_color(col); st.set_normal(n0); st.set_uv(uv0); st.add_vertex(v0)
		st.set_color(col); st.set_normal(n1); st.set_uv(uv2); st.add_vertex(v2)
		st.set_color(col); st.set_normal(n0); st.set_uv(uv1); st.add_vertex(v1)
		st.set_color(col); st.set_normal(n0); st.set_uv(uv0); st.add_vertex(v0)
		st.set_color(col); st.set_normal(n1); st.set_uv(uv3); st.add_vertex(v3)
		st.set_color(col); st.set_normal(n1); st.set_uv(uv2); st.add_vertex(v2)
	else:
		st.set_color(col); st.set_normal(n0); st.set_uv(uv0); st.add_vertex(v0)
		st.set_color(col); st.set_normal(n0); st.set_uv(uv1); st.add_vertex(v1)
		st.set_color(col); st.set_normal(n1); st.set_uv(uv2); st.add_vertex(v2)
		st.set_color(col); st.set_normal(n0); st.set_uv(uv0); st.add_vertex(v0)
		st.set_color(col); st.set_normal(n1); st.set_uv(uv2); st.add_vertex(v2)
		st.set_color(col); st.set_normal(n1); st.set_uv(uv3); st.add_vertex(v3)


func _build_loop_neon_rings(lamp_positions: Array[Vector3]) -> void:
	var neon := StandardMaterial3D.new()
	neon.albedo_color = Color(0.18, 0.88, 1.0)
	neon.emission_enabled = true
	neon.emission = Color(0.18, 0.88, 1.0)
	neon.emission_energy_multiplier = 2.6
	var arch := TorusMesh.new(); arch.inner_radius = 6.0; arch.outer_radius = 6.38; arch.rings = 28; arch.ring_segments = 10
	var arch_tfs: Array[Transform3D] = []
	for i: int in range(frames.size()):
		var f: Dictionary = frames[i]
		if bool(f["is_loop"]) and i % 6 == 0:
			var fw: Vector3 = f["fwd"]; var rt: Vector3 = f["right"]; var up: Vector3 = f["up"]
			arch_tfs.append(Transform3D(Basis(rt, fw, up), (f["pos"] as Vector3) + up * 2.8))
	if not arch_tfs.is_empty():
		var arch_mm := _add_mm(arch, neon, arch_tfs)
		arch_mm.name = "RaceTrackLoopNeonArches"
		arch_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for lp: Vector3 in lamp_positions:
		var l := OmniLight3D.new()
		l.position = lp
		l.light_color = Color(0.32, 0.88, 1.0)
		l.light_energy = 2.4
		l.omni_range = 22.0
		l.shadow_enabled = false
		add_child(l)


func _build_pit_stop_station() -> void:
	var pit := Node3D.new()
	pit.name = "RacePitStop"
	pit.position = Vector3(-16.0, 6.2, 72.0)
	add_child(pit)

	var concrete := PbrMat.make("concrete_clean", Color(0.84, 0.85, 0.88), Vector3(3.0, 2.0, 1.0), 0.90, 0.0, false, 0.75)
	var steel := PbrMat.make("steel_brushed", Color(0.55, 0.58, 0.62), Vector3(2.0, 2.0, 1.0), 0.34, 0.88, false, 0.60)
	var red_mat := StandardMaterial3D.new(); red_mat.albedo_color = Color(0.84, 0.16, 0.14); red_mat.roughness = 0.24; red_mat.metallic = 0.45; red_mat.clearcoat_enabled = true

	# Pit Canopy Shelter on North Side (shifted clear of Gantry Pillar at Z=-6.4)
	var pad := BoxMesh.new(); pad.size = Vector3(16.0, 0.4, 7.6)
	var pmi := MeshInstance3D.new(); pmi.mesh = pad; pmi.material_override = concrete; pmi.position = Vector3(0.0, -0.05, -9.8)
	pit.add_child(pmi)
	var sb_pad := StaticBody3D.new(); sb_pad.position = Vector3(0.0, -0.05, -9.8)
	var cs_pad := CollisionShape3D.new(); var bs_pad := BoxShape3D.new(); bs_pad.size = Vector3(16.0, 0.4, 7.6)
	cs_pad.shape = bs_pad; sb_pad.add_child(cs_pad); pit.add_child(sb_pad)

	for px: float in [-6.8, 6.8]:
		var col := BoxMesh.new(); col.size = Vector3(0.45, 4.4, 0.45)
		var cmi := MeshInstance3D.new(); cmi.mesh = col; cmi.material_override = red_mat; cmi.position = Vector3(px, 2.2, -12.8)
		pit.add_child(cmi)
		var cmi2 := MeshInstance3D.new(); cmi2.mesh = col; cmi2.material_override = red_mat; cmi2.position = Vector3(px, 2.2, -7.0)
		pit.add_child(cmi2)

	var roof := BoxMesh.new(); roof.size = Vector3(15.6, 0.38, 6.8)
	var rmi := MeshInstance3D.new(); rmi.mesh = roof; rmi.material_override = red_mat; rmi.position = Vector3(0.0, 4.55, -9.9)
	pit.add_child(rmi)

	var sign_lbl := Label3D.new()
	sign_lbl.font = ConfigManager.get_ui_font()
	sign_lbl.text = ConfigManager.t("sign_track")
	sign_lbl.position = Vector3(0.0, 5.15, -6.4)
	sign_lbl.pixel_size = 0.0085
	sign_lbl.font_size = 48
	sign_lbl.modulate = Color(1.0, 0.90, 0.36)
	pit.add_child(sign_lbl)

	var pit_l := OmniLight3D.new()
	pit_l.position = Vector3(0.0, 3.9, -7.4); pit_l.light_color = Color(1.0, 0.90, 0.72)
	pit_l.light_energy = 2.8; pit_l.omni_range = 18.0; pit_l.shadow_enabled = false
	pit.add_child(pit_l)

	# Checkered Start/Finish Gantry Bridge across track at (0, 0, 0) in Pit space (facing -X along approaching Grid)
	for sx: float in [-6.4, 6.4]:
		var ap := BoxMesh.new(); ap.size = Vector3(0.55, 6.2, 0.55)
		var ami := MeshInstance3D.new(); ami.mesh = ap; ami.material_override = steel; ami.position = Vector3(0.0, 3.1, sx)
		pit.add_child(ami)
	var gantry_bar := BoxMesh.new(); gantry_bar.size = Vector3(1.1, 0.9, 13.6)
	var tmi := MeshInstance3D.new(); tmi.mesh = gantry_bar; tmi.material_override = steel; tmi.position = Vector3(0.0, 5.9, 0.0)
	pit.add_child(tmi)

	# Crisp PBR Road Markings via Godot Decal (Checkered Start/Finish Line & Pit Bay Zone)
	var chk_img := Image.create(64, 256, false, Image.FORMAT_RGBA8)
	for y: int in range(256):
		for x: int in range(64):
			var col := Color(0, 0, 0, 0)
			if x < 6 or x >= 58:
				col = Color(0.92, 0.16, 0.14, 0.92)
			else:
				var white_cell := ((x / 16) + (y / 16)) % 2 == 0
				col = Color(0.96, 0.96, 0.95, 0.95) if white_cell else Color(0.08, 0.08, 0.09, 0.95)
			chk_img.set_pixel(x, y, col)
	chk_img.generate_mipmaps()
	var start_decal := Decal.new()
	start_decal.name = "StartFinishDecal"
	start_decal.texture_albedo = ImageTexture.create_from_image(chk_img)
	start_decal.size = Vector3(2.8, 0.65, 11.4)
	start_decal.position = Vector3(0.0, 0.12, 0.0)
	start_decal.upper_fade = 0.08
	start_decal.lower_fade = 0.08
	start_decal.albedo_mix = 0.94
	pit.add_child(start_decal)

	var pit_img := Image.create(256, 128, false, Image.FORMAT_RGBA8)
	for y: int in range(128):
		for x: int in range(256):
			var col := Color(0, 0, 0, 0)
			var edge := (x < 10 or x >= 246 or y < 10 or y >= 118)
			if edge:
				var stripe := ((x + y) / 14) % 2 == 0
				col = Color(0.95, 0.72, 0.12, 0.90) if stripe else Color(0.12, 0.12, 0.14, 0.90)
			elif y > 54 and y < 74 and (x > 36 and x < 220):
				col = Color(0.92, 0.22, 0.16, 0.55)
			pit_img.set_pixel(x, y, col)
	pit_img.generate_mipmaps()
	var pit_decal := Decal.new()
	pit_decal.name = "PitZoneDecal"
	pit_decal.texture_albedo = ImageTexture.create_from_image(pit_img)
	pit_decal.size = Vector3(13.8, 0.50, 5.4)
	pit_decal.position = Vector3(0.0, 0.16, -9.8)
	pit_decal.upper_fade = 0.08
	pit_decal.lower_fade = 0.08
	pit_decal.albedo_mix = 0.90
	pit.add_child(pit_decal)

	# Overhead 3D Racing Traffic Light ("Світлофор") visible cleanly from Starting Grid (looking +X toward X=0)!
	var tl_box := BoxMesh.new(); tl_box.size = Vector3(0.55, 2.2, 3.6)
	var tl_mi := MeshInstance3D.new(); tl_mi.mesh = tl_box; tl_mi.material_override = steel; tl_mi.position = Vector3(-0.35, 5.1, 0.0)
	pit.add_child(tl_mi)

	for key: String in ["red", "amber", "green"]:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.14, 0.14, 0.14)
		m.roughness = 0.25
		m.emission_enabled = true
		m.emission = Color.BLACK
		m.emission_energy_multiplier = 0.0
		_tl_mats[key] = m

	var bulb_mesh := SphereMesh.new(); bulb_mesh.radius = 0.24; bulb_mesh.height = 0.44
	var rows := [
		{"key": "red", "y": 5.75},
		{"key": "amber", "y": 5.10},
		{"key": "green", "y": 4.45}
	]
	for row in rows:
		var k := str(row["key"])
		for lz: float in [-1.1, 0.0, 1.1]:
			var bmi := MeshInstance3D.new()
			bmi.mesh = bulb_mesh
			bmi.material_override = _tl_mats[k]
			bmi.position = Vector3(-0.62, float(row["y"]), lz)
			bmi.visibility_range_end = 220.0
			pit.add_child(bmi)
			(_tl_bulbs[k] as Array).append(bmi)

	_gantry_light = OmniLight3D.new()
	_gantry_light.position = Vector3(-1.4, 4.6, 0.0)
	_gantry_light.light_color = Color(1.0, 0.90, 0.72)
	_gantry_light.light_energy = 1.8
	_gantry_light.omni_range = 24.0
	_gantry_light.distance_fade_enabled = true
	_gantry_light.distance_fade_begin = 34.0
	_gantry_light.distance_fade_shadow = 22.0
	_gantry_light.distance_fade_length = 8.0
	pit.add_child(_gantry_light)

	# Parked Player Car waiting inside Pit Canopy clear of Start/Finish Gantry Pillar (-16, 62.2)
	pit_parked_car = build_sports_car_mesh(Color(0.14, 0.48, 0.96), false)
	pit_parked_car.position = Vector3(0.0, 0.25, -9.8)
	pit_parked_car.rotation.y = -PI * 0.5
	pit.add_child(pit_parked_car)

	var inter := StaticBody3D.new()
	inter.name = "RaceStartInteract"
	inter.collision_layer = 2
	inter.collision_mask = 0
	inter.position = Vector3(0.0, 1.1, -9.8)
	var ics := CollisionShape3D.new()
	var ibox := BoxShape3D.new(); ibox.size = Vector3(5.8, 2.2, 3.4)
	ics.shape = ibox
	inter.add_child(ics)
	inter.set_meta("interact_id", "race_start")
	inter.set_meta("interact_title", ConfigManager.t("prop_race_start"))
	pit.add_child(inter)


func set_traffic_light(phase: String) -> void:
	if _tl_mats.is_empty():
		return
	var r_mat: StandardMaterial3D = _tl_mats["red"]
	var a_mat: StandardMaterial3D = _tl_mats["amber"]
	var g_mat: StandardMaterial3D = _tl_mats["green"]

	r_mat.emission = Color(1.0, 0.14, 0.10); r_mat.emission_energy_multiplier = 0.0; r_mat.albedo_color = Color(0.20, 0.06, 0.06)
	a_mat.emission = Color(1.0, 0.68, 0.08); a_mat.emission_energy_multiplier = 0.0; a_mat.albedo_color = Color(0.22, 0.15, 0.04)
	g_mat.emission = Color(0.12, 1.0, 0.36); g_mat.emission_energy_multiplier = 0.0; g_mat.albedo_color = Color(0.06, 0.20, 0.08)

	match phase:
		"red3":
			r_mat.emission_energy_multiplier = 5.5; r_mat.albedo_color = Color(1.0, 0.25, 0.20)
			if _gantry_light:
				_gantry_light.light_color = Color(1.0, 0.22, 0.18); _gantry_light.light_energy = 5.2
		"red2":
			r_mat.emission_energy_multiplier = 6.2; r_mat.albedo_color = Color(1.0, 0.25, 0.20)
			a_mat.emission_energy_multiplier = 2.6; a_mat.albedo_color = Color(1.0, 0.72, 0.20)
			if _gantry_light:
				_gantry_light.light_color = Color(1.0, 0.38, 0.15); _gantry_light.light_energy = 5.8
		"amber1":
			a_mat.emission_energy_multiplier = 6.0; a_mat.albedo_color = Color(1.0, 0.78, 0.18)
			if _gantry_light:
				_gantry_light.light_color = Color(1.0, 0.74, 0.16); _gantry_light.light_energy = 6.0
		"go":
			g_mat.emission_energy_multiplier = 6.8; g_mat.albedo_color = Color(0.24, 1.0, 0.45)
			if _gantry_light:
				_gantry_light.light_color = Color(0.24, 1.0, 0.48); _gantry_light.light_energy = 6.5
		_:
			if _gantry_light:
				_gantry_light.light_color = Color(1.0, 0.90, 0.72); _gantry_light.light_energy = 1.8


static func _get_f1_textures() -> Dictionary:
	if not _f1_tex_cache.is_empty():
		return _f1_tex_cache

	const BASE := "res://assets/textures/pbr_custom"
	if ResourceLoader.exists(BASE + "/f1_livery/diff.png") and ResourceLoader.exists(BASE + "/f1_carbon/diff.png") and ResourceLoader.exists(BASE + "/f1_tire/diff.png"):
		_f1_tex_cache = {
			"carbon_alb": load(BASE + "/f1_carbon/diff.png") as Texture2D,
			"carbon_nor": load(BASE + "/f1_carbon/nor.png") as Texture2D,
			"carbon_rgh": load(BASE + "/f1_carbon/rough.png") as Texture2D,
			"livery_alb": load(BASE + "/f1_livery/diff.png") as Texture2D,
			"livery_nor": load(BASE + "/f1_livery/nor.png") as Texture2D,
			"livery_rgh": load(BASE + "/f1_livery/rough.png") as Texture2D,
			"tire_alb": load(BASE + "/f1_tire/diff.png") as Texture2D,
			"tire_nor": load(BASE + "/f1_tire/nor.png") as Texture2D,
			"tire_rgh": load(BASE + "/f1_tire/rough.png") as Texture2D,
		}
		return _f1_tex_cache

	# 1. Twill 2x2 Carbon Fiber Weave (Albedo + Normal + Roughness)
	var csz := 64
	var c_alb := Image.create(csz, csz, false, Image.FORMAT_RGBA8)
	var c_rgh := Image.create(csz, csz, false, Image.FORMAT_RGBA8)
	var c_hgt := PackedFloat32Array()
	c_hgt.resize(csz * csz)
	for y: int in range(csz):
		for x: int in range(csz):
			var tx := (x / 2)
			var ty := (y / 2)
			var diag := (tx + ty) % 4
			var warp := (diag < 2)
			var sub := (x % 2) if warp else (y % 2)
			var shade := (0.24 if warp else 0.14) + float(sub) * 0.03
			c_alb.set_pixel(x, y, Color(shade, shade * 1.02, shade * 1.08, 1.0))
			c_hgt[y * csz + x] = (0.75 if warp else 0.25) + float(sub) * 0.12
			var rv := 0.28 if warp else 0.50
			c_rgh.set_pixel(x, y, Color(rv, rv, rv, 1.0))
	var c_nor := Image.create(csz, csz, false, Image.FORMAT_RGBA8)
	for y: int in range(csz):
		for x: int in range(csz):
			var dx := (c_hgt[y * csz + ((x + 1) % csz)] - c_hgt[y * csz + ((x - 1 + csz) % csz)]) * 2.2
			var dy := (c_hgt[((y + 1) % csz) * csz + x] - c_hgt[((y - 1 + csz) % csz) * csz + x]) * 2.2
			var n := Vector3(-dx, -dy, 1.0).normalized() * 0.5 + Vector3(0.5, 0.5, 0.5)
			c_nor.set_pixel(x, y, Color(n.x, n.y, n.z, 1.0))

	# 2. Glossy Team Livery Paint Texture (Metallic Flake + Racing Pin-Stripes + Panel Shutlines + Cooling Louvres)
	var lsz := 256
	var l_alb := Image.create(lsz, lsz, false, Image.FORMAT_RGBA8)
	var l_rgh := Image.create(lsz, lsz, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77123
	for y: int in range(lsz):
		var v := float(y) / float(lsz)
		for x: int in range(lsz):
			var u := float(x) / float(lsz)
			var flake := rng.randf_range(-0.025, 0.025)
			var col := Color(0.95 + flake, 0.96 + flake, 0.98 + flake, 1.0)
			var rval := 0.14 + absf(flake) * 0.8
			# Twin white/gold center nose stripe & side accent trim
			if absf(u - 0.5) < 0.032 or absf(u - 0.14) < 0.018 or absf(u - 0.86) < 0.018:
				col = Color(1.0, 0.98, 0.92, 1.0)
			# Panel seams & micro rivets
			if (y % 64 == 0) or (absf(u - 0.25) < 0.004) or (absf(u - 0.75) < 0.004):
				col = col.darkened(0.32)
				rval = 0.42
			# Side cooling gill vents near v=0.45..0.68
			if v > 0.46 and v < 0.68 and (y % 12 < 3) and (absf(u - 0.20) < 0.05 or absf(u - 0.80) < 0.05):
				col = Color(0.28, 0.29, 0.32, 1.0)
				rval = 0.65
			l_alb.set_pixel(x, y, col)
			l_rgh.set_pixel(x, y, Color(rval, rval, rval, 1.0))

	# 3. Grooved F1 Rubber Tread & Grain Texture (Albedo + Normal)
	var tsz := 128
	var t_alb := Image.create(tsz, tsz, false, Image.FORMAT_RGBA8)
	var t_hgt := PackedFloat32Array()
	t_hgt.resize(tsz * tsz)
	for y: int in range(tsz):
		var v := float(y) / float(tsz)
		for x: int in range(tsz):
			var u := float(x) / float(tsz)
			var rubber := rng.randf_range(-0.03, 0.03)
			var groove := 0.0
			if v < 0.50: # Tire tread barrel region
				for g: float in [0.16, 0.34, 0.50, 0.66, 0.84]:
					if absf(fmod(v * 2.0, 1.0) - g) < 0.035:
						groove = 1.0
				# Angled water-channel chevron sipes
				if absf(fmod(u * 12.0 + v * 4.0, 1.0) - 0.5) < 0.07:
					groove = maxf(groove, 0.75)
			var tv := clampf(0.11 + rubber - groove * 0.05, 0.03, 0.22)
			t_alb.set_pixel(x, y, Color(tv, tv, tv * 1.04, 1.0))
			t_hgt[y * tsz + x] = 1.0 - groove * 0.85 + rubber * 2.5
	var t_nor := Image.create(tsz, tsz, false, Image.FORMAT_RGBA8)
	for y: int in range(tsz):
		for x: int in range(tsz):
			var dx := (t_hgt[y * tsz + ((x + 1) % tsz)] - t_hgt[y * tsz + ((x - 1 + tsz) % tsz)]) * 2.6
			var dy := (t_hgt[((y + 1) % tsz) * tsz + x] - t_hgt[((y - 1 + tsz) % tsz) * tsz + x]) * 2.6
			var n := Vector3(-dx, -dy, 1.0).normalized() * 0.5 + Vector3(0.5, 0.5, 0.5)
			t_nor.set_pixel(x, y, Color(n.x, n.y, n.z, 1.0))

	var imgs_map := {
		"carbon_alb": c_alb, "carbon_nor": c_nor, "carbon_rgh": c_rgh,
		"livery_alb": l_alb, "livery_rgh": l_rgh, "tire_alb": t_alb, "tire_nor": t_nor
	}
	for nm: String in imgs_map.keys():
		var im: Image = imgs_map[nm]
		im.generate_mipmaps()
		_f1_tex_cache[nm] = ImageTexture.create_from_image(im)
	return _f1_tex_cache


static func _make_loft_hull_mesh(sections: Array) -> ArrayMesh:
	# Each section: [z, width, y_bot, y_top, slope_inset_top]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var n_sec := sections.size()
	for si: int in range(n_sec):
		var s: Array = sections[si]
		var z := float(s[0])
		var hw := float(s[1]) * 0.5
		var yb := float(s[2])
		var yt := float(s[3])
		var it := hw * float(s[4])
		var u_v := float(si) / maxf(float(n_sec - 1), 1.0)
		# Closed 6-point cross-section (CW from rear -> counter-clockwise exterior)
		rings.append([
			{"p": Vector3(-hw, yb + 0.04, z), "u": 0.08, "v": u_v},
			{"p": Vector3(hw, yb + 0.04, z), "u": 0.92, "v": u_v},
			{"p": Vector3(hw * 0.88, (yb + yt) * 0.55, z), "u": 0.78, "v": u_v},
			{"p": Vector3(it, yt, z), "u": 0.58, "v": u_v},
			{"p": Vector3(-it, yt, z), "u": 0.42, "v": u_v},
			{"p": Vector3(-hw * 0.88, (yb + yt) * 0.55, z), "u": 0.22, "v": u_v}
		])
	var k := 6
	for si: int in range(n_sec - 1):
		var r0: Array = rings[si]
		var r1: Array = rings[si + 1]
		for j: int in range(k):
			var jn := (j + 1) % k
			var a: Dictionary = r0[j]; var b: Dictionary = r0[jn]
			var c: Dictionary = r1[jn]; var d: Dictionary = r1[j]
			st.set_uv(Vector2(a["u"], a["v"])); st.add_vertex(a["p"])
			st.set_uv(Vector2(b["u"], b["v"])); st.add_vertex(b["p"])
			st.set_uv(Vector2(c["u"], c["v"])); st.add_vertex(c["p"])
			st.set_uv(Vector2(a["u"], a["v"])); st.add_vertex(a["p"])
			st.set_uv(Vector2(c["u"], c["v"])); st.add_vertex(c["p"])
			st.set_uv(Vector2(d["u"], d["v"])); st.add_vertex(d["p"])
	# Front & Rear end caps
	for cap_idx: int in [0, n_sec - 1]:
		var rc: Array = rings[cap_idx]
		var flip := (cap_idx == n_sec - 1)
		for j: int in range(1, k - 1):
			var p0: Vector3 = rc[0]["p"]
			var p1: Vector3 = rc[j if flip else j + 1]["p"]
			var p2: Vector3 = rc[j + 1 if flip else j]["p"]
			st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(p0)
			st.set_uv(Vector2(0.6, 0.5)); st.add_vertex(p1)
			st.set_uv(Vector2(0.5, 0.6)); st.add_vertex(p2)
	st.generate_normals()
	return st.commit()


static func _add_f1_part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if rot_deg != Vector3.ZERO:
		mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func build_sports_car_mesh(body_col: Color, with_headlights: bool = false) -> Node3D:
	var tex := _get_f1_textures()
	var root := Node3D.new()

	var paint := StandardMaterial3D.new()
	paint.albedo_color = body_col.lightened(0.08)
	paint.albedo_texture = tex["livery_alb"]
	if tex.get("livery_nor") != null:
		paint.normal_enabled = true
		paint.normal_texture = tex["livery_nor"]
		paint.normal_scale = 0.45
	paint.roughness_texture = tex["livery_rgh"]
	paint.roughness = 0.85
	paint.metallic = 0.72
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.96
	paint.clearcoat_roughness = 0.05

	var accent_paint := StandardMaterial3D.new()
	accent_paint.albedo_color = body_col.lightened(0.28)
	accent_paint.roughness = 0.16; accent_paint.metallic = 0.68
	accent_paint.clearcoat_enabled = true; accent_paint.clearcoat = 0.92

	var carbon := StandardMaterial3D.new()
	carbon.albedo_texture = tex["carbon_alb"]
	carbon.normal_enabled = true
	carbon.normal_texture = tex["carbon_nor"]
	carbon.normal_scale = 0.85
	carbon.roughness_texture = tex["carbon_rgh"]
	carbon.roughness = 0.95
	carbon.metallic = 0.25
	carbon.uv1_scale = Vector3(10.0, 10.0, 1.0)

	var titanium := PbrMat.make("steel_brushed", Color(0.84, 0.87, 0.92), Vector3(2.0, 2.0, 1.0), 0.26, 0.94)

	var helmet_mat := StandardMaterial3D.new()
	helmet_mat.albedo_color = Color(0.95, 0.95, 0.96)
	helmet_mat.roughness = 0.12; helmet_mat.metallic = 0.35; helmet_mat.clearcoat_enabled = true

	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = Color(0.04, 0.14, 0.28, 0.82)
	visor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	visor_mat.metallic = 0.76; visor_mat.roughness = 0.05; visor_mat.clearcoat_enabled = true; visor_mat.clearcoat = 1.0
	var v_nor := load("res://assets/textures/pbr_custom/glass_pane/nor.png") as Texture2D
	if v_nor:
		visor_mat.normal_enabled = true; visor_mat.normal_texture = v_nor; visor_mat.normal_scale = 0.20

	var tire_mat := StandardMaterial3D.new()
	tire_mat.albedo_texture = tex["tire_alb"]
	tire_mat.normal_enabled = true
	tire_mat.normal_texture = tex["tire_nor"]
	tire_mat.normal_scale = 0.9
	if tex.get("tire_rgh") != null:
		tire_mat.roughness_texture = tex["tire_rgh"]
	tire_mat.roughness = 0.92

	var compound_ring := StandardMaterial3D.new()
	var ring_tint := body_col.lightened(0.35)
	compound_ring.albedo_color = ring_tint
	compound_ring.emission_enabled = true
	compound_ring.emission = ring_tint
	compound_ring.emission_energy_multiplier = 0.55
	compound_ring.roughness = 0.35

	var rim_mat := PbrMat.make("steel_clean", Color(0.96, 0.97, 1.0), Vector3(2.0, 2.0, 1.0), 0.18, 0.96)

	var caliper_mat := StandardMaterial3D.new()
	caliper_mat.albedo_color = Color(0.92, 0.16, 0.12); caliper_mat.metallic = 0.55; caliper_mat.roughness = 0.25

	var head_glow := StandardMaterial3D.new()
	head_glow.albedo_color = Color(1.0, 0.96, 0.84); head_glow.emission_enabled = true; head_glow.emission = Color(1.0, 0.95, 0.78); head_glow.emission_energy_multiplier = 3.2

	var tail_glow := StandardMaterial3D.new()
	tail_glow.albedo_color = Color(1.0, 0.14, 0.10); tail_glow.emission_enabled = true; tail_glow.emission = Color(1.0, 0.12, 0.08); tail_glow.emission_energy_multiplier = 3.5

	var body_pivot := Node3D.new()
	body_pivot.name = "BodyPivot"
	root.add_child(body_pivot)

	var chassis_path := "res://assets/models/generated/f1_car/f1_chassis.glb"
	var wheel_path := "res://assets/models/generated/f1_car/f1_wheel.glb"
	var use_blender_f1 := ResourceLoader.exists(chassis_path) and ResourceLoader.exists(wheel_path)
	var steer_wheel: Node3D = null

	if use_blender_f1:
		var chassis_ps := load(chassis_path) as PackedScene
		var chassis_inst := chassis_ps.instantiate() if chassis_ps else null
		if chassis_inst:
			body_pivot.add_child(chassis_inst)
			# Override team livery, carbon, titanium & visor per car without mutating cached GLB surfaces
			var clean_paint := StandardMaterial3D.new()
			clean_paint.albedo_color = body_col.lightened(0.06)
			clean_paint.metallic = 0.56
			clean_paint.roughness = 0.14
			clean_paint.clearcoat_enabled = true
			clean_paint.clearcoat = 0.96
			clean_paint.clearcoat_roughness = 0.05
			var stack_c: Array[Node] = [chassis_inst]
			var aero_parts: Array[MeshInstance3D] = []
			while not stack_c.is_empty():
				var n: Node = stack_c.pop_back()
				if n is MeshInstance3D:
					var mi := n as MeshInstance3D
					if mi.mesh:
						for s: int in range(mi.mesh.get_surface_count()):
							var sm := mi.get_active_material(s)
							var mnm := sm.resource_name.to_lower() if sm else ""
							if "bodypaint" in mnm:
								mi.set_surface_override_material(s, clean_paint)
							elif "accentpaint" in mnm:
								mi.set_surface_override_material(s, accent_paint)
							elif "carbon" in mnm:
								mi.set_surface_override_material(s, carbon)
							elif "titanium" in mnm:
								mi.set_surface_override_material(s, titanium)
							elif "visor" in mnm:
								mi.set_surface_override_material(s, visor_mat)
							elif "rainlight" in mnm:
								mi.set_surface_override_material(s, tail_glow)
					aero_parts.append(mi)
				for ch in n.get_children():
					stack_c.append(ch)
			for mi in aero_parts:
				var tf_loc := mi.transform
				mi.owner = null
				if mi.get_parent():
					mi.get_parent().remove_child(mi)
				body_pivot.add_child(mi)
				mi.transform = tf_loc
			chassis_inst.free()
			steer_wheel = build_f1_wheel_and_hands(body_col, with_headlights)
			steer_wheel.name = "SteerWheelPivot"
			steer_wheel.position = Vector3(0.0, 0.52, -0.50)
			steer_wheel.rotation_degrees = Vector3(22.0, 0.0, 0.0)
			steer_wheel.scale = Vector3.ONE * 0.66
			body_pivot.add_child(steer_wheel)
		else:
			use_blender_f1 = false

	if not use_blender_f1:
		# Fallback procedural assembly if generated F1 GLB is absent
		var monocoque := _make_loft_hull_mesh([
			[-2.44, 0.24, 0.22, 0.30, 0.65],
			[-1.65, 0.46, 0.20, 0.48, 0.62],
			[-0.62, 0.68, 0.18, 0.64, 0.58],
			[0.36, 0.76, 0.18, 0.68, 0.56],
			[1.36, 0.52, 0.22, 0.74, 0.45],
			[2.16, 0.26, 0.28, 0.48, 0.52]
		])
		_add_f1_part(body_pivot, monocoque, paint, Vector3.ZERO)
		for sx: float in [-1.0, 1.0]:
			var sidepod := _make_loft_hull_mesh([
				[-0.25, 0.48, 0.20, 0.60, 0.75],
				[0.35, 0.54, 0.20, 0.62, 0.70],
				[1.05, 0.40, 0.22, 0.52, 0.60],
				[1.65, 0.18, 0.24, 0.40, 0.50]
			])
			_add_f1_part(body_pivot, sidepod, paint, Vector3(sx * 0.52, 0.0, 0.0))
		var helm_s := SphereMesh.new(); helm_s.radius = 0.17; helm_s.height = 0.32
		_add_f1_part(body_pivot, helm_s, helmet_mat, Vector3(0.0, 0.78, 0.08))
		steer_wheel = build_f1_wheel_and_hands(body_col)
		steer_wheel.name = "SteerWheelPivot"
		steer_wheel.position = Vector3(0.0, 0.78, -0.22)
		steer_wheel.rotation_degrees = Vector3(18.0, 0.0, 0.0)
		steer_wheel.scale = Vector3.ONE * 0.74
		body_pivot.add_child(steer_wheel)

	if with_headlights:
		for lx: float in [-0.55, 0.55]:
			var spot := SpotLight3D.new()
			spot.position = Vector3(lx, 0.34, -2.35)
			spot.light_color = Color(1.0, 0.96, 0.86)
			spot.light_energy = 4.6
			spot.spot_range = 64.0
			spot.spot_angle = 32.0
			spot.shadow_enabled = (lx < 0.0) and int(ConfigManager.graphics.get("shadows", 3)) >= 2
			spot.shadow_bias = 0.04
			body_pivot.add_child(spot)

	# 8. True Staggered Open-Wheel F1 Tires (Pure +X Axle Spin Pivot + Sculpted Concave Y-Spoke Rims!)
	var wheel_specs := [
		{"pos": Vector3(-1.02, 0.36, -1.54), "rad": 0.36, "w": 0.34, "side": -1.0},
		{"pos": Vector3(1.02, 0.36, -1.54), "rad": 0.36, "w": 0.34, "side": 1.0},
		{"pos": Vector3(-1.04, 0.39, 1.46), "rad": 0.39, "w": 0.44, "side": -1.0},
		{"pos": Vector3(1.04, 0.39, 1.46), "rad": 0.39, "w": 0.44, "side": 1.0}
	]
	var wheel_ps := (load(wheel_path) as PackedScene) if use_blender_f1 else null
	var wheel_pivots: Array[Node3D] = []
	var wheel_spins: Array[Node3D] = []
	for ws in wheel_specs:
		var wpiv := Node3D.new()
		wpiv.position = ws["pos"]
		root.add_child(wpiv)

		var spin_piv := Node3D.new()
		wpiv.add_child(spin_piv)

		var rad := float(ws["rad"])
		var wid := float(ws["w"])
		var side := float(ws["side"])

		if wheel_ps:
			var w_inst := wheel_ps.instantiate()
			w_inst.scale = Vector3(wid / 0.38, rad / 0.38, rad / 0.38)
			if side < 0.0:
				w_inst.rotation.y = PI
			spin_piv.add_child(w_inst)
		else:
			var wm := CylinderMesh.new(); wm.top_radius = rad; wm.bottom_radius = rad; wm.height = wid; wm.radial_segments = 24
			_add_f1_part(spin_piv, wm, tire_mat, Vector3.ZERO, Vector3(0.0, 0.0, 90.0))
			var rim := CylinderMesh.new(); rim.top_radius = rad * 0.60; rim.bottom_radius = rad * 0.60; rim.height = wid + 0.015; rim.radial_segments = 16
			_add_f1_part(spin_piv, rim, carbon, Vector3.ZERO, Vector3(0.0, 0.0, 90.0))

		wheel_pivots.append(wpiv)
		wheel_spins.append(spin_piv)

	if not with_headlights:
		var stk_v: Array[Node] = [root]
		while not stk_v.is_empty():
			var vn: Node = stk_v.pop_back()
			if vn is MeshInstance3D:
				(vn as MeshInstance3D).visibility_range_end = 260.0
			for vc in vn.get_children():
				stk_v.append(vc)
	root.set_meta("body_pivot", body_pivot)
	root.set_meta("wheel_pivots", wheel_pivots)
	root.set_meta("wheels", wheel_spins)
	root.set_meta("steer_wheel", steer_wheel)
	return root


static func build_f1_wheel_and_hands(accent_col: Color = Color(0.14, 0.48, 0.96), with_hands: bool = true) -> Node3D:
	var rig_script := preload("res://scripts/player/player_body_rig.gd")
	var piv := Node3D.new()
	var tex := _get_f1_textures()
	var carb := StandardMaterial3D.new()
	carb.albedo_texture = tex["carbon_alb"]
	carb.normal_enabled = true
	carb.normal_texture = tex["carbon_nor"]
	carb.roughness_texture = tex["carbon_rgh"]
	carb.roughness = 0.85; carb.metallic = 0.35
	carb.uv1_scale = Vector3(4.0, 4.0, 1.0)
	var rim_m := BoxMesh.new(); rim_m.size = Vector3(0.28, 0.15, 0.032)
	_add_f1_part(piv, rim_m, carb, Vector3.ZERO)
	var disp_mat := StandardMaterial3D.new()
	disp_mat.albedo_color = Color(0.16, 0.88, 0.54)
	disp_mat.emission_enabled = true; disp_mat.emission = Color(0.18, 0.94, 0.56); disp_mat.emission_energy_multiplier = 2.1
	var disp_m := BoxMesh.new(); disp_m.size = Vector3(0.11, 0.055, 0.036)
	_add_f1_part(piv, disp_m, disp_mat, Vector3(0.0, 0.015, 0.002))
	if not with_hands:
		return piv
	var glove_mat := PbrMat.make("leather_fine", accent_col.darkened(0.18), Vector3(2.0, 2.0, 1.0), 0.56, 0.0)
	var cuff_mat := StandardMaterial3D.new()
	cuff_mat.albedo_color = Color(0.12, 0.14, 0.18); cuff_mat.roughness = 0.65
	for side: float in [-1.0, 1.0]:
		var hd: Dictionary = rig_script.create_hand_node(side > 0.0, glove_mat, cuff_mat)
		var hn := hd["root"] as Node3D
		hn.position = Vector3(side * 0.145, 0.0, 0.045)
		hn.rotation = Vector3(-0.35, -side * 0.32, side * 1.38)
		hn.scale = Vector3.ONE * 0.92
		piv.add_child(hn)
	return piv


func _spawn_ai_rivals() -> void:
	var specs := [
		{"name": "Червоний", "col": Color(0.92, 0.16, 0.14), "s_ratio": 0.14, "lat": -2.6, "spd": 48.8},
		{"name": "Бірюзовий", "col": Color(0.14, 0.86, 0.74), "s_ratio": 0.36, "lat": 2.6, "spd": 50.4},
		{"name": "Золотий", "col": Color(0.96, 0.78, 0.16), "s_ratio": 0.58, "lat": -2.6, "spd": 47.6},
		{"name": "Смарагдовий", "col": Color(0.16, 0.82, 0.34), "s_ratio": 0.80, "lat": 2.6, "spd": 49.4}
	]
	for i: int in range(specs.size()):
		var car := build_sports_car_mesh(specs[i]["col"], false)
		car.name = "AIRivalCar_%d" % i
		add_child(car)
		rivals.append({
			"name": specs[i]["name"],
			"node": car,
			"s": float(specs[i]["s_ratio"]) * total_length,
			"progress_dist": float(specs[i]["s_ratio"]) * total_length,
			"lat": float(specs[i]["lat"]),
			"base_lat": float(specs[i]["lat"]),
			"cur_spd": float(specs[i]["spd"]),
			"top_spd": float(specs[i]["spd"]),
			"lap": 1,
			"finished": false,
			"finish_time": 0.0,
			"weave_phase": float(i) * 1.57,
			"lane_pref": -1.0 if (i % 2 == 0) else 1.0,
			"overtake_side": -1.0 if (i % 2 == 0) else 1.0,
			"avoid_lat": 0.0
		})


func prepare_race_start() -> void:
	if frames.is_empty():
		return
	var grid_back := [9.0, 9.0, 14.5, 14.5]
	var grid_lanes := [-2.7, 2.7, -2.7, 2.7]
	_race_mode = "countdown"
	player_progress_dist = -6.0
	_race_elapsed = 0.0
	for i: int in range(rivals.size()):
		var r: Dictionary = rivals[i]
		var back := float(grid_back[i % grid_back.size()])
		var lane := float(grid_lanes[i % grid_lanes.size()])
		r["s"] = fposmod(total_length - back, total_length)
		r["progress_dist"] = -back
		r["lat"] = lane
		r["base_lat"] = lane
		r["overtake_side"] = -1.0 if (i % 2 == 0) else 1.0
		r["avoid_lat"] = 0.0
		r["cur_spd"] = 0.0
		r["lap"] = 1
		r["finished"] = false
		r["finish_time"] = 0.0
		_sync_rival_transform(r, 0.0)


func set_race_mode(mode: String) -> void:
	_race_mode = mode
	if mode == "idle":
		for i: int in range(rivals.size()):
			var r: Dictionary = rivals[i]
			r["cur_spd"] = float(r["top_spd"])
			r["finished"] = false
			r["lap"] = 1


func _sync_rival_transform(r: Dictionary, delta: float) -> void:
	var rs := float(r["s"])
	var sp := sample_at_s(rs)
	if sp.is_empty():
		return
	var r_lat := float(r["lat"])
	var fwd: Vector3 = sp["fwd"]
	var right: Vector3 = sp["right"]
	var up: Vector3 = sp["up"]
	var pos := (sp["pos"] as Vector3) + right * r_lat
	var sp_r := sample_at_s(fposmod(rs - 1.45, total_length))
	var sp_f := sample_at_s(fposmod(rs + 1.45, total_length))
	if not sp_r.is_empty() and not sp_f.is_empty() and (sp_f["up"] as Vector3).dot(sp_r["up"] as Vector3) > 0.35:
		var p_r := (sp_r["pos"] as Vector3) + (sp_r["right"] as Vector3) * r_lat
		var p_f := (sp_f["pos"] as Vector3) + (sp_f["right"] as Vector3) * r_lat
		var chord := p_f - p_r
		if chord.length_squared() > 0.1:
			var fit_fwd := chord.normalized()
			var fit_right := fit_fwd.cross(up)
			if fit_right.length_squared() > 0.01:
				right = fit_right.normalized()
				fwd = fit_fwd
				up = right.cross(fwd).normalized()
		var sag_lift := maxf(0.0, (((p_r + p_f) * 0.5) - pos).dot(up))
		pos += up * (0.04 + sag_lift)
	else:
		pos += up * 0.04
	var car: Node3D = r["node"]
	car.global_transform = Transform3D(Basis(right, up, -fwd), pos)
	if delta > 0.0:
		var wheels: Array = car.get_meta("wheels", [])
		var spd := float(r["cur_spd"])
		for w: Node3D in wheels:
			w.rotate_x(-spd * delta * 1.9)


func set_player_driving(active: bool) -> void:
	player_driving = active
	if pit_parked_car:
		pit_parked_car.visible = not active
	if not active:
		set_race_mode("idle")
		set_traffic_light("off")


func _apply_shadow_settings() -> void:
	var shadow_tier := int(ConfigManager.graphics.get("shadows", 3))
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow_tier >= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_instance_valid(_road_mesh_inst):
		_road_mesh_inst.cast_shadow = mode
	if is_instance_valid(_rail_mesh_inst):
		# Thin guard rails double 4-cascade shadow pass cost with negligible visible ground shadow.
		_rail_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_instance_valid(_pillar_mm):
		_pillar_mm.cast_shadow = mode
	if is_instance_valid(_cap_mm):
		_cap_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_instance_valid(_gantry_light):
		_gantry_light.shadow_enabled = shadow_tier >= 3
	for r in rivals:
		var c: Node3D = r.get("node")
		if is_instance_valid(c):
			for child in c.find_children("*", "MeshInstance3D", true, false):
				(child as MeshInstance3D).cast_shadow = mode


func sample_at_s(s_dist: float) -> Dictionary:
	if frames.is_empty() or total_length <= 0.1:
		return {}
	var ws := fposmod(s_dist, total_length)
	var lo := 0
	var hi := frames.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) >> 1
		if float(frames[mid]["s"]) <= ws:
			lo = mid
		else:
			hi = mid - 1
	var next_i := (lo + 1) % frames.size()
	var f0: Dictionary = frames[lo]
	var f1: Dictionary = frames[next_i]
	var s0 := float(f0["s"])
	var s1 := float(f1["s"]) if next_i > 0 else total_length
	var t := clampf((ws - s0) / maxf(s1 - s0, 0.01), 0.0, 1.0)
	var p := (f0["pos"] as Vector3).lerp(f1["pos"] as Vector3, t)
	var fwd := (f0["fwd"] as Vector3).lerp(f1["fwd"] as Vector3, t).normalized()
	var up := (f0["up"] as Vector3).lerp(f1["up"] as Vector3, t).normalized()
	var right := fwd.cross(up).normalized()
	up = right.cross(fwd).normalized()
	return {
		"idx": lo,
		"s": ws,
		"pos": p,
		"fwd": fwd,
		"right": right,
		"up": up,
		"bank_deg": lerpf(float(f0["bank_deg"]), float(f1["bank_deg"]), t),
		"width": lerpf(float(f0["width"]), float(f1["width"]), t),
		"is_gap": bool(f0["is_gap"]),
		"is_boost": bool(f0["is_boost"]),
		"is_crest_boost": bool(f0["is_crest_boost"]),
		"is_loop": bool(f0["is_loop"]),
		"loop_u": lerpf(float(f0["loop_u"]), float(f1["loop_u"]), t)
	}


func find_closest_frame(world_pos: Vector3, hint_idx: int = -1, allow_global: bool = true) -> Dictionary:
	var best_i := 0
	var best_d2 := 1e12
	var n := frames.size()
	if hint_idx >= 0 and hint_idx < n:
		var win_min := -12 if allow_global else -3
		var win_max := 16 if allow_global else 58
		for off: int in range(win_min, win_max):
			var idx := posmod(hint_idx + off, n)
			var d2 := world_pos.distance_squared_to(frames[idx]["pos"] as Vector3)
			if d2 < best_d2:
				best_d2 = d2; best_i = idx
		if best_d2 < 180.0 or not allow_global:
			var f_h: Dictionary = frames[best_i].duplicate()
			f_h["idx"] = best_i
			return f_h
	for i: int in range(n):
		var d2 := world_pos.distance_squared_to(frames[i]["pos"] as Vector3)
		if d2 < best_d2:
			best_d2 = d2; best_i = i
	var res: Dictionary = frames[best_i].duplicate()
	res["idx"] = best_i
	return res


func get_pit_start_s() -> float:
	var f := find_closest_frame(PIT_POS)
	return float(f.get("s", 0.0))


func _physics_process(delta: float) -> void:
	if frames.is_empty():
		return
	if _race_mode == "countdown":
		for r in rivals:
			_sync_rival_transform(r, 0.0)
		return
	if _race_mode == "idle" and not player_driving:
		var cam := get_viewport().get_camera_3d() if get_viewport() else null
		if cam:
			var cp := cam.global_position
			var in_casino := cp.y >= 4.4 and cp.y <= 21.0 and absf(cp.x) < 23.0 and absf(cp.z) < 13.0
			if in_casino or Vector2(cp.x, cp.z).length_squared() > 90000.0:
				_idle_ai_accum += delta
				if _idle_ai_accum < 0.25:
					return
				delta = _idle_ai_accum
				_idle_ai_accum = 0.0
			else:
				_idle_ai_accum = 0.0

	if _race_mode == "racing":
		_race_elapsed += delta

	var snap: Array[Dictionary] = []
	for r_s: Dictionary in rivals:
		snap.append({
			"s": float(r_s["s"]),
			"lat": float(r_s["lat"]),
			"spd": float(r_s["cur_spd"])
		})

	for i: int in range(rivals.size()):
		var r: Dictionary = rivals[i]
		var my_s := float(snap[i]["s"])
		var my_lat := float(snap[i]["lat"])
		var sp_now := sample_at_s(my_s)
		var target_spd := float(r["top_spd"])
		if not sp_now.is_empty():
			if bool(sp_now["is_boost"]) or bool(sp_now["is_crest_boost"]):
				target_spd *= 1.24
			elif bool(sp_now["is_loop"]):
				target_spd = maxf(target_spd, 48.0)

		if _race_mode == "racing":
			if bool(r["finished"]):
				target_spd *= 0.65
			else:
				# Dynamic neck-and-neck slipstream catch-up + smooth DRS overtake surges
				var gap := player_progress_dist - float(r["progress_dist"])
				if gap > 5.0:
					target_spd += clampf((gap - 5.0) * 0.45, 0.0, 16.5)
				elif gap < -16.0:
					target_spd += clampf((gap + 16.0) * 0.34, -8.5, 0.0)
				var surge := sin(_race_elapsed * (0.48 + float(i) * 0.11) + float(i) * 1.7)
				if surge > 0.35 and absf(gap) < 35.0:
					target_spd += smoothstep(0.35, 0.85, surge) * 7.5
				target_spd = clampf(target_spd, 34.0, 68.0)

		# Smooth predictive lane selection using left/right clearance + hysteresis (no zero-crossing jitter)
		var half_w := (float(sp_now["width"]) * 0.5 - 1.25) if not sp_now.is_empty() else 3.4
		var steer_bias := 0.0
		var obstacles: Array[Dictionary] = []
		for j: int in range(snap.size()):
			if j != i:
				obstacles.append(snap[j])
		if player_driving:
			obstacles.append({"s": player_track_s, "lat": player_lat, "spd": player_speed})

		var closest_threat_ds := 999.0
		var left_clear := 99.0
		var right_clear := 99.0
		var threat_close := false
		for obs: Dictionary in obstacles:
			var ds_rel := wrapf(float(obs["s"]) - my_s, -total_length * 0.5, total_length * 0.5)
			var obs_lat := float(obs["lat"])
			var dlat := my_lat - obs_lat
			if ds_rel > -4.5 and ds_rel < 18.0:
				left_clear = minf(left_clear, absf(-half_w * 0.85 - obs_lat))
				right_clear = minf(right_clear, absf(half_w * 0.85 - obs_lat))
				if absf(dlat) < 2.65:
					threat_close = true
					closest_threat_ds = minf(closest_threat_ds, ds_rel)
					if ds_rel > 0.2 and ds_rel < 8.5 and absf(dlat) < 1.75:
						var blk_k := clampf(1.0 - (ds_rel - 4.8) / 3.7, 0.0, 1.0)
						target_spd = minf(target_spd, lerpf(target_spd, maxf(float(obs["spd"]) * 0.96, 22.0), blk_k))
		if threat_close:
			var cur_side := float(r.get("overtake_side", float(r.get("lane_pref", 1.0))))
			var bias_l := left_clear + (0.45 if cur_side < 0.0 else 0.0)
			var bias_r := right_clear + (0.45 if cur_side > 0.0 else 0.0)
			var side := -1.0 if bias_l > bias_r + 0.05 else (1.0 if bias_r > bias_l + 0.05 else cur_side)
			r["overtake_side"] = side
			var prox_w := clampf(1.0 - maxf(closest_threat_ds, 0.0) / 18.0, 0.0, 1.0)
			steer_bias = side * (1.8 + prox_w * 1.9)

		var next_avoid := lerpf(float(r.get("avoid_lat", 0.0)), clampf(steer_bias, -2.6, 2.6), clampf(delta * 3.2, 0.0, 1.0))
		r["avoid_lat"] = next_avoid

		var cur_spd := move_toward(float(r["cur_spd"]), target_spd, delta * 34.0)
		r["cur_spd"] = cur_spd

		var ds := cur_spd * delta
		r["s"] = fposmod(my_s + ds, total_length)
		if _race_mode == "racing":
			var prog := float(r["progress_dist"]) + ds
			r["progress_dist"] = prog
			r["lap"] = mini(LAPS_TOTAL, maxi(1, int(floor(maxf(prog, 0.0) / total_length)) + 1))
			if not bool(r["finished"]) and prog >= float(LAPS_TOTAL) * total_length:
				r["finished"] = true
				r["finish_time"] = _race_elapsed

		r["weave_phase"] = float(r["weave_phase"]) + delta * 0.42
		var target_lat := float(r["base_lat"]) + sin(float(r["weave_phase"])) * 0.55 + next_avoid
		r["lat"] = lerpf(my_lat, clampf(target_lat, -half_w, half_w), clampf(delta * 3.4, 0.0, 1.0))

	# Solid car-to-car separation between AI rivals (prevents overlap/ghosting)
	for _it: int in range(2):
		for i: int in range(rivals.size()):
			for j: int in range(i + 1, rivals.size()):
				var ri: Dictionary = rivals[i]
				var rj: Dictionary = rivals[j]
				var ds := wrapf(float(rj["s"]) - float(ri["s"]), -total_length * 0.5, total_length * 0.5)
				var dlat := float(rj["lat"]) - float(ri["lat"])
				if absf(ds) >= CAR_LEN_SEP or absf(dlat) >= CAR_LAT_SEP:
					continue
				var pen_s := CAR_LEN_SEP - absf(ds)
				var pen_lat := CAR_LAT_SEP - absf(dlat)
				if (pen_s / CAR_LEN_SEP) <= (pen_lat / CAR_LAT_SEP):
					var sgn_s := 1.0 if ds >= 0.0 else -1.0
					var shift_s := (pen_s * 0.5) * sgn_s
					ri["s"] = fposmod(float(ri["s"]) - shift_s, total_length)
					rj["s"] = fposmod(float(rj["s"]) + shift_s, total_length)
					if _race_mode == "racing":
						ri["progress_dist"] = float(ri["progress_dist"]) - shift_s
						rj["progress_dist"] = float(rj["progress_dist"]) + shift_s
					if sgn_s > 0.0 and float(ri["cur_spd"]) > float(rj["cur_spd"]):
						ri["cur_spd"] = float(rj["cur_spd"]) * 0.96
						rj["cur_spd"] = minf(float(rj["cur_spd"]) + 2.5, 68.0)
					elif sgn_s < 0.0 and float(rj["cur_spd"]) > float(ri["cur_spd"]):
						rj["cur_spd"] = float(ri["cur_spd"]) * 0.96
						ri["cur_spd"] = minf(float(ri["cur_spd"]) + 2.5, 68.0)
				else:
					var sgn_l := signf(dlat) if absf(dlat) >= 0.05 else (-1.0 if float(ri["lat"]) > 0.0 else 1.0)
					var push_l := minf(pen_lat * 0.5, 0.16) * sgn_l
					ri["lat"] = clampf(float(ri["lat"]) - push_l, -3.5, 3.5)
					rj["lat"] = clampf(float(rj["lat"]) + push_l, -3.5, 3.5)

	for r in rivals:
		_sync_rival_transform(r, delta)


func resolve_player_collisions(p_s: float, p_prog: float, p_lat: float, p_spd: float, half_w: float, cam_right: Vector3, cam_pos: Vector3) -> Dictionary:
	var s_out := p_s
	var prog_out := p_prog
	var lat_out := p_lat
	var spd_out := p_spd
	var hit_intensity := 0.0
	var hit_pan := 0.0
	for _it: int in range(2):
		for r: Dictionary in rivals:
			var r_s := float(r["s"])
			var r_lat := float(r["lat"])
			var ds := wrapf(r_s - s_out, -total_length * 0.5, total_length * 0.5)
			var dlat := lat_out - r_lat
			if absf(ds) >= CAR_LEN_SEP or absf(dlat) >= CAR_LAT_SEP:
				continue
			var pen_s := CAR_LEN_SEP - absf(ds)
			var pen_lat := CAR_LAT_SEP - absf(dlat)
			var r_node: Node3D = r["node"]
			var cur_pan := clampf((r_node.global_position - cam_pos).dot(cam_right) * 0.35, -1.0, 1.0) if is_instance_valid(r_node) else 0.0
			if (pen_s / CAR_LEN_SEP) <= (pen_lat / CAR_LAT_SEP):
				# Solid bumper-to-bumper separation along track + momentum exchange
				var sgn_s := 1.0 if ds >= 0.0 else -1.0
				var shift_p := pen_s * 0.58 * sgn_s
				var shift_r := pen_s * 0.42 * sgn_s
				s_out = fposmod(s_out - shift_p, total_length)
				prog_out -= shift_p
				r["s"] = fposmod(r_s + shift_r, total_length)
				if _race_mode == "racing":
					r["progress_dist"] = float(r["progress_dist"]) + shift_r
				var r_spd := float(r["cur_spd"])
				var rel_impact := absf(spd_out - r_spd)
				if sgn_s > 0.0 and spd_out > r_spd:
					spd_out = lerpf(spd_out, r_spd * 0.94, 0.72)
					r["cur_spd"] = minf(r_spd + minf(rel_impact * 0.28, 6.0), 68.0)
				elif sgn_s < 0.0 and r_spd > spd_out:
					spd_out = maxf(spd_out, lerpf(spd_out, r_spd * 0.98, 0.55))
					r["cur_spd"] = r_spd * 0.94
				hit_intensity = maxf(hit_intensity, clampf(0.25 + rel_impact * 0.035, 0.25, 1.0))
				hit_pan = cur_pan
			else:
				var sgn_l := signf(dlat) if absf(dlat) >= 0.08 else (-1.0 if r_lat >= 0.0 else 1.0)
				var push_tot := minf(pen_lat, 0.36)
				var new_p := clampf(lat_out + push_tot * 0.5 * sgn_l, -half_w, half_w)
				var used_p := absf(new_p - lat_out)
				var rem_r := push_tot - used_p
				lat_out = new_p
				r["lat"] = clampf(r_lat - rem_r * sgn_l, -half_w, half_w)
				spd_out *= 0.992
				hit_intensity = maxf(hit_intensity, clampf(0.20 + pen_lat * 0.25, 0.20, 0.75))
				hit_pan = cur_pan
			_sync_rival_transform(r, 0.0)
	return {"s": s_out, "progress": prog_out, "lat": lat_out, "speed": spd_out, "hit_intensity": hit_intensity, "hit_pan": hit_pan}


func get_rivals_audio_info(cam_pos: Vector3, cam_right: Vector3, player_vel: Vector3, max_dist: float = 85.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in rivals:
		var r_node: Node3D = r.get("node")
		if not is_instance_valid(r_node):
			continue
		var r_pos := r_node.global_position
		var to_r := r_pos - cam_pos
		var d := to_r.length()
		if d > max_dist:
			continue
		var gain := clampf(1.0 / (1.0 + pow(d / 16.0, 2.0)) - 0.02, 0.0, 1.0)
		var pan := clampf(to_r.dot(cam_right) / maxf(d, 2.0), -1.0, 1.0)
		var r_fwd := -r_node.global_transform.basis.z
		var r_vel := r_fwd * float(r.get("cur_spd", 0.0))
		var rel_spd := (r_vel - player_vel).dot(to_r / maxf(d, 0.1))
		out.append({"gain": gain, "pan": pan, "speed": float(r.get("cur_spd", 0.0)), "rel_speed": rel_spd})
	return out


func get_track_clearance_pos(cand_pos: Vector3, near_idx: int = -1, min_height: float = 0.85) -> Vector3:
	if frames.is_empty():
		return cand_pos
	var out := cand_pos
	var f_near := find_closest_frame(out, near_idx)
	if not f_near.is_empty():
		var f_pos: Vector3 = f_near["pos"]
		var f_up: Vector3 = f_near["up"]
		var f_right: Vector3 = f_near["right"]
		var f_fwd: Vector3 = f_near["fwd"]
		var delta_v := out - f_pos
		var lat_proj := absf(delta_v.dot(f_right))
		var fwd_proj := absf(delta_v.dot(f_fwd))
		var up_proj := delta_v.dot(f_up)
		if f_up.y > 0.25 and lat_proj <= float(f_near["width"]) * 0.65 and fwd_proj <= 4.5 and up_proj > -2.4 and up_proj < min_height:
			out += f_up * (min_height - up_proj)
	if terrain_height_fn.is_valid():
		var th := float(terrain_height_fn.call(out.x, out.z))
		if out.y < th + 0.85:
			out.y = th + 0.85
	return out


func get_save_state() -> Dictionary:
	var r_list: Array = []
	for r in rivals:
		r_list.append({
			"s": float(r["s"]),
			"progress_dist": float(r["progress_dist"]),
			"lat": float(r["lat"]),
			"base_lat": float(r["base_lat"]),
			"cur_spd": float(r["cur_spd"]),
			"lap": int(r["lap"]),
			"finished": bool(r["finished"]),
			"finish_time": float(r["finish_time"]),
			"weave_phase": float(r["weave_phase"]),
			"avoid_lat": float(r.get("avoid_lat", 0.0)),
			"overtake_side": float(r.get("overtake_side", 1.0))
		})
	return {
		"race_mode": _race_mode,
		"player_progress_dist": player_progress_dist,
		"race_elapsed": _race_elapsed,
		"rivals": r_list
	}


func apply_save_state(st: Dictionary) -> void:
	_race_mode = str(st.get("race_mode", "idle"))
	player_progress_dist = float(st.get("player_progress_dist", 0.0))
	_race_elapsed = float(st.get("race_elapsed", 0.0))
	var r_list: Array = st.get("rivals", []) as Array
	for i: int in range(mini(rivals.size(), r_list.size())):
		var r: Dictionary = rivals[i]
		var sv: Dictionary = r_list[i] as Dictionary
		r["s"] = float(sv.get("s", r["s"]))
		r["progress_dist"] = float(sv.get("progress_dist", r["progress_dist"]))
		r["lat"] = float(sv.get("lat", r["lat"]))
		r["base_lat"] = float(sv.get("base_lat", r["base_lat"]))
		r["cur_spd"] = float(sv.get("cur_spd", r["cur_spd"]))
		r["lap"] = int(sv.get("lap", r["lap"]))
		r["finished"] = bool(sv.get("finished", false))
		r["finish_time"] = float(sv.get("finish_time", 0.0))
		r["weave_phase"] = float(sv.get("weave_phase", r["weave_phase"]))
		r["avoid_lat"] = float(sv.get("avoid_lat", 0.0))
		r["overtake_side"] = float(sv.get("overtake_side", 1.0))
		_sync_rival_transform(r, 0.0)
		var r_node: Node3D = r.get("node") as Node3D
		if is_instance_valid(r_node):
			r_node.reset_physics_interpolation()


func reset_state() -> void:
	_race_mode = "idle"
	player_progress_dist = 0.0
	_race_elapsed = 0.0
	var init_s_ratios := [0.14, 0.36, 0.58, 0.80]
	var init_lats := [-2.6, 2.6, -2.6, 2.6]
	for i: int in range(rivals.size()):
		var r: Dictionary = rivals[i]
		var sr := float(init_s_ratios[i % init_s_ratios.size()])
		r["s"] = sr * total_length
		r["progress_dist"] = sr * total_length
		r["lat"] = float(init_lats[i % init_lats.size()])
		r["base_lat"] = float(init_lats[i % init_lats.size()])
		r["cur_spd"] = float(r["top_spd"])
		r["lap"] = 1
		r["finished"] = false
		r["finish_time"] = 0.0
		r["weave_phase"] = float(i) * 1.57
		r["avoid_lat"] = 0.0
		r["overtake_side"] = -1.0 if (i % 2 == 0) else 1.0
		_sync_rival_transform(r, 0.0)
		var r_node: Node3D = r.get("node") as Node3D
		if is_instance_valid(r_node):
			r_node.reset_physics_interpolation()
