class_name DesertMath
extends RefCounted

## Single source of truth for deterministic desert geometry, 8-hub sector partitioning,
## 4 valley pass corridors (clearing race_track.gd), water levels, and biome masks.

const OCEAN_Y := 0.25
const OCEAN_INNER_R := 1720.0
const OCEAN_OUTER_R := 48000.0
const VALLEY_HALF := 256.0
const VALLEY_WATER_Y := 1.6
const HUB_RING_SPLIT_R := 1180.0
const OUTER_HORIZON_R := 3400.0
const OASIS_CENTER := Vector2(1180.0, 1180.0)
const OASIS_WATER_Y := 2.4
const OASIS_LAG_R := 96.0
const CRATER_CENTER := Vector2(-790.0, 0.0)
const CRATER_ANOMALY_R := 152.0
const ATOLL_CENTER := Vector2(1840.0, 1620.0)
const ATOLL_Y := 3.2
const SALT_CENTER := Vector2(0.0, 860.0)
const SALT_HALF := Vector2(410.0, 130.0)
const SALT_Y := 11.5

const HUB_IDS: Array[String] = ["s", "e", "n", "w", "se", "sw", "ne", "nw"]

# Exact hub definitions: angle in radians using atan2(z, x) (+X=0, +Z=+PI/2, -Z=-PI/2, -X=+-PI)
const HUB_SPECS: Dictionary = {
	"s": {
		"id": "s", "inner": true, "ang0": PI * 0.25, "ang1": PI * 0.75, "idx": 0,
		"name_key": "hub_s_name", "name_fb": "Дюна-Дром і Білий Солончак",
		"beacon": Vector3(35.0, 14.0, 520.0), "focus": Vector2(15.0, 700.0),
		"accent": Color(1.0, 0.52, 0.16), "seal": "seal_speed", "quest": "desert_s", "reward": 450,
		"has_reflection_probe": false, "title_pos": Vector3(35.0, 14.0, 520.0),
		"geoglyph_pos": Vector3(260.0, 14.0, 420.0), "geoglyph_sym": "⚡"
	},
	"e": {
		"id": "e", "inner": true, "ang0": -PI * 0.25, "ang1": PI * 0.25, "idx": 1,
		"name_key": "hub_e_name", "name_fb": "Некрополь і Піраміда Фортуни",
		"beacon": Vector3(540.0, 19.0, 20.0), "focus": Vector2(720.0, 0.0),
		"accent": Color(0.98, 0.80, 0.22), "seal": "seal_sun", "quest": "desert_e", "reward": 550,
		"has_reflection_probe": false, "title_pos": Vector3(540.0, 19.0, 20.0),
		"geoglyph_pos": Vector3(440.0, 16.0, -85.0), "geoglyph_sym": "☀"
	},
	"n": {
		"id": "n", "inner": true, "ang0": -PI * 0.75, "ang1": -PI * 0.25, "idx": 2,
		"name_key": "hub_n_name", "name_fb": "Каньйон Червоних Мес",
		"beacon": Vector3(-30.0, 18.5, -540.0), "focus": Vector2(0.0, -730.0),
		"accent": Color(0.92, 0.34, 0.20), "seal": "seal_earth", "quest": "desert_n", "reward": 500,
		"has_reflection_probe": false, "title_pos": Vector3(-30.0, 18.5, -540.0),
		"geoglyph_pos": Vector3(-165.0, 18.0, -455.0), "geoglyph_sym": "▲"
	},
	"w": {
		"id": "w", "inner": true, "ang0": PI * 0.75, "ang1": PI * 1.25, "idx": 3,
		"name_key": "hub_w_name", "name_fb": "Кратер НЛО «Зона-777»",
		"beacon": Vector3(-510.0, 22.0, 45.0), "focus": Vector2(-790.0, 0.0),
		"accent": Color(0.24, 0.96, 0.56), "seal": "seal_gravity", "quest": "desert_w", "reward": 550,
		"has_reflection_probe": false, "title_pos": Vector3(-510.0, 22.0, 45.0),
		"geoglyph_pos": Vector3(-430.0, 16.0, -110.0), "geoglyph_sym": "◎"
	},
	"se": {
		"id": "se", "inner": false, "ang0": 0.0, "ang1": PI * 0.5, "idx": 4,
		"name_key": "hub_se_name", "name_fb": "Оаза «Тропічний Міраж»",
		"beacon": Vector3(1105.0, 6.2, 1085.0), "focus": Vector2(1380.0, 1340.0),
		"accent": Color(0.18, 0.86, 0.96), "seal": "seal_tide", "quest": "desert_se", "reward": 500,
		"has_reflection_probe": true, "title_pos": Vector3(1105.0, 6.2, 1085.0),
		"geoglyph_pos": Vector3(995.0, 16.0, 995.0), "geoglyph_sym": "⚓"
	},
	"sw": {
		"id": "sw", "inner": false, "ang0": PI * 0.5, "ang1": PI, "idx": 5,
		"name_key": "hub_sw_name", "name_fb": "Бухта Корсарів і Кораблі",
		"beacon": Vector3(-1210.0, 24.0, 1210.0), "focus": Vector2(-1380.0, 1380.0),
		"accent": Color(0.95, 0.66, 0.24), "seal": "seal_storm", "quest": "desert_sw", "reward": 550,
		"has_reflection_probe": false, "title_pos": Vector3(-1210.0, 24.0, 1210.0),
		"geoglyph_pos": Vector3(-1060.0, 18.0, 1080.0), "geoglyph_sym": "☠"
	},
	"ne": {
		"id": "ne", "inner": false, "ang0": -PI * 0.5, "ang1": 0.0, "idx": 6,
		"name_key": "hub_ne_name", "name_fb": "Хребет Вітрів і Планер-Парк",
		"beacon": Vector3(1176.0, 54.0, -1144.0), "focus": Vector2(1420.0, -1400.0),
		"accent": Color(0.76, 0.92, 1.0), "seal": "seal_wind", "quest": "desert_ne", "reward": 500,
		"has_reflection_probe": false, "title_pos": Vector3(1160.0, 54.0, -1160.0),
		"geoglyph_pos": Vector3(1010.0, 22.0, -960.0), "geoglyph_sym": "≈"
	},
	"nw": {
		"id": "nw", "inner": false, "ang0": PI, "ang1": PI * 1.5, "idx": 7,
		"name_key": "hub_nw_name", "name_fb": "Скляна Пустеля й Лабіринт",
		"beacon": Vector3(-1150.0, 21.0, -1150.0), "focus": Vector2(-1380.0, -1380.0),
		"accent": Color(0.78, 0.44, 1.0), "seal": "seal_mirage", "quest": "desert_nw", "reward": 600,
		"has_reflection_probe": true, "title_pos": Vector3(-1150.0, 21.0, -1150.0),
		"geoglyph_pos": Vector3(-1000.0, 16.0, -980.0), "geoglyph_sym": "◈"
	}
}

# 4 safe Valley exits passing cleanly beneath elevated sections of race_track.gd
const PASSES: Array[Dictionary] = [
	{"id": "n", "axis": "z", "coord": -24.0, "start": -186.0, "end": -275.0, "half_w": 11.5, "y_in": 10.2, "y_out": 14.0, "spawn": Vector3(-24.0, 10.6, -182.0), "yaw": 0.0, "hub": "n"},
	{"id": "e", "axis": "x", "coord": 20.0, "start": 182.0, "end": 275.0, "half_w": 11.5, "y_in": 11.8, "y_out": 16.5, "spawn": Vector3(178.0, 12.2, 20.0), "yaw": -PI * 0.5, "hub": "e"},
	{"id": "s", "axis": "z", "coord": 42.0, "start": 175.0, "end": 275.0, "half_w": 12.5, "y_in": 8.8, "y_out": 13.5, "spawn": Vector3(42.0, 9.2, 168.0), "yaw": PI, "hub": "s"},
	{"id": "w", "axis": "x", "coord": 56.0, "start": -182.0, "end": -275.0, "half_w": 11.5, "y_in": 11.2, "y_out": 15.5, "spawn": Vector3(-178.0, 11.6, 56.0), "yaw": PI * 0.5, "hub": "w"},
]

static var _n_basin: FastNoiseLite
static var _n_mesa: FastNoiseLite
static var _valley_edge_fn: Callable = Callable()


static func init_noises() -> void:
	if _n_basin != null:
		return
	_n_basin = FastNoiseLite.new()
	_n_basin.seed = 91827
	_n_basin.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_basin.frequency = 0.0032
	_n_basin.fractal_octaves = 3

	_n_mesa = FastNoiseLite.new()
	_n_mesa.seed = 44719
	_n_mesa.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_mesa.frequency = 0.0022
	_n_mesa.fractal_octaves = 2


static func bind_valley_edge_fn(fn: Callable) -> void:
	_valley_edge_fn = fn


static func is_in_valley_box(x: float, z: float) -> bool:
	return absf(x) < VALLEY_HALF and absf(z) < VALLEY_HALF


static func coast_radius(dir: Vector2) -> float:
	var ang := atan2(dir.y, dir.x)
	return 2260.0 + sin(ang * 3.0 + 0.65) * 195.0 + cos(ang * 5.0 - 1.1) * 115.0 + sin(ang * 7.0 + 2.2) * 58.0


static func get_water_level_at(x: float, z: float) -> float:
	if is_in_valley_box(x, z):
		return VALLEY_WATER_Y
	if Vector2(x - OASIS_CENTER.x, z - OASIS_CENTER.y).length() < OASIS_LAG_R + 18.0:
		return OASIS_WATER_Y
	return OCEAN_Y


static func is_in_crater_anomaly(p: Vector3) -> bool:
	var d := Vector2(p.x - CRATER_CENTER.x, p.z - CRATER_CENTER.y).length()
	return d < CRATER_ANOMALY_R and p.y >= 6.0 and p.y < 140.0


static func is_on_salt_flat(x: float, z: float) -> bool:
	return absf(x - SALT_CENTER.x) <= SALT_HALF.x and absf(z - SALT_CENTER.y) <= SALT_HALF.y


static func hub_id_at(x: float, z: float) -> String:
	var r := Vector2(x, z).length()
	var ang := fposmod(atan2(z, x), TAU)
	if r < HUB_RING_SPLIT_R:
		if ang >= PI * 0.25 and ang < PI * 0.75: return "s"
		if ang >= PI * 0.75 and ang < PI * 1.25: return "w"
		if ang >= PI * 1.25 and ang < PI * 1.75: return "n"
		return "e"
	if ang < PI * 0.5: return "se"
	if ang < PI: return "sw"
	if ang < PI * 1.5: return "nw"
	return "ne"


static func _smoothstep(e0: float, e1: float, v: float) -> float:
	var t := clampf((v - e0) / maxf(e1 - e0, 0.0001), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _inv_smooth(e0: float, e1: float, v: float) -> float:
	return 1.0 - _smoothstep(e0, e1, v)


static func _pad_blend(x: float, z: float, cx: float, cz: float, inner_r: float, outer_r: float) -> float:
	return _inv_smooth(inner_r, outer_r, Vector2(x - cx, z - cz).length())


static func _box_blend(x: float, z: float, cx: float, cz: float, hx: float, hz: float, feather: float) -> float:
	var dx := maxf(absf(x - cx) - hx, 0.0)
	var dz := maxf(absf(z - cz) - hz, 0.0)
	return _inv_smooth(0.0, feather, sqrt(dx * dx + dz * dz))


static func pass_carve_sample(x: float, z: float) -> Vector2:
	# Returns Vector2(blend_weight 0..1, target_y) for carving the 4 Valley exits underneath race_track.gd
	var best_w := 0.0
	var best_y := 0.0
	for p: Dictionary in PASSES:
		var is_z := str(p["axis"]) == "z"
		var lat := absf((x if is_z else z) - float(p["coord"]))
		var half_w := float(p["half_w"])
		if lat > half_w + 18.0:
			continue
		var s_val := z if is_z else x
		var s_a := float(p["start"])
		var s_b := float(p["end"])
		var lo := minf(s_a, s_b)
		var hi := maxf(s_a, s_b)
		if s_val < lo - 24.0 or s_val > hi + 24.0:
			continue
		var along_u := clampf((s_val - s_a) / (s_b - s_a), 0.0, 1.0)
		var end_fade := _smoothstep(lo - 24.0, lo + 6.0, s_val) * (1.0 - _smoothstep(hi - 6.0, hi + 24.0, s_val))
		var lat_w := _inv_smooth(half_w, half_w + 18.0, lat)
		var w := lat_w * end_fade
		if w > best_w:
			best_w = w
			best_y = lerpf(float(p["y_in"]), float(p["y_out"]), along_u)
	return Vector2(best_w, best_y)


static func is_near_pass(x: float, z: float, extra: float = 4.0) -> bool:
	for p: Dictionary in PASSES:
		var is_z := str(p["axis"]) == "z"
		var lat := absf((x if is_z else z) - float(p["coord"]))
		if lat > float(p["half_w"]) + extra:
			continue
		var s_val := z if is_z else x
		var lo := minf(float(p["start"]), float(p["end"])) - 26.0
		var hi := maxf(float(p["start"]), float(p["end"])) + 26.0
		if s_val >= lo and s_val <= hi:
			return true
	return false


static func sample_desert_data(x: float, z: float, edge_h_override: float = NAN) -> Dictionary:
	init_noises()
	var ctr := Vector2(-0.5, -0.5)
	var rel := Vector2(x, z) - ctr
	var r := maxf(rel.length(), 0.001)
	var dir := rel / r
	var sq_inv := 1.0 / maxf(absf(dir.x), absf(dir.y))
	var r1 := 255.2 * sq_inv
	var d_past := maxf(r - r1, 0.0)
	var foot_w := exp(-d_past / 54.0)
	var dune_mask := _smoothstep(8.0, 95.0, d_past)

	var warp := _n_basin.get_noise_2d(x, z)
	var ph1 := x * 0.011 + z * 0.0068 + warp * 1.65
	var ridge1 := pow(maxf(0.0, 1.0 - absf(sin(ph1))), 1.28) * 16.0 + cos(ph1) * 1.8
	var ph2 := x * -0.0055 + z * 0.0135 - warp * 1.25
	var ridge2 := pow(maxf(0.0, 1.0 - absf(sin(ph2))), 1.35) * 8.0
	var erg := _n_basin.get_noise_2d(x * 0.42 + 120.0, z * 0.42 - 80.0) * 11.5

	var coast_r := coast_radius(dir)
	var mesa_band := _smoothstep(480.0, 780.0, r) * (1.0 - _smoothstep(coast_r - 780.0, coast_r - 400.0, r))
	var mesa_t := _smoothstep(0.18, 0.34, _n_mesa.get_noise_2d(x, z)) * mesa_band
	var dune_fade := 1.0 - _smoothstep(coast_r - 480.0, coast_r - 60.0, r)
	var h_inland := maxf(5.5, 13.0 + (erg * 0.60 + (ridge1 + ridge2) * dune_mask) * dune_fade + mesa_t * 36.0)
	var shore_t := _smoothstep(coast_r - 220.0, coast_r + 160.0, r)
	var h := lerpf(h_inland, -5.5, shore_t)

	var crest_t := clampf((ridge1 + ridge2) / 24.0, 0.0, 1.0)
	var col_sand := Color(0.84, 0.64, 0.42).lerp(Color(0.96, 0.78, 0.50), crest_t * dune_fade)
	var col := Color(0.62, 0.56, 0.46).lerp(col_sand, dune_mask)
	col = col.lerp(Color(0.76, 0.42, 0.26), mesa_t * 0.85)
	var basalt := 0.0
	var salt_glass := 0.0

	# --- Hub 1 (South): Dune-Drom Cafe pad + White Salt Flats ---
	var w_s_pad := _pad_blend(x, z, 35.0, 520.0, 56.0, 118.0)
	h = lerpf(h, 14.0, w_s_pad)
	var w_salt := _box_blend(x, z, SALT_CENTER.x, SALT_CENTER.y, SALT_HALF.x, SALT_HALF.y, 70.0)
	h = lerpf(h, SALT_Y, w_salt)
	salt_glass = maxf(salt_glass, w_salt)
	col = col.lerp(Color(0.95, 0.96, 1.0), w_salt * 0.72)

	# --- Hub 2 (East): Necropolis Colonnade, Pyramid Plaza & 3 Obelisks ---
	var w_e_beacon := _pad_blend(x, z, 540.0, 20.0, 48.0, 108.0)
	h = lerpf(h, 19.0, w_e_beacon)
	var w_pyr := _box_blend(x, z, 745.0, 0.0, 118.0, 118.0, 82.0)
	h = lerpf(h, 24.0, w_pyr)
	col = col.lerp(Color(0.96, 0.82, 0.54), maxf(w_pyr, w_e_beacon) * 0.60)
	for op: Vector2 in [Vector2(640.0, -145.0), Vector2(640.0, 145.0), Vector2(560.0, 0.0)]:
		var wo := _pad_blend(x, z, op.x, op.y, 24.0, 62.0)
		h = lerpf(h, 31.0 if absf(op.y) > 10.0 else 27.0, wo)

	# --- Hub 3 (North): Red Mesa Canyon, Ghost Town & Two High Mesas ---
	var w_n_town := _pad_blend(x, z, -30.0, -540.0, 58.0, 128.0)
	h = lerpf(h, 18.5, w_n_town)
	var w_n_terracotta := _pad_blend(x, z, 0.0, -700.0, 250.0, 460.0)
	col = col.lerp(Color(0.84, 0.44, 0.28), w_n_terracotta * 0.72)
	var w_mesa_w := _pad_blend(x, z, -135.0, -730.0, 56.0, 115.0)
	var w_mesa_e := _pad_blend(x, z, 135.0, -730.0, 64.0, 122.0)
	h = lerpf(h, 48.0, w_mesa_w)
	h = lerpf(h, 52.0, w_mesa_e)
	var w_gorge := _box_blend(x, z, 0.0, -730.0, 44.0, 105.0, 32.0)
	h = lerpf(h, 12.0, w_gorge * (1.0 - maxf(w_mesa_w, w_mesa_e)))
	var w_depot := _pad_blend(x, z, 145.0, -820.0, 32.0, 66.0)
	h = lerpf(h, 38.0, w_depot)

	# --- Hub 4 (West): Zone-777 UFO Crater ---
	var d_crater := Vector2(x - CRATER_CENTER.x, z - CRATER_CENTER.y).length()
	var w_c_bowl := _inv_smooth(82.0, 138.0, d_crater)
	var w_c_rim := exp(-pow((d_crater - 145.0) / 36.0, 2.0))
	h = lerpf(h, 10.5, w_c_bowl)
	h = lerpf(h, 32.0, w_c_rim * 0.92)
	var w_w_pad := _pad_blend(x, z, -510.0, 45.0, 44.0, 100.0)
	h = lerpf(h, 22.0, w_w_pad)
	var w_c_basalt := _inv_smooth(125.0, 225.0, d_crater)
	basalt = maxf(basalt, w_c_basalt)
	col = col.lerp(Color(0.62, 0.64, 0.60), w_c_basalt * 0.55)

	# --- Hub 5 (SE): Tropical Mirage Oasis & Beach Headland ---
	var d_oas := Vector2(x - OASIS_CENTER.x, z - OASIS_CENTER.y).length()
	var w_oas_ground := _inv_smooth(OASIS_LAG_R + 35.0, OASIS_LAG_R + 135.0, d_oas)
	h = lerpf(h, 5.2, w_oas_ground)
	var w_oas_basin := _inv_smooth(OASIS_LAG_R - 36.0, OASIS_LAG_R + 12.0, d_oas)
	h = lerpf(h, -0.8, w_oas_basin)
	col = col.lerp(Color(0.56, 0.72, 0.42), w_oas_ground * (1.0 - w_oas_basin) * 0.62)
	var w_lh := _pad_blend(x, z, 1630.0, 1420.0, 32.0, 88.0)
	h = lerpf(h, 8.0, w_lh)

	# --- Hub 6 (SW): Corsair Fort Headland & Shallow Wreck Bay ---
	var w_fort := _pad_blend(x, z, -1280.0, 1280.0, 46.0, 110.0)
	h = lerpf(h, 26.0, w_fort)
	var w_sw_beacon := _pad_blend(x, z, -1210.0, 1210.0, 28.0, 68.0)
	h = lerpf(h, 24.0, w_sw_beacon)

	# --- Hub 7 (NE): Wind Ridge Plateau ---
	var w_ne := _pad_blend(x, z, 1160.0, -1160.0, 68.0, 155.0)
	h = lerpf(h, 54.0, w_ne)

	# --- Hub 8 (NW): Glass Desert & Solar Observatory ---
	var w_nw_gate := _pad_blend(x, z, -1150.0, -1150.0, 46.0, 108.0)
	h = lerpf(h, 21.0, w_nw_gate)
	var w_nw_maze := _box_blend(x, z, -1380.0, -1380.0, 74.0, 74.0, 78.0)
	h = lerpf(h, 18.0, w_nw_maze)
	var w_nw_obs := _pad_blend(x, z, -1510.0, -1510.0, 48.0, 105.0)
	h = lerpf(h, 24.0, w_nw_obs)
	var w_glass := _pad_blend(x, z, -1380.0, -1380.0, 195.0, 390.0)
	salt_glass = maxf(salt_glass, w_glass * 0.85)
	col = col.lerp(Color(0.76, 0.72, 0.96), w_glass * 0.65)

	# --- 4 Bedouin Caravan Waystation flat terraces on Caravan Ring (r=610m diagonals) ---
	for wi in range(4):
		var wa := float(wi) * PI * 0.5 + PI * 0.25
		var w_camp := _pad_blend(x, z, cos(wa) * 610.0, sin(wa) * 610.0, 14.0, 42.0)
		h = lerpf(h, 16.0, w_camp)

	# --- 9th Secret Island: Golden Atoll in open ocean ---
	var w_atoll := _pad_blend(x, z, ATOLL_CENTER.x, ATOLL_CENTER.y, 40.0, 92.0)
	if w_atoll > 0.001:
		h = lerpf(h, ATOLL_Y, w_atoll)
		col = col.lerp(Color(0.96, 0.88, 0.68), w_atoll * 0.85)

	# Carve smooth approach ramps just outside the 4 Valley passes
	var ps := pass_carve_sample(x, z)
	if ps.x > 0.001:
		h = lerpf(h, ps.y, ps.x)

	# Beach sand & wet seabed near coast
	var beach_t := _smoothstep(coast_r - 260.0, coast_r - 20.0, r)
	col = col.lerp(Color(0.95, 0.87, 0.68), beach_t * 0.78 * (1.0 - w_atoll))
	var wet_t := _smoothstep(coast_r - 20.0, coast_r + 110.0, r)
	col = col.lerp(Color(0.64, 0.56, 0.42), wet_t * (1.0 - w_atoll))

	# Smooth join to Valley edge perimeter
	if foot_w > 0.001:
		var edge_h := edge_h_override
		if is_nan(edge_h):
			var ep := ctr + dir * r1
			edge_h = float(_valley_edge_fn.call(ep.x, ep.y)) - 0.16 if _valley_edge_fn.is_valid() else 12.0
		h = lerpf(h, edge_h, foot_w)

	# Subtle baked crevice AO from local dune troughs (0 ms runtime cost!)
	var ao := clampf(0.86 + (h - h_inland) * 0.004 + crest_t * 0.14, 0.74, 1.04)
	col = Color(col.r * ao, col.g * ao, col.b * ao, 1.0)
	return {"h": h, "col": col, "basalt": basalt, "salt_glass": salt_glass}


static func sample_desert_height(x: float, z: float, edge_h_override: float = NAN) -> float:
	return float(sample_desert_data(x, z, edge_h_override)["h"])


static func sample_desert_normal(x: float, z: float, step: float = 2.0) -> Vector3:
	var hx := sample_desert_height(x + step, z) - sample_desert_height(x - step, z)
	var hz := sample_desert_height(x, z + step) - sample_desert_height(x, z - step)
	return Vector3(-hx, 2.0 * step, -hz).normalized()
