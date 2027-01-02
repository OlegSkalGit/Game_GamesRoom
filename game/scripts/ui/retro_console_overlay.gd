extends CanvasLayer

signal exit_requested

const RETRO_ENHANCE_SHADER := preload("res://shaders/retro_enhance.gdshader")
const RETRO_AUDIO_BUS := &"Retro"
const NES_EXTS := ["nes", "unf", "unif", "fds", "nsf", "nsfe"]
const SEGA_EXTS := ["bin", "gen", "smd", "md", "mdx", "sms", "gg", "sg", "sc", "mv"]
const CORES_DIR := "res://addons/libretro_emu/cores"

const RETRO_ACT_TO_BTN := {
	"b": 0,      # NES B | Sega A
	"x": 1,      # Sega X
	"select": 2, # Select / Mode
	"start": 3,  # Start
	"up": 4,
	"down": 5,
	"left": 6,
	"right": 7,
	"a": 8,      # NES A | Sega B
	"y": 9,      # Sega Y
	"z": 10,     # Sega Z
	"c": 11,     # Sega C
}
var _held_encoded: Dictionary = {}

var emu = null # LibretroPlayer (instantiated via ClassDB so script parses safely even without GDExtension)
var audio_player: AudioStreamPlayer
var _root_panel: ColorRect
var _margin: MarginContainer
var _top_card: PanelContainer
var _body_card: PanelContainer
var _body_sb: StyleBoxFlat
var _body_vbox: VBoxContainer
var _screen_bg: ColorRect
var _title_lbl: Label
var _count_lbl: Label
var _btn_close_overlay: Button
var _btn_help_top: Button
var side_panel: VBoxContainer
var side_hint: Label
var system_tabs: TabBar
var folder_tabs: TabBar
var search_edit: LineEdit
var _path_lbl: Label
var rom_tree: Tree
var _play_btn: Button
var play_panel: VBoxContainer
var ctrl_row: HBoxContainer
var exit_game_btn: Button
var pause_btn: Button
var reset_btn: Button
var save_btn: Button
var load_btn: Button
var game_help_btn: Button
var screen: TextureRect
var _screen_mat: ShaderMaterial
var _retro_bus_idx: int = -1
var status_label: Label
var help_dialog: _PadHelpDialog

var all_roms: Array[Dictionary] = []
var filtered_roms: Array[Dictionary] = []
var _sys_dirs: Dictionary = {"dendy": {}, "sega": {}} # lower_rel -> display_rel (relative to Dendy/ or Sega/)
var _sys_dir_totals: Dictionary = {"dendy": {}, "sega": {}} # lower_rel -> total ROM count (recursive)
var _cur_dir: Dictionary = {"dendy": "", "sega": ""}
var _favorites: Dictionary = {} # normalized rel_path (lowercase) -> true
var _dendy_match: int = 0
var _sega_match: int = 0
var _dendy_fav_match: int = 0
var _sega_fav_match: int = 0
var current_core_path: String = ""
var current_rom_path: String = ""
var current_rom_rel: String = ""
var saved_state: PackedByteArray
var paused: bool = false
var paused_by_help: bool = false
var frame_accum: float = 0.0
var _emu_error: String = ""
var _games_abs_root: String = ""
var _roms_scanned: bool = false


func _ready() -> void:
	layer = 42
	visible = false

	if ClassDB.class_exists("LibretroPlayer"):
		emu = ClassDB.instantiate("LibretroPlayer")
		if emu != null:
			add_child(emu)
		else:
			_emu_error = ConfigManager.t("retro_err_init", "Не вдалося ініціалізувати LibretroPlayer.")
	else:
		_emu_error = ConfigManager.t("retro_err_missing", "Аддон libretro_emu не завантажено.")

	audio_player = AudioStreamPlayer.new()
	_ensure_retro_audio_bus()
	audio_player.bus = RETRO_AUDIO_BUS
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 48000.0
	gen.buffer_length = 0.12
	audio_player.stream = gen
	add_child(audio_player)

	_load_favorites()
	_build_ui()
	_apply_retro_enhancements()
	# Defer full 23k+ ROM directory scan until the retro console is actually opened or queried.
	_set_playing_ui(false)
	ConfigManager.language_changed.connect(_refresh_language)
	ConfigManager.controls_changed.connect(_refresh_controls)
	ConfigManager.gamepad_changed.connect(_refresh_controls)
	ConfigManager.graphics_changed.connect(_apply_retro_enhancements)


func _refresh_controls() -> void:
	if help_dialog and help_dialog.canvas:
		help_dialog.canvas.queue_redraw()


func _exit_tree() -> void:
	if ConfigManager.language_changed.is_connected(_refresh_language):
		ConfigManager.language_changed.disconnect(_refresh_language)
	if ConfigManager.controls_changed.is_connected(_refresh_controls):
		ConfigManager.controls_changed.disconnect(_refresh_controls)
	if ConfigManager.gamepad_changed.is_connected(_refresh_controls):
		ConfigManager.gamepad_changed.disconnect(_refresh_controls)
	if ConfigManager.graphics_changed.is_connected(_apply_retro_enhancements):
		ConfigManager.graphics_changed.disconnect(_apply_retro_enhancements)
	if emu != null:
		emu.unload_core()
		emu = null


func _style_button(btn: Button, bg: Color, border: Color, fg: Color = Color(0.96, 0.98, 1.0)) -> void:
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", fg)
	var mk := func(c: Color, b: Color, w: int) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.border_color = b
		sb.set_border_width_all(w)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		return sb
	btn.add_theme_stylebox_override("normal", mk.call(bg, border, 1))
	btn.add_theme_stylebox_override("hover", mk.call(bg.lightened(0.14), border.lightened(0.12), 1))
	btn.add_theme_stylebox_override("pressed", mk.call(bg.darkened(0.16), border, 1))
	btn.add_theme_stylebox_override("focus", mk.call(bg.lightened(0.06), Color(0.98, 0.85, 0.40), 2))


func _build_ui() -> void:
	_root_panel = ColorRect.new()
	_root_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_panel.color = Color(0.025, 0.035, 0.055, 0.98)
	add_child(_root_panel)

	_margin = MarginContainer.new()
	_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_margin.add_theme_constant_override("margin_left", 24)
	_margin.add_theme_constant_override("margin_right", 24)
	_margin.add_theme_constant_override("margin_top", 14)
	_margin.add_theme_constant_override("margin_bottom", 14)
	_root_panel.add_child(_margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	_margin.add_child(root)

	# Top header bar matching MinigameHost style
	_top_card = PanelContainer.new()
	var top_sb := StyleBoxFlat.new()
	top_sb.bg_color = Color(0.06, 0.085, 0.135, 0.96)
	top_sb.border_color = Color(0.24, 0.34, 0.50, 0.85)
	top_sb.set_border_width_all(1)
	top_sb.set_corner_radius_all(12)
	top_sb.content_margin_left = 14
	top_sb.content_margin_right = 14
	top_sb.content_margin_top = 8
	top_sb.content_margin_bottom = 8
	_top_card.add_theme_stylebox_override("panel", top_sb)
	root.add_child(_top_card)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	_top_card.add_child(top_bar)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", Color(0.99, 0.85, 0.40))
	top_bar.add_child(_title_lbl)

	_count_lbl = Label.new()
	_count_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_lbl.add_theme_font_size_override("font_size", 16)
	_count_lbl.add_theme_color_override("font_color", Color(0.76, 0.90, 0.98))
	top_bar.add_child(_count_lbl)

	_btn_help_top = Button.new()
	_btn_help_top.add_theme_font_size_override("font_size", 15)
	_style_button(_btn_help_top, Color(0.11, 0.26, 0.44), Color(0.42, 0.82, 0.98))
	_btn_help_top.pressed.connect(_toggle_help)
	top_bar.add_child(_btn_help_top)

	_btn_close_overlay = Button.new()
	_btn_close_overlay.add_theme_font_size_override("font_size", 15)
	_style_button(_btn_close_overlay, Color(0.48, 0.13, 0.16), Color(0.94, 0.44, 0.44))
	_btn_close_overlay.pressed.connect(func():
		AudioSfx.play_ui_click()
		if _is_rom_loaded():
			_exit_game()
		else:
			exit_requested.emit()
	)
	top_bar.add_child(_btn_close_overlay)

	# Content card
	_body_card = PanelContainer.new()
	_body_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_sb = StyleBoxFlat.new()
	_body_sb.bg_color = Color(0.04, 0.055, 0.085, 0.96)
	_body_sb.border_color = Color(0.86, 0.68, 0.30, 0.88)
	_body_sb.set_border_width_all(3)
	_body_sb.set_corner_radius_all(10)
	_body_sb.content_margin_left = 12
	_body_sb.content_margin_right = 12
	_body_sb.content_margin_top = 12
	_body_sb.content_margin_bottom = 12
	_body_card.add_theme_stylebox_override("panel", _body_sb)
	root.add_child(_body_card)

	_body_vbox = VBoxContainer.new()
	_body_vbox.add_theme_constant_override("separation", 8)
	_body_card.add_child(_body_vbox)

	# Browser / game selector panel
	side_panel = VBoxContainer.new()
	side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_panel.add_theme_constant_override("separation", 8)
	_body_vbox.add_child(side_panel)

	# Single global search box above tabs filtering both Dendy & Sega simultaneously
	search_edit = LineEdit.new()
	search_edit.clear_button_enabled = true
	search_edit.text_changed.connect(func(_t: String) -> void: _apply_filter())
	side_panel.add_child(search_edit)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	side_panel.add_child(tab_row)

	system_tabs = TabBar.new()
	system_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	system_tabs.add_tab("Dendy")
	system_tabs.add_tab("Sega")
	system_tabs.tab_changed.connect(func(_idx: int) -> void: _apply_filter())
	tab_row.add_child(system_tabs)

	_play_btn = Button.new()
	_play_btn.add_theme_font_size_override("font_size", 15)
	_style_button(_play_btn, Color(0.10, 0.36, 0.24), Color(0.36, 0.90, 0.58))
	_play_btn.pressed.connect(_launch_selected_rom)
	tab_row.add_child(_play_btn)

	# Separate subfolder tabs inside the active console (All / Favorites)
	folder_tabs = TabBar.new()
	folder_tabs.add_tab("Усі ігри")
	folder_tabs.add_tab("★ Обране")
	folder_tabs.tab_changed.connect(func(_idx: int) -> void: _apply_filter())
	side_panel.add_child(folder_tabs)

	_path_lbl = Label.new()
	_path_lbl.add_theme_font_size_override("font_size", 14)
	_path_lbl.add_theme_color_override("font_color", Color(0.74, 0.86, 0.96))
	side_panel.add_child(_path_lbl)

	rom_tree = Tree.new()
	rom_tree.columns = 2
	rom_tree.hide_root = true
	rom_tree.select_mode = Tree.SELECT_ROW
	rom_tree.column_titles_visible = false
	rom_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rom_tree.set_column_expand(0, true)
	rom_tree.set_column_expand(1, false)
	rom_tree.set_column_custom_minimum_width(1, 56)
	rom_tree.add_theme_font_size_override("font_size", 15)
	rom_tree.item_activated.connect(_on_rom_tree_activated)
	rom_tree.gui_input.connect(_on_rom_tree_gui_input)
	side_panel.add_child(rom_tree)

	side_hint = Label.new()
	side_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_hint.add_theme_color_override("font_color", Color(0.82, 0.88, 0.94))
	side_panel.add_child(side_hint)

	# Playing panel
	play_panel = VBoxContainer.new()
	play_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	play_panel.add_theme_constant_override("separation", 8)
	_body_vbox.add_child(play_panel)

	_screen_bg = ColorRect.new()
	_screen_bg.color = Color(0.0, 0.0, 0.0)
	_screen_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	play_panel.add_child(_screen_bg)

	screen = TextureRect.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_screen_bg.add_child(screen)

	ctrl_row = HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 8)
	play_panel.add_child(ctrl_row)

	exit_game_btn = Button.new()
	_style_button(exit_game_btn, Color(0.42, 0.14, 0.18), Color(0.90, 0.44, 0.44))
	exit_game_btn.pressed.connect(_exit_game)
	ctrl_row.add_child(exit_game_btn)

	pause_btn = Button.new()
	_style_button(pause_btn, Color(0.16, 0.22, 0.34), Color(0.56, 0.70, 0.88))
	pause_btn.pressed.connect(_toggle_pause)
	ctrl_row.add_child(pause_btn)

	reset_btn = Button.new()
	_style_button(reset_btn, Color(0.16, 0.22, 0.34), Color(0.56, 0.70, 0.88))
	reset_btn.pressed.connect(func() -> void:
		if emu != null:
			emu.reset()
	)
	ctrl_row.add_child(reset_btn)

	save_btn = Button.new()
	_style_button(save_btn, Color(0.12, 0.28, 0.24), Color(0.40, 0.84, 0.64))
	save_btn.pressed.connect(_on_save_state)
	ctrl_row.add_child(save_btn)

	load_btn = Button.new()
	_style_button(load_btn, Color(0.12, 0.28, 0.24), Color(0.40, 0.84, 0.64))
	load_btn.pressed.connect(_on_load_state)
	ctrl_row.add_child(load_btn)

	game_help_btn = Button.new()
	_style_button(game_help_btn, Color(0.11, 0.26, 0.44), Color(0.42, 0.82, 0.98))
	game_help_btn.pressed.connect(_toggle_help)
	ctrl_row.add_child(game_help_btn)

	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_color_override("font_color", Color(0.86, 0.90, 0.95))
	play_panel.add_child(status_label)

	help_dialog = _PadHelpDialog.new()
	help_dialog.visibility_changed.connect(_on_help_visibility_changed)
	add_child(help_dialog)

	_refresh_language()


func _refresh_language() -> void:
	if _title_lbl:
		_title_lbl.text = "🎮 " + ConfigManager.t("prop_retro_console", "Сейф ретро ігор")
	if _btn_help_top:
		_btn_help_top.text = ConfigManager.t("mh_help_btn", "❓ Довідка [F1]")
	if game_help_btn:
		game_help_btn.text = ConfigManager.t("mh_help_btn", "❓ Довідка [F1]")
	if _btn_close_overlay:
		_btn_close_overlay.text = ConfigManager.t("retro_to_list", "До списку (Esc)") if _is_rom_loaded() else ConfigManager.t("mh_exit", "Вихід (Esc)")
	if exit_game_btn:
		exit_game_btn.text = ConfigManager.t("retro_to_list", "До списку (Esc)")
	if _play_btn:
		_play_btn.text = "▶ " + ConfigManager.t("retro_play", "Грати")
	if pause_btn:
		pause_btn.text = ConfigManager.t("retro_resume", "Продовжити") if paused else ConfigManager.t("retro_pause", "Пауза")
	if reset_btn:
		reset_btn.text = ConfigManager.t("retro_reset", "Скинути")
	if save_btn:
		save_btn.text = ConfigManager.t("retro_save_state", "Зберегти стан (F6)")
	if load_btn:
		load_btn.text = ConfigManager.t("retro_load_state", "Завантажити стан (F10)")
	if help_dialog:
		help_dialog.refresh_language()
	_update_tab_ui()
	if not _is_rom_loaded():
		_set_footer_hint()


func _help_footer() -> String:
	return ConfigManager.t("retro_footer", "F6 — зберегти   •   F10 — завантажити   •   F1 — довідка   •   Esc — вихід")


func _set_footer_hint() -> void:
	if _emu_error != "":
		side_hint.text = _emu_error
		status_label.text = _emu_error
	else:
		side_hint.text = _help_footer()
		status_label.text = _help_footer()


func _set_playing_ui(playing: bool) -> void:
	side_panel.visible = not playing
	play_panel.visible = playing
	ctrl_row.visible = false
	if status_label:
		status_label.visible = not playing
	if _top_card:
		_top_card.visible = not playing
	if _margin:
		var mx := 0 if playing else 24
		var my := 0 if playing else 14
		_margin.add_theme_constant_override("margin_left", mx)
		_margin.add_theme_constant_override("margin_right", mx)
		_margin.add_theme_constant_override("margin_top", my)
		_margin.add_theme_constant_override("margin_bottom", my)
	if _body_sb:
		var pad := 0 if playing else 12
		_body_sb.bg_color = Color.BLACK if playing else Color(0.04, 0.055, 0.085, 0.96)
		_body_sb.set_border_width_all(0 if playing else 3)
		_body_sb.set_corner_radius_all(0 if playing else 10)
		_body_sb.content_margin_left = pad
		_body_sb.content_margin_right = pad
		_body_sb.content_margin_top = pad
		_body_sb.content_margin_bottom = pad
	if _body_vbox:
		_body_vbox.add_theme_constant_override("separation", 0 if playing else 8)
	if play_panel:
		play_panel.add_theme_constant_override("separation", 0 if playing else 8)
	if _root_panel:
		_root_panel.color = Color.BLACK if playing else Color(0.025, 0.035, 0.055, 0.98)
	if _btn_close_overlay:
		_btn_close_overlay.text = ConfigManager.t("retro_to_list", "До списку (Esc)") if playing else ConfigManager.t("mh_exit", "Вихід (Esc)")
	if not playing:
		_set_footer_hint()


func _is_rom_loaded() -> bool:
	return emu != null and bool(emu.is_rom_loaded())


func is_active() -> bool:
	return visible


func _ensure_roms_scanned() -> void:
	if _roms_scanned:
		return
	_roms_scanned = true
	_scan_rom_dirs()
	_apply_filter()


func get_rom_count() -> int:
	_ensure_roms_scanned()
	return all_roms.size()


func get_system_counts() -> Dictionary:
	_ensure_roms_scanned()
	var dendy_cnt := 0
	var sega_cnt := 0
	for rom in all_roms:
		if rom["system"] == "sega":
			sega_cnt += 1
		else:
			dendy_cnt += 1
	return {"dendy": dendy_cnt, "sega": sega_cnt}


func get_favorite_count(system: String) -> int:
	_ensure_roms_scanned()
	var cnt := 0
	for rom in all_roms:
		if rom["system"] == system and _favorites.has(_norm_key(String(rom["rel"]))):
			cnt += 1
	return cnt


func is_favorite(rel_path: String) -> bool:
	return _favorites.has(_norm_key(rel_path))


func toggle_favorite(rel_path: String) -> bool:
	var k := _norm_key(rel_path)
	var now_fav := false
	if _favorites.has(k):
		_favorites.erase(k)
	else:
		_favorites[k] = true
		now_fav = true
	_save_favorites()
	# Adjust cached query counts in O(1) without re-walking all ROMs for a single star click.
	var q := search_edit.text.strip_edges().to_lower() if search_edit else ""
	for rom in all_roms:
		if _norm_key(String(rom["rel"])) == k:
			if q.is_empty() or String(rom["name"]).to_lower().contains(q):
				var delta := 1 if now_fav else -1
				if rom["system"] == "sega":
					_sega_fav_match = maxi(0, _sega_fav_match + delta)
				else:
					_dendy_fav_match = maxi(0, _dendy_fav_match + delta)
			break
	_update_tab_ui()
	return now_fav


static func _norm_key(rel_path: String) -> String:
	return rel_path.replace("\\", "/").to_lower()


static func _get_favorites_path() -> String:
	return ConfigManager.get_config_path().get_base_dir().path_join("retro_favorites.cfg")


static func _get_states_dir() -> String:
	return ConfigManager.get_config_path().get_base_dir().path_join("retro_states")


static func _state_file_path(rel_path: String) -> String:
	var key := _norm_key(rel_path).sha256_text().substr(0, 24)
	return _get_states_dir().path_join(key + ".sav")


static func _ensure_states_dir() -> bool:
	var sdir := _get_states_dir()
	if not DirAccess.dir_exists_absolute(sdir):
		if DirAccess.make_dir_recursive_absolute(sdir) != OK:
			return false
	var gdign := sdir.path_join(".gdignore")
	if not FileAccess.file_exists(gdign):
		var f := FileAccess.open(gdign, FileAccess.WRITE)
		if f != null:
			f.close()
	return true


func _load_favorites() -> void:
	_favorites.clear()
	var path := _get_favorites_path()
	if not FileAccess.file_exists(path):
		return
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK or not cfg.has_section_key("retro", "favorites"):
		return
	var arr: Variant = cfg.get_value("retro", "favorites", [])
	if arr is Array or arr is PackedStringArray:
		for item in arr:
			var k := _norm_key(String(item))
			if not k.is_empty():
				_favorites[k] = true


func _save_favorites() -> void:
	var cfg := ConfigFile.new()
	var list: Array[String] = []
	for k in _favorites.keys():
		list.append(String(k))
	list.sort()
	cfg.set_value("retro", "favorites", list)
	cfg.save(_get_favorites_path())


func _save_rom_state_bytes(rel_path: String, data: PackedByteArray) -> bool:
	if rel_path.is_empty() or data.is_empty():
		return false
	if not _ensure_states_dir():
		return false
	var f := FileAccess.open(_state_file_path(rel_path), FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(data)
	f.close()
	return true


func _load_rom_state_bytes(rel_path: String) -> PackedByteArray:
	if rel_path.is_empty():
		return PackedByteArray()
	var p := _state_file_path(rel_path)
	if not FileAccess.file_exists(p):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(p)


func has_saved_state(rel_path: String) -> bool:
	if rel_path.is_empty():
		return false
	return FileAccess.file_exists(_state_file_path(rel_path))


func clear_all_rom_states() -> void:
	saved_state = PackedByteArray()
	var sdir := _get_states_dir()
	if not DirAccess.dir_exists_absolute(sdir):
		return
	var d := DirAccess.open(sdir)
	if d == null:
		return
	d.list_dir_begin()
	var fname := d.get_next()
	while not fname.is_empty():
		if not d.current_is_dir() and fname.to_lower().ends_with(".sav"):
			DirAccess.remove_absolute(sdir.path_join(fname))
		fname = d.get_next()
	d.list_dir_end()


func open_overlay() -> void:
	_ensure_roms_scanned()
	visible = true
	_set_playing_ui(_is_rom_loaded())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not _is_rom_loaded() and rom_tree:
		rom_tree.grab_focus()


func close_overlay() -> void:
	if help_dialog and help_dialog.visible:
		help_dialog.hide()
	if _is_rom_loaded():
		_exit_game()
	else:
		audio_player.stop()
		if emu != null:
			emu.set_audio_playback(null)
			emu.clear_buttons()
	visible = false


func _active_system_is_sega() -> bool:
	if _is_rom_loaded() and not current_rom_path.is_empty():
		return current_rom_path.get_extension().to_lower() in SEGA_EXTS
	return system_tabs.current_tab == 1


func _toggle_help() -> void:
	if help_dialog.visible:
		help_dialog.hide()
		return
	if _is_rom_loaded() and not paused:
		paused = true
		paused_by_help = true
		pause_btn.text = ConfigManager.t("retro_resume", "Продовжити")
		emu.clear_buttons()
	help_dialog.open_for_system(_active_system_is_sega())


func _on_help_visibility_changed() -> void:
	if not help_dialog.visible and paused_by_help:
		paused_by_help = false
		if _is_rom_loaded():
			paused = false
			pause_btn.text = ConfigManager.t("retro_pause", "Пауза")


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var k := event as InputEventKey
	var phys := k.physical_keycode if k.physical_keycode != 0 else k.keycode
	var enc := ConfigManager.encode_key_event(k)
	if not k.pressed:
		if phys == KEY_CTRL or phys == KEY_SHIFT or phys == KEY_ALT:
			if k.location == KEY_LOCATION_RIGHT:
				_held_encoded[phys | ConfigManager.BIND_RIGHT_FLAG] = false
			elif k.location == KEY_LOCATION_LEFT:
				_held_encoded[phys] = false
			else:
				_held_encoded[phys] = false
				_held_encoded[phys | ConfigManager.BIND_RIGHT_FLAG] = false
		else:
			_held_encoded[enc] = false
			_held_encoded[phys] = false
		return
	if k.echo:
		return
	_held_encoded[enc] = true
	if not ConfigManager.is_right_mod(enc):
		_held_encoded[phys] = true
	var is_f1 := (k.keycode == KEY_F1 or k.physical_keycode == KEY_F1)
	var is_f6 := (k.keycode == KEY_F6 or k.physical_keycode == KEY_F6)
	var is_f10 := (k.keycode == KEY_F10 or k.physical_keycode == KEY_F10)
	var is_esc := (k.keycode == KEY_ESCAPE or k.physical_keycode == KEY_ESCAPE)
	if is_f1:
		_toggle_help()
		get_viewport().set_input_as_handled()
		return
	if help_dialog.visible:
		if is_esc:
			help_dialog.hide()
			get_viewport().set_input_as_handled()
		return
	if _is_rom_loaded():
		if is_f6:
			_on_save_state()
			get_viewport().set_input_as_handled()
			return
		if is_f10:
			_on_load_state()
			get_viewport().set_input_as_handled()
			return
		if is_esc:
			_exit_game()
			get_viewport().set_input_as_handled()
			return
		# Keep gameplay keys (even under Cyrillic layout) from shifting UI focus while playing.
		if ConfigManager.is_key_bound_in("retro_p1", enc) or ConfigManager.is_key_bound_in("retro_p2", enc) or ConfigManager.is_key_bound_in("retro_p1", k.keycode) or ConfigManager.is_key_bound_in("retro_p2", k.keycode):
			get_viewport().set_input_as_handled()
		return
	if is_esc:
		get_viewport().set_input_as_handled()
		AudioSfx.play_ui_click()
		exit_requested.emit()
		return
	var is_bs := (k.keycode == KEY_BACKSPACE or k.physical_keycode == KEY_BACKSPACE)
	if is_bs and (search_edit == null or not search_edit.has_focus()) and (search_edit == null or search_edit.text.strip_edges().is_empty()) and (folder_tabs == null or folder_tabs.current_tab == 0):
		var sys := "sega" if system_tabs.current_tab == 1 else "dendy"
		if not String(_cur_dir[sys]).is_empty():
			_navigate_up(sys)
			get_viewport().set_input_as_handled()


static func _resolve_games_dir() -> String:
	var res_dir := ProjectSettings.globalize_path("res://roms")
	if DirAccess.dir_exists_absolute(res_dir):
		return res_dir
	var exe_dir := OS.get_executable_path().get_base_dir().path_join("roms")
	if DirAccess.dir_exists_absolute(exe_dir):
		return exe_dir
	return ""


func _rel_path_for_rom(abs_path: String) -> String:
	var norm_abs := abs_path.replace("\\", "/")
	var norm_root := _games_abs_root.replace("\\", "/")
	if not norm_root.is_empty():
		if not norm_root.ends_with("/"):
			norm_root += "/"
		if norm_abs.begins_with(norm_root):
			return norm_abs.substr(norm_root.length())
	return norm_abs


func _rel_within_system(rel_path: String) -> String:
	var norm := rel_path.replace("\\", "/")
	var low := norm.to_lower()
	if low.begins_with("dendy/"):
		return norm.substr(6)
	if low.begins_with("sega/"):
		return norm.substr(5)
	return norm


static func _parent_rel_dir(dir_rel: String) -> String:
	var p := dir_rel.get_base_dir()
	if p == "." or p == "/":
		return ""
	return p


func _register_dir_chain(sys: String, dir_rel: String) -> void:
	var cur := dir_rel.replace("\\", "/").strip_edges().trim_prefix("/").trim_suffix("/")
	var dmap: Dictionary = _sys_dirs[sys]
	while not cur.is_empty():
		var k := cur.to_lower()
		if not dmap.has(k):
			dmap[k] = cur
		cur = _parent_rel_dir(cur)


func _scan_rom_dirs() -> void:
	all_roms.clear()
	_sys_dirs = {"dendy": {}, "sega": {}}
	_sys_dir_totals = {"dendy": {}, "sega": {}}
	_games_abs_root = _resolve_games_dir()
	if _games_abs_root.is_empty():
		search_edit.placeholder_text = ConfigManager.t("retro_no_games_dir", "Папку roms не знайдено")
		if _count_lbl:
			_count_lbl.text = "0"
		return
	_walk_dir(_games_abs_root)
	all_roms.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return String(a["name"]).nocasecmp_to(String(b["name"])) < 0
	)
	for sys_k in ["dendy", "sega"]:
		var cur_d := String(_cur_dir[sys_k])
		if not cur_d.is_empty() and not (_sys_dirs[sys_k] as Dictionary).has(cur_d.to_lower()):
			_cur_dir[sys_k] = ""


func _walk_dir(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var item := dir.get_next()
	while not item.is_empty():
		if not item.begins_with("."):
			var full := dir_path.path_join(item)
			if dir.current_is_dir():
				var drel := _rel_path_for_rom(full).replace("\\", "/")
				var dlow := drel.to_lower()
				if dlow.begins_with("dendy/"):
					_register_dir_chain("dendy", drel.substr(6))
				elif dlow.begins_with("sega/"):
					_register_dir_chain("sega", drel.substr(5))
				_walk_dir(full)
			else:
				var ext := item.get_extension().to_lower()
				if ext in NES_EXTS or ext in SEGA_EXTS:
					var sys := "sega" if ext in SEGA_EXTS else "dendy"
					var rel := _rel_path_for_rom(full)
					# Also honor ROMs manually placed inside an Обране / Favorites subfolder.
					var parts := rel.to_lower().split("/", false)
					if ("обране" in parts) or ("favorites" in parts):
						_favorites[_norm_key(rel)] = true
					var sys_rel := _rel_within_system(rel)
					var folder := _parent_rel_dir(sys_rel)
					if not folder.is_empty():
						_register_dir_chain(sys, folder)
						var tc := folder
						var tmap: Dictionary = _sys_dir_totals[sys]
						while not tc.is_empty():
							var tk := tc.to_lower()
							tmap[tk] = int(tmap.get(tk, 0)) + 1
							tc = _parent_rel_dir(tc)
					all_roms.append({"name": item, "path": full, "rel": rel, "folder": folder, "system": sys})
		item = dir.get_next()
	dir.list_dir_end()


func _update_tab_ui() -> void:
	var is_searching := (search_edit != null and not search_edit.text.strip_edges().is_empty())
	var d_cnt := _dendy_match
	var s_cnt := _sega_match
	system_tabs.set_tab_title(0, "Dendy (%d)" % d_cnt)
	system_tabs.set_tab_title(1, "Sega (%d)" % s_cnt)
	var is_sega := system_tabs.current_tab == 1
	var sys_total := s_cnt if is_sega else d_cnt
	var sys_fav := _sega_fav_match if is_sega else _dendy_fav_match
	if folder_tabs:
		folder_tabs.set_tab_title(0, ConfigManager.t("retro_tab_all", "Усі ігри (%d)") % sys_total)
		folder_tabs.set_tab_title(1, ConfigManager.t("retro_tab_fav", "★ Обране (%d)") % sys_fav)
	if search_edit:
		search_edit.placeholder_text = ConfigManager.t("retro_search_ph", "Пошук гри (Dendy / Sega)...")
	if _count_lbl:
		var fmt_key := "retro_found_hdr" if is_searching else "retro_count_hdr"
		var fmt_def := "Знайдено: %d  (Dendy: %d  •  Sega: %d)" if is_searching else "Всього ігор: %d  (Dendy: %d  •  Sega: %d)"
		_count_lbl.text = ConfigManager.t(fmt_key, fmt_def) % [d_cnt + s_cnt, d_cnt, s_cnt]


func _style_star_cell(ti: TreeItem, is_fav: bool) -> void:
	ti.set_text(1, "★" if is_fav else "☆")
	ti.set_text_alignment(1, HORIZONTAL_ALIGNMENT_CENTER)
	ti.set_custom_color(1, Color(1.0, 0.84, 0.24) if is_fav else Color(0.56, 0.64, 0.76))
	ti.set_tooltip_text(1, ConfigManager.t("retro_fav_rem", "Прибрати з обраного") if is_fav else ConfigManager.t("retro_fav_add", "Додати в обране"))


func _navigate_up(sys: String) -> void:
	var cur := String(_cur_dir[sys])
	if cur.is_empty():
		return
	_cur_dir[sys] = _parent_rel_dir(cur)
	AudioSfx.play_ui_click()
	_apply_filter()
	var first := rom_tree.get_root().get_first_child() if rom_tree and rom_tree.get_root() else null
	if first:
		first.select(0)


func _apply_filter() -> void:
	var target_sys := "sega" if system_tabs.current_tab == 1 else "dendy"
	var only_fav := (folder_tabs != null and folder_tabs.current_tab == 1)
	var q := search_edit.text.strip_edges().to_lower()
	var browse_folders := q.is_empty() and not only_fav
	var cur_dir := String(_cur_dir[target_sys])
	var cur_low := cur_dir.to_lower()

	_dendy_match = 0
	_sega_match = 0
	_dendy_fav_match = 0
	_sega_fav_match = 0
	filtered_roms.clear()
	rom_tree.clear()
	var root := rom_tree.create_item()

	var sys_title := "Sega" if target_sys == "sega" else "Dendy"
	if _path_lbl:
		_path_lbl.visible = browse_folders
		if browse_folders:
			_path_lbl.text = "📁 " + (sys_title if cur_dir.is_empty() else (sys_title + " / " + cur_dir.replace("/", " / ")))

	# Top "go up" row ONLY inside nested subfolders (hidden for root Dendy / Sega folders).
	if browse_folders and not cur_dir.is_empty():
		var parent_rel := _parent_rel_dir(cur_dir)
		var parent_label := sys_title if parent_rel.is_empty() else (sys_title + " / " + parent_rel.replace("/", " / "))
		var up_ti := rom_tree.create_item(root)
		up_ti.set_text(0, "⬆ " + parent_label)
		up_ti.set_tooltip_text(0, parent_label)
		up_ti.set_text(1, "")
		up_ti.set_custom_color(0, Color(0.98, 0.85, 0.42))
		up_ti.set_metadata(0, {"type": "up"})

	# Collect matching ROM counts globally + direct child folders when browsing filesystem structure.
	var child_dir_counts: Dictionary = {} # lower_sub_rel -> int
	var direct_roms: Array[Dictionary] = []
	for rom in all_roms:
		var nm: String = rom["name"]
		if not q.is_empty() and not nm.to_lower().contains(q):
			continue
		var sys: String = rom["system"]
		var rel: String = rom["rel"]
		var is_fav := is_favorite(rel)
		if sys == "sega":
			_sega_match += 1
			if is_fav:
				_sega_fav_match += 1
		else:
			_dendy_match += 1
			if is_fav:
				_dendy_fav_match += 1
		if sys != target_sys:
			continue
		if only_fav and not is_fav:
			continue
		if browse_folders:
			var f_rel := String(rom.get("folder", ""))
			var f_low := f_rel.to_lower()
			if f_low == cur_low:
				direct_roms.append(rom)
			elif cur_low.is_empty() or f_low.begins_with(cur_low + "/"):
				var rest := f_rel if cur_low.is_empty() else f_rel.substr(cur_dir.length() + 1)
				var first_seg := rest.get_slice("/", 0)
				if not first_seg.is_empty():
					var sub_rel := first_seg if cur_dir.is_empty() else (cur_dir + "/" + first_seg)
					var sk := sub_rel.to_lower()
					child_dir_counts[sk] = int(child_dir_counts.get(sk, 0)) + 1
		else:
			direct_roms.append(rom)

	if browse_folders:
		var dmap: Dictionary = _sys_dirs[target_sys]
		var sub_dirs: Array[Dictionary] = []
		for dk_var in dmap.keys():
			var d_disp := String(dmap[dk_var])
			if _parent_rel_dir(d_disp).to_lower() == cur_low:
				var dk := String(dk_var)
				sub_dirs.append({"name": d_disp.get_file(), "rel": d_disp, "count": int(child_dir_counts.get(dk, 0))})
		sub_dirs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return String(a["name"]).nocasecmp_to(String(b["name"])) < 0
		)
		for sd in sub_dirs:
			var dti := rom_tree.create_item(root)
			dti.set_text(0, "📁 " + String(sd["name"]))
			dti.set_text(1, str(int(sd["count"])))
			dti.set_text_alignment(1, HORIZONTAL_ALIGNMENT_CENTER)
			dti.set_custom_color(0, Color(0.84, 0.92, 1.0))
			dti.set_custom_color(1, Color(0.56, 0.68, 0.80))
			dti.set_metadata(0, {"type": "dir", "path": String(sd["rel"])})
	elif not q.is_empty() and not only_fav:
		var dmap: Dictionary = _sys_dirs[target_sys]
		var tmap: Dictionary = _sys_dir_totals[target_sys]
		var match_dirs: Array[Dictionary] = []
		for dk_var in dmap.keys():
			var d_disp := String(dmap[dk_var])
			var d_name := d_disp.get_file()
			if d_name.to_lower().contains(q):
				var dk := String(dk_var)
				match_dirs.append({"label": d_disp.replace("/", " / "), "rel": d_disp, "count": int(tmap.get(dk, 0))})
		match_dirs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return String(a["label"]).nocasecmp_to(String(b["label"])) < 0
		)
		for md in match_dirs:
			var dti := rom_tree.create_item(root)
			dti.set_text(0, "📁 " + String(md["label"]))
			dti.set_tooltip_text(0, sys_title + " / " + String(md["label"]))
			dti.set_text(1, str(int(md["count"])))
			dti.set_text_alignment(1, HORIZONTAL_ALIGNMENT_CENTER)
			dti.set_custom_color(0, Color(0.84, 0.92, 1.0))
			dti.set_custom_color(1, Color(0.56, 0.68, 0.80))
			dti.set_metadata(0, {"type": "dir", "path": String(md["rel"])})

	for rom in direct_roms:
		var idx := filtered_roms.size()
		filtered_roms.append(rom)
		var ti := rom_tree.create_item(root)
		ti.set_text(0, String(rom["name"]))
		ti.set_tooltip_text(0, String(rom["rel"]))
		ti.set_metadata(0, {"type": "rom", "idx": idx})
		_style_star_cell(ti, is_favorite(String(rom["rel"])))
	_update_tab_ui()


func _on_rom_tree_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not (mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT):
		return
	var ti := rom_tree.get_item_at_position(mb.position)
	if ti == null:
		return
	var col := rom_tree.get_column_at_position(mb.position)
	if col != 1:
		return
	var meta: Variant = ti.get_metadata(0)
	if not (meta is Dictionary) or String((meta as Dictionary).get("type", "")) != "rom":
		return
	var idx := int((meta as Dictionary).get("idx", -1))
	if idx < 0 or idx >= filtered_roms.size():
		return
	var rel: String = filtered_roms[idx]["rel"]
	var now_fav := toggle_favorite(rel)
	AudioSfx.play_ui_click()
	if folder_tabs != null and folder_tabs.current_tab == 1 and not now_fav:
		_apply_filter()
	else:
		_style_star_cell(ti, now_fav)
	rom_tree.accept_event()


func _on_rom_tree_activated() -> void:
	var sel := rom_tree.get_selected()
	if sel == null:
		return
	var meta: Variant = sel.get_metadata(0)
	if not (meta is Dictionary):
		return
	var m := meta as Dictionary
	var mtype := String(m.get("type", ""))
	var target_sys := "sega" if system_tabs.current_tab == 1 else "dendy"
	if mtype == "up":
		_navigate_up(target_sys)
	elif mtype == "dir":
		_cur_dir[target_sys] = String(m.get("path", ""))
		if search_edit != null and not search_edit.text.is_empty():
			search_edit.text = ""
		AudioSfx.play_ui_click()
		_apply_filter()
		var first := rom_tree.get_root().get_first_child() if rom_tree and rom_tree.get_root() else null
		if first:
			first.select(0)
	elif mtype == "rom":
		var idx := int(m.get("idx", -1))
		if idx >= 0 and idx < filtered_roms.size():
			_launch_rom(filtered_roms[idx]["path"], filtered_roms[idx]["rel"])


func _launch_selected_rom() -> void:
	_on_rom_tree_activated()


func _pick_core_for_rom(rom_path: String) -> String:
	var ext := rom_path.get_extension().to_lower()
	if ext in NES_EXTS:
		return CORES_DIR.path_join("mesen_libretro.dll")
	if ext in SEGA_EXTS:
		return CORES_DIR.path_join("blastem_libretro.dll")
	return ""


func _ensure_retro_audio_bus() -> void:
	_retro_bus_idx = AudioServer.get_bus_index(RETRO_AUDIO_BUS)
	if _retro_bus_idx == -1:
		AudioServer.add_bus()
		_retro_bus_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_retro_bus_idx, RETRO_AUDIO_BUS)
		AudioServer.set_bus_send(_retro_bus_idx, &"Master")


func _apply_retro_enhancements() -> void:
	var v_mode := clampi(int(ConfigManager.graphics.get("retro_video", 0)), 0, 3)
	var a_mode := clampi(int(ConfigManager.graphics.get("retro_audio", 0)), 0, 2)
	var is_sega := (not current_rom_path.is_empty()) and (current_rom_path.get_extension().to_lower() in SEGA_EXTS)
	if screen:
		if v_mode <= 0:
			screen.material = null
			screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		else:
			if _screen_mat == null:
				_screen_mat = ShaderMaterial.new()
				_screen_mat.shader = RETRO_ENHANCE_SHADER
			_screen_mat.set_shader_parameter("mode", v_mode)
			_screen_mat.set_shader_parameter("dedither", 0.50 if is_sega else 0.0)
			screen.material = _screen_mat
			screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_apply_retro_audio_mode(a_mode)
	if emu != null and _is_rom_loaded():
		_apply_retro_core_options(is_sega, current_core_path.ends_with("fceumm_libretro.dll"))


func _apply_retro_audio_mode(mode: int) -> void:
	_ensure_retro_audio_bus()
	while AudioServer.get_bus_effect_count(_retro_bus_idx) > 0:
		AudioServer.remove_bus_effect(_retro_bus_idx, 0)
	if mode <= 0:
		return
	var lp := AudioEffectLowPassFilter.new()
	lp.cutoff_hz = 9500.0 if mode == 1 else 10500.0
	lp.resonance = 0.2
	AudioServer.add_bus_effect(_retro_bus_idx, lp)
	if mode >= 2:
		var eq := AudioEffectEQ6.new()
		eq.set_band_gain_db(0, 2.0)
		eq.set_band_gain_db(1, 3.0)
		eq.set_band_gain_db(2, 1.5)
		eq.set_band_gain_db(3, 0.0)
		eq.set_band_gain_db(4, -1.5)
		eq.set_band_gain_db(5, -1.0)
		AudioServer.add_bus_effect(_retro_bus_idx, eq)
		var comp := AudioEffectCompressor.new()
		comp.threshold = -14.0
		comp.ratio = 3.0
		comp.gain = 2.0
		comp.attack_us = 12.0
		comp.release_ms = 140.0
		AudioServer.add_bus_effect(_retro_bus_idx, comp)
		var se := AudioEffectStereoEnhance.new()
		se.pan_pullout = 1.15
		se.time_pullout_ms = 6.0
		se.surround = 0.28
		AudioServer.add_bus_effect(_retro_bus_idx, se)
	var lim := AudioEffectLimiter.new()
	lim.ceiling_db = -1.0
	lim.threshold_db = -2.0 if mode == 1 else -1.5
	AudioServer.add_bus_effect(_retro_bus_idx, lim)


func _apply_retro_core_options(is_sega: bool, is_fceumm: bool) -> void:
	if emu == null or is_sega:
		return
	var v_mode := clampi(int(ConfigManager.graphics.get("retro_video", 0)), 0, 3)
	var a_mode := clampi(int(ConfigManager.graphics.get("retro_audio", 0)), 0, 2)
	var clean_v := v_mode >= 2
	var clean_a := a_mode >= 1
	if is_fceumm:
		emu.set_core_option("fceumm_region", "Auto")
		emu.set_core_option("fceumm_nospritelimit", "enabled" if clean_v else "disabled")
		emu.set_core_option("fceumm_overscan_v_top", "8" if clean_v else "0")
		emu.set_core_option("fceumm_overscan_v_bottom", "8" if clean_v else "0")
		emu.set_core_option("fceumm_sndlowpass", "enabled" if clean_a else "disabled")
		emu.set_core_option("fceumm_reducedmcpopping", "enabled" if clean_a else "disabled")
	else:
		emu.set_core_option("mesen_region", "Auto")
		emu.set_core_option("mesen_nospritelimit", "enabled" if clean_v else "disabled")
		emu.set_core_option("mesen_overscan_up", "8px" if clean_v else "None")
		emu.set_core_option("mesen_overscan_down", "8px" if clean_v else "None")
		emu.set_core_option("mesen_reduce_dmc_popping", "enabled" if clean_a else "disabled")
		emu.set_core_option("mesen_mute_triangle_ultrasonic", "enabled" if clean_a else "disabled")


func _show_error(msg: String) -> void:
	side_hint.text = msg
	status_label.text = msg


func _launch_rom(rom_path: String, rom_rel: String = "") -> void:
	if emu == null:
		_show_error(_emu_error if _emu_error != "" else ConfigManager.t("retro_err_missing", "Аддон libretro_emu не завантажено."))
		return
	var core_path := _pick_core_for_rom(rom_path)
	if core_path.is_empty():
		_show_error("Непідтримуваний формат: " + rom_path.get_file())
		return
	var ext := rom_path.get_extension().to_lower()

	if ext in NES_EXTS:
		_apply_retro_core_options(false, false)

	if core_path != current_core_path or not emu.is_core_loaded():
		if not emu.load_core(core_path):
			_show_error("Помилка ядра: " + emu.get_last_error())
			current_core_path = ""
			return
		current_core_path = core_path

	var loaded := false
	if ext == "mv":
		# BlastEm rejects .mv extension directly but runs these SG-1000-compatible ROMs as .sg.
		loaded = emu.load_rom_bytes(FileAccess.get_file_as_bytes(rom_path), "sg")
	elif ext == "mdx":
		# Multi-Game Doctor .mdx wraps Genesis ROM bytes with a 4-byte header (19 F5 31 01) + 1-byte trailer, XOR 0x40.
		var raw := FileAccess.get_file_as_bytes(rom_path)
		if raw.size() > 5 and raw[0] == 0x19 and raw[1] == 0xF5 and raw[2] == 0x31 and raw[3] == 0x01:
			var dec := PackedByteArray()
			dec.resize(raw.size() - 5)
			for i in range(raw.size() - 5):
				dec[i] = raw[i + 4] ^ 0x40
			loaded = emu.load_rom_bytes(dec, "bin")
		else:
			loaded = emu.load_rom_bytes(raw, "bin")
	else:
		loaded = emu.load_rom(rom_path)
	if not loaded and ext in NES_EXTS and core_path.ends_with("mesen_libretro.dll"):
		var fb_core := CORES_DIR.path_join("fceumm_libretro.dll")
		if ResourceLoader.exists(fb_core) or FileAccess.file_exists(fb_core):
			_apply_retro_core_options(false, true)
			if emu.load_core(fb_core):
				current_core_path = fb_core
				loaded = emu.load_rom(rom_path)
	if not loaded:
		_show_error("Помилка ROM: " + emu.get_last_error())
		return

	current_rom_path = rom_path
	current_rom_rel = rom_rel if not rom_rel.is_empty() else _rel_path_for_rom(rom_path)
	paused = false
	paused_by_help = false
	_held_encoded.clear()
	pause_btn.text = ConfigManager.t("retro_pause", "Пауза")
	frame_accum = 0.0
	saved_state = _load_rom_state_bytes(current_rom_rel)

	var gen := audio_player.stream as AudioStreamGenerator
	if gen:
		var sr: float = float(emu.get_sample_rate())
		if sr > 1000.0:
			gen.mix_rate = sr
	audio_player.stop()
	audio_player.play()
	emu.set_audio_playback(audio_player.get_stream_playback() as AudioStreamGeneratorPlayback)

	emu.step_frame()
	screen.texture = emu.get_texture()
	_apply_retro_enhancements()
	_set_playing_ui(true)
	var focused := get_viewport().gui_get_focus_owner()
	if focused:
		focused.release_focus()
	var save_note := ("   |   ★ " + ConfigManager.t("retro_has_save", "є збереження (F10)")) if not saved_state.is_empty() else ""
	status_label.text = "%s | %s | %.2f FPS | %dx%d%s   |   %s" % [
		emu.get_system_name(),
		rom_path.get_file(),
		emu.get_fps(),
		emu.get_frame_width(),
		emu.get_frame_height(),
		save_note,
		_help_footer(),
	]


func _exit_game() -> void:
	if emu != null:
		emu.unload_rom()
		emu.set_audio_playback(null)
	audio_player.stop()
	screen.texture = null
	current_rom_path = ""
	current_rom_rel = ""
	paused = false
	paused_by_help = false
	_held_encoded.clear()
	pause_btn.text = ConfigManager.t("retro_pause", "Пауза")
	frame_accum = 0.0
	saved_state = PackedByteArray()
	_set_playing_ui(false)
	if visible and rom_tree:
		rom_tree.grab_focus()


func _process(delta: float) -> void:
	if not visible or paused or not _is_rom_loaded():
		return
	_poll_keyboard()
	var target_fps := maxf(1.0, float(emu.get_fps()))
	var step := 1.0 / target_fps
	frame_accum = minf(frame_accum + minf(delta, 0.1), step * 4.0)
	while frame_accum >= step:
		emu.step_frame()
		frame_accum -= step
	var tex: Texture2D = emu.get_texture()
	if tex != null and screen.texture != tex:
		screen.texture = tex


func _is_retro_bind_pressed(scope: String, action: String) -> bool:
	var b := ConfigManager.get_bind(scope, action)
	if b <= 0:
		return false
	if ConfigManager.is_right_mod(b):
		return bool(_held_encoded.get(b, false))
	var raw := ConfigManager.raw_keycode(b)
	if raw == KEY_CTRL or raw == KEY_SHIFT or raw == KEY_ALT:
		return bool(_held_encoded.get(raw, false))
	return bool(_held_encoded.get(raw, false)) or Input.is_physical_key_pressed(raw)


func _poll_keyboard() -> void:
	if search_edit.has_focus() or help_dialog.visible:
		_held_encoded.clear()
		emu.clear_buttons()
		return
	for port in range(2):
		var scope := "retro_p1" if port == 0 else "retro_p2"
		var slot := "p1" if port == 0 else "p2"
		var pressed := {}
		for act: String in RETRO_ACT_TO_BTN.keys():
			if _is_retro_bind_pressed(scope, act) or ConfigManager.is_joy_action_held(scope, act, slot):
				pressed[int(RETRO_ACT_TO_BTN[act])] = true
		for btn_id in range(16):
			emu.set_button(port, btn_id, pressed.has(btn_id))


func _toggle_pause() -> void:
	paused_by_help = false
	paused = not paused
	pause_btn.text = ConfigManager.t("retro_resume", "Продовжити") if paused else ConfigManager.t("retro_pause", "Пауза")


func _on_save_state() -> void:
	if not _is_rom_loaded():
		return
	var data: PackedByteArray = emu.save_state()
	if data.is_empty():
		status_label.text = ConfigManager.t("retro_no_save_support", "Ядро не підтримує save state.") + "   |   " + _help_footer()
		return
	if _save_rom_state_bytes(current_rom_rel, data):
		saved_state = data
		status_label.text = (ConfigManager.t("retro_saved_ok", "Стан збережено (%d байт).") % data.size()) + "   |   " + _help_footer()
	else:
		status_label.text = ConfigManager.t("retro_save_fail", "Не вдалося зберегти стан.") + "   |   " + _help_footer()


func _on_load_state() -> void:
	if not _is_rom_loaded():
		return
	if saved_state.is_empty():
		saved_state = _load_rom_state_bytes(current_rom_rel)
	if saved_state.is_empty():
		status_label.text = ConfigManager.t("retro_no_save", "Немає збереженого стану.") + "   |   " + _help_footer()
		return
	var msg := ConfigManager.t("retro_loaded_ok", "Стан відновлено.") if emu.load_state(saved_state) else ConfigManager.t("retro_load_fail", "Не вдалося відновити стан.")
	status_label.text = msg + "   |   " + _help_footer()


class _PadHelpDialog extends AcceptDialog:
	var tab_bar: TabBar
	var canvas: _PadCanvas

	func _init() -> void:
		min_size = Vector2i(800, 492)

		var vbox := VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 8)
		add_child(vbox)

		tab_bar = TabBar.new()
		tab_bar.add_tab("Dendy / NES")
		tab_bar.add_tab("Sega Mega Drive / Genesis")
		tab_bar.tab_changed.connect(func(_idx: int) -> void: canvas.queue_redraw())
		vbox.add_child(tab_bar)

		canvas = _PadCanvas.new(self)
		canvas.custom_minimum_size = Vector2(770, 396)
		canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vbox.add_child(canvas)
		refresh_language()

	func refresh_language() -> void:
		title = ConfigManager.t("retro_help_title", "Довідка по керуванню (F1 / Esc — закрити)")
		ok_button_text = ConfigManager.t("retro_help_close", "Закрити")
		if canvas:
			canvas.queue_redraw()

	func open_for_system(is_sega: bool) -> void:
		refresh_language()
		tab_bar.current_tab = 1 if is_sega else 0
		canvas.queue_redraw()
		popup_centered()


class _PadCanvas extends Control:
	var owner_dlg: _PadHelpDialog

	func _init(p_owner: _PadHelpDialog) -> void:
		owner_dlg = p_owner

	func _draw() -> void:
		var font := ConfigManager.get_ui_font()
		var w := size.x
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.11, 0.12, 0.14))
		var is_sega := (owner_dlg.tab_bar.current_tab == 1)
		if is_sega:
			_draw_sega(font, Vector2(w * 0.5, h * 0.37))
		else:
			_draw_dendy(font, Vector2(w * 0.5, h * 0.37))
		var p1_s := ""
		var p2_s := ""
		if is_sega:
			p1_s = "%s: %s/%s/%s/%s  •  A:%s B:%s C:%s X:%s Y:%s Z:%s  •  Mode:%s Start:%s" % [ConfigManager.t("ctrl_p1", "P1"), ConfigManager.get_bind_label("retro_p1", "up"), ConfigManager.get_bind_label("retro_p1", "left"), ConfigManager.get_bind_label("retro_p1", "down"), ConfigManager.get_bind_label("retro_p1", "right"), ConfigManager.get_bind_label("retro_p1", "b"), ConfigManager.get_bind_label("retro_p1", "a"), ConfigManager.get_bind_label("retro_p1", "c"), ConfigManager.get_bind_label("retro_p1", "x"), ConfigManager.get_bind_label("retro_p1", "y"), ConfigManager.get_bind_label("retro_p1", "z"), ConfigManager.get_bind_label("retro_p1", "select"), ConfigManager.get_bind_label("retro_p1", "start")]
			p2_s = "%s: %s/%s/%s/%s  •  A:%s B:%s C:%s X:%s Y:%s Z:%s  •  Mode:%s Start:%s" % [ConfigManager.t("ctrl_p2", "P2"), ConfigManager.get_bind_label("retro_p2", "up"), ConfigManager.get_bind_label("retro_p2", "left"), ConfigManager.get_bind_label("retro_p2", "down"), ConfigManager.get_bind_label("retro_p2", "right"), ConfigManager.get_bind_label("retro_p2", "b"), ConfigManager.get_bind_label("retro_p2", "a"), ConfigManager.get_bind_label("retro_p2", "c"), ConfigManager.get_bind_label("retro_p2", "x"), ConfigManager.get_bind_label("retro_p2", "y"), ConfigManager.get_bind_label("retro_p2", "z"), ConfigManager.get_bind_label("retro_p2", "select"), ConfigManager.get_bind_label("retro_p2", "start")]
		else:
			p1_s = "%s: %s/%s/%s/%s  •  B:%s A:%s  •  Sel:%s Start:%s" % [ConfigManager.t("ctrl_p1", "P1"), ConfigManager.get_bind_label("retro_p1", "up"), ConfigManager.get_bind_label("retro_p1", "left"), ConfigManager.get_bind_label("retro_p1", "down"), ConfigManager.get_bind_label("retro_p1", "right"), ConfigManager.get_bind_label("retro_p1", "b"), ConfigManager.get_bind_label("retro_p1", "a"), ConfigManager.get_bind_label("retro_p1", "select"), ConfigManager.get_bind_label("retro_p1", "start")]
			p2_s = "%s: %s/%s/%s/%s  •  B:%s A:%s  •  Sel:%s Start:%s" % [ConfigManager.t("ctrl_p2", "P2"), ConfigManager.get_bind_label("retro_p2", "up"), ConfigManager.get_bind_label("retro_p2", "left"), ConfigManager.get_bind_label("retro_p2", "down"), ConfigManager.get_bind_label("retro_p2", "right"), ConfigManager.get_bind_label("retro_p2", "b"), ConfigManager.get_bind_label("retro_p2", "a"), ConfigManager.get_bind_label("retro_p2", "select"), ConfigManager.get_bind_label("retro_p2", "start")]
		_draw_center_text(font, Vector2(w * 0.5, h - 92.0), p1_s, 12, Color(0.55, 0.94, 0.76))
		_draw_center_text(font, Vector2(w * 0.5, h - 72.0), p2_s, 12, Color(0.99, 0.78, 0.42))
		var prof := ConfigManager.get_effective_joy_profile(0).to_upper()
		var gp_s := "GP (%s): B:%s A:%s  •  Sel:%s Start:%s" % [prof, ConfigManager.get_joy_bind_label("retro_p1", "b"), ConfigManager.get_joy_bind_label("retro_p1", "a"), ConfigManager.get_joy_bind_label("retro_p1", "select"), ConfigManager.get_joy_bind_label("retro_p1", "start")]
		if is_sega:
			gp_s = "GP (%s): A:%s B:%s C:%s X:%s Y:%s Z:%s  •  Mode:%s Start:%s" % [prof, ConfigManager.get_joy_bind_label("retro_p1", "b"), ConfigManager.get_joy_bind_label("retro_p1", "a"), ConfigManager.get_joy_bind_label("retro_p1", "c"), ConfigManager.get_joy_bind_label("retro_p1", "x"), ConfigManager.get_joy_bind_label("retro_p1", "y"), ConfigManager.get_joy_bind_label("retro_p1", "z"), ConfigManager.get_joy_bind_label("retro_p1", "select"), ConfigManager.get_joy_bind_label("retro_p1", "start")]
		_draw_center_text(font, Vector2(w * 0.5, h - 52.0), gp_s, 12, Color(0.70, 0.86, 1.0))
		var line1 := ConfigManager.t("retro_help_states", "F6 — зберегти стан гри   •   F10 — завантажити стан гри")
		var line2 := ConfigManager.t("retro_help_nav", "Esc — вихід із гри до списку   •   F1 — відкрити / закрити довідку")
		_draw_center_text(font, Vector2(w * 0.5, h - 30.0), line1, 13, Color(0.98, 0.88, 0.44))
		_draw_center_text(font, Vector2(w * 0.5, h - 12.0), line2, 12, Color(0.82, 0.85, 0.90))

	func _box(rect: Rect2, col: Color, radius: int = 8, border_col: Color = Color.TRANSPARENT, border_w: int = 0) -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(radius)
		if border_w > 0:
			sb.border_color = border_col
			sb.set_border_width_all(border_w)
		draw_style_box(sb, rect)

	func _draw_center_text(font: Font, center: Vector2, text: String, font_size: int, col: Color) -> void:
		var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(font, Vector2(center.x - sz.x * 0.5, center.y + sz.y * 0.30), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)

	func _draw_dpad(font: Font, c: Vector2, arm_len: float, arm_w: float, bg: Color, key_col: Color) -> void:
		_box(Rect2(c.x - arm_w * 0.5, c.y - arm_len, arm_w, arm_len * 2.0), bg, 6)
		_box(Rect2(c.x - arm_len, c.y - arm_w * 0.5, arm_len * 2.0, arm_w), bg, 6)
		draw_circle(c, arm_w * 0.28, bg.darkened(0.25))
		var off := arm_len * 0.66
		_draw_center_text(font, Vector2(c.x, c.y - off), ConfigManager.get_bind_label("retro_p1", "up"), 13, key_col)
		_draw_center_text(font, Vector2(c.x, c.y + off), ConfigManager.get_bind_label("retro_p1", "down"), 13, key_col)
		_draw_center_text(font, Vector2(c.x - off, c.y), ConfigManager.get_bind_label("retro_p1", "left"), 13, key_col)
		_draw_center_text(font, Vector2(c.x + off, c.y), ConfigManager.get_bind_label("retro_p1", "right"), 13, key_col)
		var p2_dir := "%s: %s %s %s %s" % [ConfigManager.t("ctrl_p2", "P2"), ConfigManager.get_bind_label("retro_p2", "up"), ConfigManager.get_bind_label("retro_p2", "down"), ConfigManager.get_bind_label("retro_p2", "left"), ConfigManager.get_bind_label("retro_p2", "right")]
		_draw_center_text(font, Vector2(c.x, c.y + arm_len + 20.0), p2_dir, 12, Color(0.99, 0.78, 0.42))

	func _draw_round_btn(font: Font, c: Vector2, r: float, bg: Color, ring: Color, btn_lbl: String, key_lbl: String, key_offset: Vector2) -> void:
		draw_circle(c, r + 3.0, ring)
		draw_circle(c, r, bg)
		_draw_center_text(font, c, btn_lbl, 16, Color.WHITE)
		var pill_c := c + key_offset
		var pw := maxf(48.0, font.get_string_size(key_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14.0)
		_box(Rect2(pill_c.x - pw * 0.5, pill_c.y - 12.0, pw, 24.0), Color(0.22, 0.25, 0.31), 6, Color(0.55, 0.60, 0.70), 1)
		_draw_center_text(font, pill_c, key_lbl, 12, Color(0.98, 0.96, 0.72))

	func _draw_dendy(font: Font, center: Vector2) -> void:
		var body := Rect2(center.x - 270.0, center.y - 102.0, 540.0, 204.0)
		_box(body, Color(0.84, 0.81, 0.75), 14, Color(0.45, 0.42, 0.38), 3)
		var inner := Rect2(body.position + Vector2(18, 22), Vector2(body.size.x - 36, body.size.y - 40))
		_box(inner, Color(0.16, 0.16, 0.19), 8)
		_box(Rect2(center.x - 88.0, inner.position.y + 8.0, 176.0, 26.0), Color(0.60, 0.14, 0.16), 4)
		_draw_center_text(font, Vector2(center.x, inner.position.y + 21.0), "DENDY / NES", 13, Color(0.98, 0.92, 0.82))

		_draw_dpad(font, Vector2(center.x - 165.0, center.y + 6.0), 48.0, 32.0, Color(0.26, 0.27, 0.31), Color(0.98, 0.96, 0.72))

		_box(Rect2(center.x - 74.0, center.y + 20.0, 148.0, 44.0), Color(0.76, 0.74, 0.70), 8)
		_box(Rect2(center.x - 62.0, center.y + 34.0, 52.0, 16.0), Color(0.18, 0.18, 0.20), 8)
		_box(Rect2(center.x + 10.0, center.y + 34.0, 52.0, 16.0), Color(0.18, 0.18, 0.20), 8)
		_draw_center_text(font, Vector2(center.x - 36.0, center.y + 8.0), "SELECT", 11, Color(0.95, 0.75, 0.75))
		_draw_center_text(font, Vector2(center.x + 36.0, center.y + 8.0), "START", 11, Color(0.95, 0.75, 0.75))
		_draw_center_text(font, Vector2(center.x - 36.0, center.y + 78.0), ConfigManager.get_bind_label("retro_p1", "select"), 12, Color(0.98, 0.96, 0.72))
		_draw_center_text(font, Vector2(center.x + 36.0, center.y + 78.0), ConfigManager.get_bind_label("retro_p1", "start"), 12, Color(0.98, 0.96, 0.72))

		_draw_round_btn(font, Vector2(center.x + 126.0, center.y + 18.0), 25.0, Color(0.80, 0.16, 0.18), Color(0.82, 0.80, 0.76), "B", ConfigManager.get_bind_label("retro_p1", "b"), Vector2(0, 46))
		_draw_round_btn(font, Vector2(center.x + 196.0, center.y + 18.0), 25.0, Color(0.80, 0.16, 0.18), Color(0.82, 0.80, 0.76), "A", ConfigManager.get_bind_label("retro_p1", "a"), Vector2(0, 46))

	func _draw_sega(font: Font, center: Vector2) -> void:
		var body := Rect2(center.x - 292.0, center.y - 108.0, 584.0, 216.0)
		_box(body, Color(0.14, 0.15, 0.18), 86, Color(0.32, 0.34, 0.40), 3)
		_box(Rect2(center.x - 256.0, center.y - 82.0, 512.0, 164.0), Color(0.10, 0.11, 0.13), 68)
		_draw_center_text(font, Vector2(center.x, center.y - 68.0), "SEGA 6-BUTTON", 13, Color(0.76, 0.82, 0.95))

		var dc := Vector2(center.x - 172.0, center.y + 6.0)
		draw_circle(dc, 58.0, Color(0.20, 0.21, 0.25))
		_draw_dpad(font, dc, 44.0, 28.0, Color(0.28, 0.30, 0.36), Color(0.98, 0.96, 0.72))

		_box(Rect2(center.x - 42.0, center.y - 42.0, 84.0, 24.0), Color(0.26, 0.28, 0.33), 12)
		_draw_center_text(font, Vector2(center.x, center.y - 30.0), "MODE", 11, Color.WHITE)
		_draw_center_text(font, Vector2(center.x, center.y - 6.0), ConfigManager.get_bind_label("retro_p1", "select"), 12, Color(0.98, 0.96, 0.72))

		_box(Rect2(center.x - 46.0, center.y + 18.0, 92.0, 28.0), Color(0.28, 0.30, 0.36), 14, Color(0.55, 0.58, 0.66), 1)
		_draw_center_text(font, Vector2(center.x, center.y + 32.0), "START", 12, Color.WHITE)
		_draw_center_text(font, Vector2(center.x, center.y + 62.0), ConfigManager.get_bind_label("retro_p1", "start"), 12, Color(0.98, 0.96, 0.72))

		_draw_round_btn(font, Vector2(center.x + 104.0, center.y - 26.0), 17.0, Color(0.32, 0.35, 0.42), Color(0.50, 0.54, 0.62), "X", ConfigManager.get_bind_label("retro_p1", "x"), Vector2(0, -34))
		_draw_round_btn(font, Vector2(center.x + 156.0, center.y - 40.0), 17.0, Color(0.32, 0.35, 0.42), Color(0.50, 0.54, 0.62), "Y", ConfigManager.get_bind_label("retro_p1", "y"), Vector2(0, -34))
		_draw_round_btn(font, Vector2(center.x + 208.0, center.y - 48.0), 17.0, Color(0.32, 0.35, 0.42), Color(0.50, 0.54, 0.62), "Z", ConfigManager.get_bind_label("retro_p1", "z"), Vector2(0, -34))

		_draw_round_btn(font, Vector2(center.x + 106.0, center.y + 32.0), 22.0, Color(0.20, 0.22, 0.27), Color(0.62, 0.66, 0.76), "A", ConfigManager.get_bind_label("retro_p1", "b"), Vector2(0, 42))
		_draw_round_btn(font, Vector2(center.x + 162.0, center.y + 18.0), 22.0, Color(0.20, 0.22, 0.27), Color(0.62, 0.66, 0.76), "B", ConfigManager.get_bind_label("retro_p1", "a"), Vector2(0, 42))
		_draw_round_btn(font, Vector2(center.x + 218.0, center.y + 8.0), 22.0, Color(0.20, 0.22, 0.27), Color(0.62, 0.66, 0.76), "C", ConfigManager.get_bind_label("retro_p1", "c"), Vector2(0, 42))
