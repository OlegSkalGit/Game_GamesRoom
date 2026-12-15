extends Node

signal graphics_changed
signal display_changed
signal language_changed

const _LATIN_FOLD_GROUPS := [
	["áàâäãåăắằẳẵặấầẩẫậąảạ", "a"],
	["çćč", "c"],
	["ďđ", "d"],
	["éèêëěėęẹẻẽềếểễệ", "e"],
	["ğ", "g"],
	["íìîïıįỉĩị", "i"],
	["ł", "l"],
	["ńñň", "n"],
	["óòôöõőơớờởỡợốồổỗộỏọ", "o"],
	["ŕř", "r"],
	["śšşș", "s"],
	["ťț", "t"],
	["úùûüůűưứừửữựủũụ", "u"],
	["ýÿỳỷỹỵ", "y"],
	["źżž", "z"]
]

const AA_NAMES: Array[String] = [
	"Вимкнено",
	"FXAA",
	"TAA",
	"MSAA 2x",
	"MSAA 4x",
	"MSAA 4x + TAA"
]

const SHADOW_NAMES: Array[String] = [
	"Вимкнено",
	"Низькі (1024)",
	"Середні (2048)",
	"Високі (4096)",
	"Ультра (6144)"
]

const TERRAIN_DETAIL_NAMES: Array[String] = [
	"Низька (5 LOD)",
	"Середня (Macro)",
	"Ультра (Dual-Scale)"
]

const GI_QUALITY_NAMES: Array[String] = [
	"Вимкнено",
	"Низька",
	"Висока",
	"Ультра"
]

const QUALITY_2_NAMES: Array[String] = [
	"Вимкнено",
	"Швидка",
	"Висока"
]

const LEGACY_GRAPHICS_KEYS: Array[String] = ["preset", "sdfgi", "ssao", "ssr", "glow"]

const WINDOW_MODE_NAMES: Array[String] = [
	"Віконний",
	"Повноекранний"
]

const VSYNC_NAMES: Array[String] = [
	"Вимкнено",
	"Увімкнено",
	"Адаптивний"
]

const WEATHER_MODE_NAMES: Array[String] = [
	"Авто",
	"Ясно (Сонячно)",
	"Хмарно",
	"Туман",
	"Дощ",
	"Гроза"
]

const TIME_MODE_NAMES: Array[String] = [
	"Авто",
	"Ранок (06:00)",
	"День (13:00)",
	"Захід (19:35)",
	"Ніч (23:30)"
]

const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
	Vector2i(3840, 2160)
]

var graphics: Dictionary = {
	"render_scale": 0.75,
	"antialiasing": 1,
	"shadows": 1,
	"view_distance": 0.65,
	"lod_detail": 0.55,
	"tree_density": 1.0,
	"foliage_density": 1.0,
	"terrain_detail": 0,
	"gi_quality": 0,
	"ssao_quality": 0,
	"ssil_quality": 0,
	"ssr_quality": 0,
	"volumetric_fog": 0,
	"glow_quality": 1,
	"god_rays": 1,
	"clouds_quality": 1,
	"weather_mode": 0,
	"day_time_mode": 0,
	"day_duration_min": 28.0
}

var display: Dictionary = {
	"width": 1920,
	"height": 1080,
	"window_mode": 0,
	"vsync": 1,
	"max_fps": 0,
	"show_fps": false,
	"language": "en"
}

var audio: Dictionary = {
	"master_volume": 0.8
}

var _ui_font: FontVariation
var _languages: Array[Dictionary] = []
var _strings: Dictionary = {}
var _fallback_strings: Dictionary = {}
var minigame_states: Dictionary = {}
var _test_config_path: String = ""
var _test_saves_dir: String = ""
const MAX_SAVE_SLOTS := 100
var _save_seq: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_ui_font()
	load_available_languages()
	load_config()
	set_language(str(display.get("language", "en")), false)
	apply_all()


func _exit_tree() -> void:
	var def_theme := ThemeDB.get_default_theme()
	if def_theme and def_theme.default_font == _ui_font:
		def_theme.default_font = null
	if _ui_font:
		_ui_font.fallbacks.clear()
		_ui_font.base_font = null
	_ui_font = null


func _init_ui_font() -> void:
	var fallbacks: Array[Font] = []
	for fname: String in [
		"Segoe UI", "Microsoft YaHei", "Yu Gothic UI", "Malgun Gothic",
		"Nirmala UI", "Leelawadee UI", "Arial", "Tahoma",
		"Noto Sans", "Noto Sans CJK SC", "Noto Sans Arabic", "Noto Sans Devanagari", "DejaVu Sans"
	]:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray([fname])
		fallbacks.append(sf)
	_ui_font = FontVariation.new()
	_ui_font.base_font = ThemeDB.fallback_font
	_ui_font.fallbacks = fallbacks
	var def_theme := ThemeDB.get_default_theme()
	if def_theme:
		def_theme.default_font = _ui_font


func get_ui_font() -> Font:
	return _ui_font if _ui_font else ThemeDB.fallback_font


func get_lang_dir() -> String:
	var res_dir := ProjectSettings.globalize_path("res://lang")
	if not OS.has_feature("standalone"):
		return res_dir
	var exe_dir := OS.get_executable_path().get_base_dir().path_join("lang")
	if DirAccess.dir_exists_absolute(exe_dir):
		return exe_dir
	return "res://lang"


static func _lang_sort_key(s: String) -> String:
	var low := s.to_lower()
	var out := ""
	for i in range(low.length()):
		var ch := low.substr(i, 1)
		var mapped := ch
		for grp in _LATIN_FOLD_GROUPS:
			if str(grp[0]).find(ch) >= 0:
				mapped = str(grp[1])
				break
		out += mapped
	return out + "|" + low


func load_available_languages() -> void:
	_languages.clear()
	_fallback_strings.clear()
	var lang_dir := get_lang_dir()
	var da := DirAccess.open(lang_dir)
	if da == null and lang_dir != "res://lang":
		lang_dir = "res://lang"
		da = DirAccess.open(lang_dir)
	if da == null:
		return
	da.list_dir_begin()
	while true:
		var fname := da.get_next()
		if fname == "":
			break
		if da.current_is_dir() or fname.begins_with(".") or not fname.to_lower().ends_with(".cfg"):
			continue
		var fpath := lang_dir.path_join(fname)
		var cfg := ConfigFile.new()
		if cfg.load(fpath) != OK:
			continue
		var code := str(cfg.get_value("meta", "code", fname.get_basename())).strip_edges().to_lower()
		var native_name := str(cfg.get_value("meta", "native_name", code)).strip_edges()
		if code == "" or native_name == "":
			continue
		if code == "en" and cfg.has_section("strings"):
			for k in cfg.get_section_keys("strings"):
				_fallback_strings[k] = str(cfg.get_value("strings", k, ""))
		_languages.append({
			"code": code,
			"name": native_name,
			"path": fpath,
			"sort_key": _lang_sort_key(native_name)
		})
	da.list_dir_end()
	_languages.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["sort_key"]).nocasecmp_to(str(b["sort_key"])) < 0
	)


func get_languages() -> Array[Dictionary]:
	return _languages


func get_current_language() -> String:
	return str(display.get("language", "en"))


func set_language(lang_code: String, save_to_cfg: bool = true) -> void:
	if _languages.is_empty():
		load_available_languages()
	var target := lang_code.strip_edges().to_lower()
	var picked: Dictionary = {}
	var en_fallback: Dictionary = {}
	for item in _languages:
		if str(item["code"]) == target:
			picked = item
			break
		if str(item["code"]) == "en":
			en_fallback = item
	if picked.is_empty():
		picked = en_fallback if not en_fallback.is_empty() else (_languages[0] if not _languages.is_empty() else {})
	_strings.clear()
	if not picked.is_empty():
		display["language"] = str(picked["code"])
		var cfg := ConfigFile.new()
		if cfg.load(str(picked["path"])) == OK and cfg.has_section("strings"):
			for k in cfg.get_section_keys("strings"):
				_strings[k] = str(cfg.get_value("strings", k, ""))
	else:
		display["language"] = "en"
	if save_to_cfg:
		save_config()
	language_changed.emit()


func t(key: String, default_text: String = "") -> String:
	if _strings.has(key):
		return str(_strings[key])
	if _fallback_strings.has(key):
		return str(_fallback_strings[key])
	return default_text if default_text != "" else key


func get_config_path() -> String:
	if _test_config_path != "":
		return _test_config_path
	var res_cfg := ProjectSettings.globalize_path("res://config.cfg")
	if not OS.has_feature("standalone"):
		return res_cfg
	var exe_cfg := OS.get_executable_path().get_base_dir().path_join("config.cfg")
	if FileAccess.file_exists(exe_cfg):
		return exe_cfg
	return "user://config.cfg"


func get_minigame_states_path() -> String:
	if _test_config_path != "":
		return _test_config_path.get_basename() + "_minigames.cfg"
	return get_config_path().get_base_dir().path_join("minigame_states.cfg")


func get_saves_dir() -> String:
	if _test_saves_dir != "":
		return _test_saves_dir
	return get_config_path().get_base_dir().path_join("saves")


func _ensure_saves_dir() -> void:
	var sdir := get_saves_dir()
	if not DirAccess.dir_exists_absolute(sdir):
		DirAccess.make_dir_recursive_absolute(sdir)
	var gdign := sdir.path_join(".gdignore")
	if not FileAccess.file_exists(gdign):
		var f := FileAccess.open(gdign, FileAccess.WRITE)
		if f != null:
			f.close()


func _legacy_save_path() -> String:
	return get_config_path().get_base_dir().path_join("savegame.cfg")


func get_save_path() -> String:
	var saves := list_saves()
	if not saves.is_empty():
		return str(saves[0]["path"])
	if FileAccess.file_exists(_legacy_save_path()):
		return _legacy_save_path()
	return get_saves_dir().path_join("save_latest.cfg")


func list_saves() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sdir := get_saves_dir()
	if DirAccess.dir_exists_absolute(sdir):
		var d := DirAccess.open(sdir)
		if d != null:
			d.list_dir_begin()
			var fname := d.get_next()
			while fname != "":
				if not d.current_is_dir() and fname.ends_with(".cfg"):
					var sid := fname.substr(0, fname.length() - 4)
					var fpath := sdir.path_join(fname)
					var cfg := ConfigFile.new()
					if cfg.load(fpath) == OK:
						var shot_name := str(cfg.get_value("meta", "shot", sid + ".png"))
						out.append({
							"id": sid,
							"path": fpath,
							"shot_path": sdir.path_join(shot_name),
							"saved_at": str(cfg.get_value("meta", "saved_at", "")),
							"unix_ms": int(cfg.get_value("meta", "unix_ms", 0)),
							"zone": str(cfg.get_value("meta", "zone", "zone_valley")),
							"chips": int(cfg.get_value("meta", "chips", 0)),
						})
				fname = d.get_next()
			d.list_dir_end()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ua := int(a["unix_ms"])
		var ub := int(b["unix_ms"])
		if ua != ub:
			return ua > ub
		return str(a["id"]) > str(b["id"])
	)
	return out


func has_save() -> bool:
	return (not list_saves().is_empty()) or FileAccess.file_exists(_legacy_save_path())


func get_save_timestamp() -> String:
	var saves := list_saves()
	if not saves.is_empty():
		return str(saves[0]["saved_at"])
	var cfg := ConfigFile.new()
	if cfg.load(_legacy_save_path()) != OK:
		return ""
	return str(cfg.get_value("meta", "saved_at", ""))


func delete_save(save_id: String) -> bool:
	var safe_id := save_id.get_file()
	if safe_id == "" or safe_id != save_id or safe_id.contains(".."):
		return false
	var sdir := get_saves_dir()
	var cfg_p := sdir.path_join(safe_id + ".cfg")
	var png_p := sdir.path_join(safe_id + ".png")
	var deleted := false
	if FileAccess.file_exists(cfg_p):
		DirAccess.remove_absolute(cfg_p)
		deleted = true
	if FileAccess.file_exists(png_p):
		DirAccess.remove_absolute(png_p)
	return deleted


func _prune_old_saves() -> void:
	var saves := list_saves()
	while saves.size() > MAX_SAVE_SLOTS:
		var oldest: Dictionary = saves.pop_back()
		delete_save(str(oldest["id"]))


func _write_save_screenshot(shot_path: String, screenshot: Image, zone_key: String) -> void:
	var img: Image = null
	if screenshot != null and not screenshot.is_empty():
		img = screenshot.duplicate()
		var sw := img.get_width()
		var sh := img.get_height()
		if sw > 480 or sh > 270:
			var sc := minf(480.0 / float(maxi(sw, 1)), 270.0 / float(maxi(sh, 1)))
			img.resize(maxi(int(round(float(sw) * sc)), 64), maxi(int(round(float(sh) * sc)), 36), Image.INTERPOLATE_BILINEAR)
	else:
		# Crisp tinted preview thumbnail fallback when headless or viewport texture unavailable
		var bg := Color(0.14, 0.24, 0.16)
		if zone_key == "zone_lava":
			bg = Color(0.42, 0.10, 0.04)
		elif zone_key == "zone_labyrinth":
			bg = Color(0.10, 0.12, 0.18)
		elif zone_key == "zone_casino":
			bg = Color(0.28, 0.20, 0.08)
		elif zone_key == "zone_sky":
			bg = Color(0.20, 0.38, 0.62)
		elif zone_key == "zone_race":
			bg = Color(0.22, 0.24, 0.28)
		img = Image.create(320, 180, false, Image.FORMAT_RGBA8)
		img.fill(bg)
	img.save_png(shot_path)


func save_game_state(data: Dictionary, screenshot: Image = null) -> int:
	_ensure_saves_dir()
	var sdir := get_saves_dir()
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	_save_seq = (_save_seq + 1) % 1000
	var save_id := "save_%013d_%03d" % [now_ms, _save_seq]
	var cfg_path := sdir.path_join(save_id + ".cfg")
	var shot_name := save_id + ".png"
	var meta_in: Dictionary = data.get("meta_info", {}) as Dictionary
	var zone_key := str(meta_in.get("zone", "zone_valley"))

	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", 2)
	cfg.set_value("meta", "id", save_id)
	cfg.set_value("meta", "saved_at", Time.get_datetime_string_from_system(false, true))
	cfg.set_value("meta", "unix_ms", now_ms)
	cfg.set_value("meta", "zone", zone_key)
	cfg.set_value("meta", "chips", int(meta_in.get("chips", 0)))
	cfg.set_value("meta", "shot", shot_name)
	for sec_name in data.keys():
		if str(sec_name) == "meta_info":
			continue
		var sec = data[sec_name]
		if sec is Dictionary:
			for k in (sec as Dictionary).keys():
				cfg.set_value(str(sec_name), str(k), sec[k])
	var err := cfg.save(cfg_path)
	if err == OK:
		_write_save_screenshot(sdir.path_join(shot_name), screenshot, zone_key)
		_prune_old_saves()
	return err


func load_game_state(save_id: String = "") -> Dictionary:
	var path := ""
	if save_id != "":
		var safe_id := save_id.get_file()
		if safe_id == "" or safe_id != save_id or safe_id.contains(".."):
			return {}
		path = get_saves_dir().path_join(safe_id + ".cfg")
	else:
		var saves := list_saves()
		if not saves.is_empty():
			path = str(saves[0]["path"])
		else:
			path = _legacy_save_path()
	if not FileAccess.file_exists(path):
		return {}
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return {}
	var out: Dictionary = {}
	for sec_name in cfg.get_sections():
		var sec_dict: Dictionary = {}
		for k in cfg.get_section_keys(sec_name):
			sec_dict[k] = cfg.get_value(sec_name, k)
		out[sec_name] = sec_dict
	return out


func load_config() -> void:
	var cfg := ConfigFile.new()
	var path := get_config_path()
	minigame_states.clear()
	if cfg.load(path) != OK:
		_clamp_graphics()
		save_config()
		_load_minigame_states_file()
		return
	for key in graphics.keys():
		if cfg.has_section_key("graphics", key):
			graphics[key] = cfg.get_value("graphics", key, graphics[key])
	_migrate_legacy_graphics(cfg)
	_clamp_graphics()
	for key in display.keys():
		if cfg.has_section_key("display", key):
			display[key] = cfg.get_value("display", key, display[key])
	for key in audio.keys():
		if cfg.has_section_key("audio", key):
			audio[key] = cfg.get_value("audio", key, audio[key])
	var has_dedicated := _load_minigame_states_file()
	if cfg.has_section("minigame_states"):
		if not has_dedicated:
			_read_minigame_states_section(cfg)
			save_minigame_states()
		# Strip legacy [minigame_states] out of config.cfg so settings stay clean & small
		save_config()


func _read_minigame_states_section(cfg: ConfigFile) -> void:
	if not cfg.has_section("minigame_states"):
		return
	for gid in cfg.get_section_keys("minigame_states"):
		var raw: Variant = cfg.get_value("minigame_states", gid, "")
		if raw is Dictionary:
			minigame_states[str(gid)] = (raw as Dictionary).duplicate(true)
		elif raw is String and raw != "":
			var decoded: Variant = str_to_var(raw as String)
			if decoded is Dictionary:
				minigame_states[str(gid)] = (decoded as Dictionary).duplicate(true)


func _load_minigame_states_file() -> bool:
	var mpath := get_minigame_states_path()
	if not FileAccess.file_exists(mpath):
		return false
	var mcfg := ConfigFile.new()
	if mcfg.load(mpath) != OK:
		return false
	_read_minigame_states_section(mcfg)
	return true


func save_minigame_states() -> void:
	var mpath := get_minigame_states_path()
	var mcfg := ConfigFile.new()
	for gid in minigame_states.keys():
		var st: Variant = minigame_states[gid]
		if st is Dictionary and not (st as Dictionary).is_empty():
			mcfg.set_value("minigame_states", str(gid), var_to_str(st))
	var err := mcfg.save(mpath)
	if err != OK and mpath != "user://minigame_states.cfg":
		mcfg.save("user://minigame_states.cfg")


func _migrate_legacy_graphics(cfg: ConfigFile) -> void:
	if cfg.has_section_key("graphics", "preset"):
		var old_p := clampi(int(cfg.get_value("graphics", "preset", 1)), 0, 5)
		if not cfg.has_section_key("graphics", "terrain_detail"):
			graphics["terrain_detail"] = 0 if old_p <= 1 else (1 if old_p == 2 else 2)
		if not cfg.has_section_key("graphics", "ssil_quality"):
			graphics["ssil_quality"] = 0 if old_p <= 2 else (1 if old_p == 3 else 2)
		if not cfg.has_section_key("graphics", "clouds_quality"):
			graphics["clouds_quality"] = 1 if old_p <= 2 else 2
		if not cfg.has_section_key("graphics", "lod_detail"):
			graphics["lod_detail"] = clampf(0.45 + float(old_p) * 0.14, 0.35, 1.30)
		if not cfg.has_section_key("graphics", "god_rays"):
			graphics["god_rays"] = 0 if old_p == 0 else (1 if old_p <= 2 else 2)
		if not cfg.has_section_key("graphics", "tree_density"):
			graphics["tree_density"] = 1.0
		if float(graphics.get("foliage_density", 1.0)) <= 0.36:
			graphics["foliage_density"] = 1.0
	if cfg.has_section_key("graphics", "sdfgi") and not cfg.has_section_key("graphics", "gi_quality"):
		graphics["gi_quality"] = 2 if bool(cfg.get_value("graphics", "sdfgi", false)) else 0
	if cfg.has_section_key("graphics", "ssao") and not cfg.has_section_key("graphics", "ssao_quality"):
		graphics["ssao_quality"] = 1 if bool(cfg.get_value("graphics", "ssao", false)) else 0
	if cfg.has_section_key("graphics", "ssr") and not cfg.has_section_key("graphics", "ssr_quality"):
		graphics["ssr_quality"] = 1 if bool(cfg.get_value("graphics", "ssr", false)) else 0
	if cfg.has_section_key("graphics", "glow") and not cfg.has_section_key("graphics", "glow_quality"):
		graphics["glow_quality"] = 1 if bool(cfg.get_value("graphics", "glow", false)) else 0
	var raw_fog = graphics.get("volumetric_fog", 0)
	if raw_fog is bool:
		graphics["volumetric_fog"] = 1 if raw_fog else 0


func _clamp_graphics() -> void:
	graphics["render_scale"] = clampf(float(graphics.get("render_scale", 0.75)), 0.50, 1.50)
	graphics["antialiasing"] = clampi(int(graphics.get("antialiasing", 1)), 0, AA_NAMES.size() - 1)
	graphics["shadows"] = clampi(int(graphics.get("shadows", 1)), 0, SHADOW_NAMES.size() - 1)
	graphics["view_distance"] = clampf(float(graphics.get("view_distance", 0.65)), 0.35, 1.50)
	graphics["lod_detail"] = clampf(float(graphics.get("lod_detail", 0.55)), 0.25, 1.50)
	graphics["tree_density"] = clampf(float(graphics.get("tree_density", 1.0)), 0.40, 1.60)
	graphics["foliage_density"] = clampf(float(graphics.get("foliage_density", 1.0)), 0.40, 1.60)
	graphics["terrain_detail"] = clampi(int(graphics.get("terrain_detail", 0)), 0, 2)
	graphics["gi_quality"] = clampi(int(graphics.get("gi_quality", 0)), 0, 3)
	graphics["ssao_quality"] = clampi(int(graphics.get("ssao_quality", 0)), 0, 2)
	graphics["ssil_quality"] = clampi(int(graphics.get("ssil_quality", 0)), 0, 2)
	graphics["ssr_quality"] = clampi(int(graphics.get("ssr_quality", 0)), 0, 2)
	graphics["volumetric_fog"] = clampi(int(graphics.get("volumetric_fog", 0)), 0, 2)
	graphics["glow_quality"] = clampi(int(graphics.get("glow_quality", 1)), 0, 2)
	graphics["god_rays"] = clampi(int(graphics.get("god_rays", 1)), 0, 2)
	graphics["clouds_quality"] = clampi(int(graphics.get("clouds_quality", 1)), 0, 2)
	graphics["weather_mode"] = clampi(int(graphics.get("weather_mode", 0)), 0, WEATHER_MODE_NAMES.size() - 1)
	graphics["day_time_mode"] = clampi(int(graphics.get("day_time_mode", 0)), 0, TIME_MODE_NAMES.size() - 1)
	graphics["day_duration_min"] = clampf(float(graphics.get("day_duration_min", 28.0)), 1.0, 60.0)


func save_config() -> void:
	var path := get_config_path()
	var cfg := ConfigFile.new()
	if FileAccess.file_exists(path):
		cfg.load(path)
	for lk in LEGACY_GRAPHICS_KEYS:
		if cfg.has_section_key("graphics", lk):
			cfg.erase_section_key("graphics", lk)
	for key in graphics.keys():
		cfg.set_value("graphics", key, graphics[key])
	for key in display.keys():
		cfg.set_value("display", key, display[key])
	for key in audio.keys():
		cfg.set_value("audio", key, audio[key])
	if cfg.has_section("minigame_states"):
		cfg.erase_section("minigame_states")
	var err := cfg.save(path)
	if err != OK and path != "user://config.cfg":
		cfg.save("user://config.cfg")


func save_minigame_state(game_id: String, state: Dictionary) -> void:
	if game_id == "":
		return
	if state.is_empty():
		minigame_states.erase(game_id)
	else:
		minigame_states[game_id] = state.duplicate(true)
	save_minigame_states()


func load_minigame_state(game_id: String) -> Dictionary:
	if not minigame_states.has(game_id):
		return {}
	var st: Variant = minigame_states[game_id]
	return (st as Dictionary).duplicate(true) if st is Dictionary else {}


func clear_minigame_state(game_id: String) -> void:
	if game_id == "":
		return
	if minigame_states.erase(game_id):
		save_minigame_states()


func clear_all_minigame_states() -> void:
	if not minigame_states.is_empty():
		minigame_states.clear()
		save_minigame_states()


func is_compatibility_renderer() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


func get_renderer_display_name() -> String:
	var method := RenderingServer.get_current_rendering_method()
	var adapter := RenderingServer.get_video_adapter_name()
	if method == "gl_compatibility":
		return "OpenGL 3 (%s)" % adapter
	return "%s (%s)" % [method.to_upper(), adapter]


func apply_all() -> void:
	apply_display()
	apply_graphics()
	apply_audio()


func apply_audio() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		var vol: float = clampf(float(audio.get("master_volume", 0.8)), 0.0, 1.0)
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(vol, 0.0001)))
		AudioServer.set_bus_mute(bus, vol <= 0.001)


func apply_display() -> void:
	var vsync := int(display.get("vsync", 1))
	var max_fps := int(display.get("max_fps", 0))
	Engine.max_fps = 0 if vsync != 0 else max_fps
	if DisplayServer.get_name() == "headless":
		display_changed.emit()
		return
	var w := maxi(640, int(display.get("width", 1920)))
	var h := maxi(480, int(display.get("height", 1080)))
	var mode := clampi(int(display.get("window_mode", 0)), 0, 1)
	display["window_mode"] = mode

	var screen_idx := DisplayServer.window_get_current_screen()
	var screen_pos := DisplayServer.screen_get_position(screen_idx)
	var screen_size := DisplayServer.screen_get_size(screen_idx)

	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
	match mode:
		0: # Віконний
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			var win_size := Vector2i(mini(w, screen_size.x), mini(h, screen_size.y))
			DisplayServer.window_set_size(win_size)
			var centered := screen_pos + (screen_size - win_size) / 2
			DisplayServer.window_set_position(centered)
		1: # Повноекранний (безрамковий — миттєве перемикання без збою OpenGL/Vulkan свапчейна)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

	match vsync:
		0:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		1:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		2:
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ADAPTIVE)

	display_changed.emit()


func apply_graphics() -> void:
	var vp := get_viewport()
	if vp != null:
		var scale := clampf(float(graphics.get("render_scale", 0.75)), 0.5, 1.5)
		var lod_detail := clampf(float(graphics.get("lod_detail", 0.55)), 0.25, 1.5)
		var compat := is_compatibility_renderer()
		vp.use_occlusion_culling = true
		vp.use_taa = false
		vp.use_debanding = true
		vp.scaling_3d_scale = scale
		vp.mesh_lod_threshold = lerpf(1.35, 0.35, clampf((lod_detail - 0.25) / 1.25, 0.0, 1.0))
		var aa := int(graphics.get("antialiasing", 1))
		var use_fsr2 := (not compat) and (scale < 0.99) and (aa >= 1) and not RenderingServer.get_current_rendering_driver_name().to_lower().contains("d3d12")
		if use_fsr2:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		else:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR

		var fsr2_active := (vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2)
		var win_sz: Vector2i = DisplayServer.window_get_size() if DisplayServer.get_name() != "headless" else Vector2i(vp.get_visible_rect().size)
		var high_dpi := (win_sz.x * win_sz.y) > 2600000
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		vp.msaa_3d = Viewport.MSAA_DISABLED
		if compat:
			if aa >= 2 and not high_dpi:
				vp.msaa_3d = Viewport.MSAA_2X
		elif fsr2_active:
			# FSR 2.2 already applies temporal anti-aliasing + sharpening; skip extra FXAA pass
			pass
		else:
			match aa:
				1:
					vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
				2:
					vp.use_taa = true
				3:
					vp.msaa_3d = Viewport.MSAA_2X
				4:
					if high_dpi:
						vp.msaa_3d = Viewport.MSAA_2X
						vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
					else:
						vp.msaa_3d = Viewport.MSAA_4X
				5:
					vp.msaa_3d = Viewport.MSAA_2X if high_dpi else Viewport.MSAA_4X
					vp.use_taa = true

	var shadow_tier := clampi(int(graphics.get("shadows", 1)), 0, SHADOW_NAMES.size() - 1)
	var shadow_sizes := [512, 1024, 2048, 3072, 4096]
	var s_size: int = shadow_sizes[shadow_tier]
	RenderingServer.directional_shadow_atlas_set_size(s_size, true)
	if vp != null:
		vp.positional_shadow_atlas_size = 0 if shadow_tier == 0 else (2048 if shadow_tier >= 3 else (1024 if shadow_tier == 2 else 512))
	match shadow_tier:
		0, 1:
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
			RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
		2:
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
			RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
		3:
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
			RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		_:
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
			RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)

	if not is_compatibility_renderer():
		var gi_t := clampi(int(graphics.get("gi_quality", 0)), 0, 3)
		var glow_t := clampi(int(graphics.get("glow_quality", 1)), 0, 2)
		var ssao_t := clampi(int(graphics.get("ssao_quality", 0)), 0, 2)
		var ssil_t := clampi(int(graphics.get("ssil_quality", 0)), 0, 2)
		var fog_t := clampi(int(graphics.get("volumetric_fog", 0)), 0, 2)
		RenderingServer.gi_set_use_half_resolution(gi_t <= 2)
		RenderingServer.environment_glow_set_use_bicubic_upscale(glow_t >= 2)
		RenderingServer.screen_space_roughness_limiter_set_active(true, 0.25, 0.18)
		if ssao_t <= 1:
			RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, true, 0.5, 1, 50.0, 220.0)
		else:
			RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 260.0)
		if ssil_t <= 1:
			RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_VERY_LOW, true, 0.5, 1, 50.0, 200.0)
		else:
			RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_LOW, true, 0.5, 2, 50.0, 240.0)
		RenderingServer.environment_set_volumetric_fog_volume_size(64 if fog_t <= 1 else 96, 64)
		RenderingServer.environment_set_volumetric_fog_filter_active(fog_t >= 2)

	graphics_changed.emit()


func apply_to_environment(env: Environment) -> void:
	if env == null:
		return
	var compat := is_compatibility_renderer()
	var glow_tier := clampi(int(graphics.get("glow_quality", 1)), 0, 2)
	var gi_tier := clampi(int(graphics.get("gi_quality", 0)), 0, 3)
	var ssao_tier := clampi(int(graphics.get("ssao_quality", 0)), 0, 2)
	var ssil_tier := clampi(int(graphics.get("ssil_quality", 0)), 0, 2)
	var ssr_tier := clampi(int(graphics.get("ssr_quality", 0)), 0, 2)
	var fog_tier := clampi(int(graphics.get("volumetric_fog", 0)), 0, 2)

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.96
	env.tonemap_white = 6.5

	env.adjustment_enabled = glow_tier >= 1
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.09
	env.adjustment_saturation = 1.06

	env.glow_enabled = glow_tier > 0
	if env.glow_enabled:
		env.glow_intensity = 0.22 if glow_tier == 1 else 0.34
		env.glow_bloom = 0.020 if glow_tier == 1 else 0.042
		env.glow_hdr_threshold = 1.24

	if compat:
		env.sdfgi_enabled = false
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.ssr_enabled = false
		env.volumetric_fog_enabled = false
	else:
		env.sdfgi_enabled = gi_tier > 0
		env.sdfgi_use_occlusion = true
		env.sdfgi_read_sky_light = true
		env.sdfgi_bounce_feedback = 0.45
		env.sdfgi_cascades = 1 if gi_tier <= 2 else 2
		env.sdfgi_min_cell_size = 1.45 if gi_tier <= 1 else (1.05 if gi_tier == 2 else 0.85)

		env.ssao_enabled = ssao_tier > 0
		env.ssao_radius = 0.85 if ssao_tier <= 1 else 1.10
		env.ssao_intensity = 0.78 if ssao_tier <= 1 else 1.0

		env.ssil_enabled = ssil_tier > 0
		env.ssil_radius = 1.8 if ssil_tier <= 1 else 2.4
		env.ssil_intensity = 0.30 if ssil_tier <= 1 else 0.42
		env.ssil_sharpness = 0.96
		env.ssil_normal_rejection = 1.0

		env.ssr_enabled = ssr_tier > 0
		env.ssr_max_steps = 8 if ssr_tier <= 1 else 16
		env.ssr_fade_in = 0.14
		env.ssr_fade_out = 2.2
		env.ssr_depth_tolerance = 0.28

		env.volumetric_fog_enabled = fog_tier > 0
		env.volumetric_fog_density = 0.0010 if fog_tier <= 1 else 0.0015
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_length = 68.0 * clampf(float(graphics.get("view_distance", 0.65)), 0.35, 1.50)
