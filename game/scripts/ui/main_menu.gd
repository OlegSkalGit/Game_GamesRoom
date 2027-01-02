extends CanvasLayer

signal new_game_requested
signal resume_requested
signal save_game_requested
signal load_game_requested
signal load_slot_requested(save_id: String)
signal weather_changed(mode: int)
signal time_settings_changed

const GFX_PRESET_NAMES: Array[String] = ["Low", "Medium", "High", "Ultra"]
# Presets control only existing visible graphics settings (no hidden settings).
const GFX_PRESETS: Array[Dictionary] = [
	{
		"render_scale": 0.60, "antialiasing": 0, "shadows": 0,
		"tree_density": 0.55, "foliage_density": 0.50,
		"view_distance": 0.45, "lod_detail": 0.35, "terrain_detail": 0,
		"gi_quality": 0, "ssao_quality": 0, "ssil_quality": 0,
		"ssr_quality": 0, "volumetric_fog": 0, "glow_quality": 0,
		"god_rays": 0, "clouds_quality": 0
	},
	{
		"render_scale": 0.75, "antialiasing": 1, "shadows": 1,
		"tree_density": 1.0, "foliage_density": 1.0,
		"view_distance": 0.65, "lod_detail": 0.55, "terrain_detail": 0,
		"gi_quality": 0, "ssao_quality": 0, "ssil_quality": 0,
		"ssr_quality": 0, "volumetric_fog": 0, "glow_quality": 1,
		"god_rays": 1, "clouds_quality": 1
	},
	{
		"render_scale": 1.00, "antialiasing": 3, "shadows": 3,
		"tree_density": 1.25, "foliage_density": 1.25,
		"view_distance": 1.05, "lod_detail": 1.00, "terrain_detail": 1,
		"gi_quality": 2, "ssao_quality": 1, "ssil_quality": 1,
		"ssr_quality": 1, "volumetric_fog": 1, "glow_quality": 2,
		"god_rays": 1, "clouds_quality": 2
	},
	{
		"render_scale": 1.25, "antialiasing": 5, "shadows": 4,
		"tree_density": 1.60, "foliage_density": 1.60,
		"view_distance": 1.50, "lod_detail": 1.50, "terrain_detail": 2,
		"gi_quality": 3, "ssao_quality": 2, "ssil_quality": 2,
		"ssr_quality": 2, "volumetric_fog": 2, "glow_quality": 2,
		"god_rays": 2, "clouds_quality": 2
	}
]

var is_game_started: bool = false

var _backdrop: ColorRect
var _center_hbox: HBoxContainer
var _nav_panel: PanelContainer
var _sub_panel: PanelContainer
var _settings_tabs: HBoxContainer
var _sub_scroll: ScrollContainer
var _sub_vbox: VBoxContainer
var _sub_title: Label

var _btn_game: Button
var _btn_play: Button
var _btn_resume: Button
var _btn_save: Button
var _btn_load: Button
var _btn_settings: Button
var _confirm_overlay: ColorRect
var _confirm_title: Label
var _confirm_body: Label
var _confirm_yes_btn: Button
var _confirm_no_btn: Button
var _confirm_cb: Callable
var _btn_tab_display: Button
var _btn_tab_graphics: Button
var _btn_tab_controls: Button
var _btn_quit: Button

var _active_tab: String = ""

# Live UI refs for Graphics & Display (weather & day/night use OptionButton combos)
var _sld_scale: HSlider
var _sld_aa: HSlider
var _sld_shadows: HSlider
var _sld_dist: HSlider
var _sld_lod_detail: HSlider
var _sld_trees: HSlider
var _sld_foliage: HSlider
var _sld_terrain_detail: HSlider
var _sld_gi: HSlider
var _sld_ssao: HSlider
var _sld_ssil: HSlider
var _sld_ssr: HSlider
var _sld_fog: HSlider
var _sld_glow: HSlider
var _sld_god_rays: HSlider
var _sld_clouds: HSlider
var _chk_retro_video: CheckButton
var _chk_retro_audio: CheckButton
var _sld_day_dur: HSlider
var _sld_vol: HSlider
var _gfx_slider_updaters: Array[Callable] = []

var _opt_preset: OptionButton
var _opt_weather: OptionButton
var _opt_time: OptionButton
var _opt_res: OptionButton
var _opt_win_mode: OptionButton
var _opt_vsync: OptionButton
var _opt_fps: OptionButton
var _opt_lang: OptionButton
var _chk_show_fps: CheckButton
var _settings_footer: VBoxContainer
var _btn_apply: Button
var _cfg_path_lbl: Label
var _lbl_title: Label
var _lbl_sub: Label
var _lbl_controls_hint: Label
var _res_list: Array[Vector2i] = []

var _pending_gfx: Dictionary = {}
var _pending_disp: Dictionary = {}
var _pending_audio: Dictionary = {}
var _pending_controls: Dictionary = {}
var _pending_gamepad: Dictionary = {}
var _pending_joy_controls: Dictionary = {}
var _pending_active: bool = false
var _controls_subtab: String = "kbd"
var _rebind_target: Dictionary = {}
var _rebind_btns: Dictionary = {}
var _gp_status_lbl: Label


func is_rebinding() -> bool:
	return not _rebind_target.is_empty()


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	ConfigManager.language_changed.connect(_refresh_language_texts)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	open_menu()


func _exit_tree() -> void:
	if ConfigManager.language_changed.is_connected(_refresh_language_texts):
		ConfigManager.language_changed.disconnect(_refresh_language_texts)
	if Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.disconnect(_on_joy_connection_changed)


func _on_joy_connection_changed(_dev: int, _connected: bool) -> void:
	if visible and _active_tab == "controls" and _controls_subtab == "joy":
		_update_gp_status_label()
		_refresh_joy_rebind_buttons()


func open_menu() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_pending_active = false
	_sync_pending_from_config()
	if _active_tab == "" or _active_tab == "game":
		_open_subtab("game")
	elif _active_tab == "graphics":
		_sync_graphics_controls()
	elif _active_tab == "display":
		_sync_display_controls()


func close_menu() -> void:
	visible = false
	_pending_active = false
	_active_tab = ""
	_rebind_target.clear()
	_sub_panel.visible = false
	if _confirm_overlay:
		_confirm_overlay.visible = false
	_confirm_cb = Callable()


func _sync_pending_from_config() -> void:
	_pending_gfx = ConfigManager.graphics.duplicate(true)
	_pending_disp = ConfigManager.display.duplicate(true)
	_pending_audio = ConfigManager.audio.duplicate(true)
	_pending_controls = ConfigManager.get_controls_copy()
	_pending_gamepad = ConfigManager.get_gamepad_copy()
	_pending_joy_controls = ConfigManager.get_joy_controls_copy()


func set_game_started(started: bool) -> void:
	is_game_started = started
	if visible and _active_tab == "game":
		_open_subtab("game")


func _make_panel_style(bg: Color, border: Color, radius: int = 12, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	return sb


func _make_button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb


func _style_button(btn: Button, primary: bool = false, danger: bool = false) -> void:
	var normal_bg := Color(0.08, 0.17, 0.14, 0.92)
	var hover_bg := Color(0.14, 0.28, 0.22, 0.98)
	var border := Color(0.82, 0.66, 0.28, 0.75)
	if primary:
		normal_bg = Color(0.13, 0.34, 0.22, 0.96)
		hover_bg = Color(0.18, 0.45, 0.28, 1.0)
		border = Color(0.95, 0.78, 0.34, 0.95)
	elif danger:
		normal_bg = Color(0.28, 0.09, 0.09, 0.92)
		hover_bg = Color(0.42, 0.13, 0.13, 0.98)
		border = Color(0.86, 0.38, 0.32, 0.85)
	btn.add_theme_stylebox_override("normal", _make_button_style(normal_bg, border))
	btn.add_theme_stylebox_override("hover", _make_button_style(hover_bg, Color(1.0, 0.86, 0.42, 1.0)))
	btn.add_theme_stylebox_override("pressed", _make_button_style(hover_bg.darkened(0.18), border))
	btn.add_theme_stylebox_override("focus", _make_button_style(hover_bg, border))
	btn.add_theme_color_override("font_color", Color(0.97, 0.94, 0.86))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.78))
	btn.add_theme_font_size_override("font_size", 20)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.03, 0.05, 0.04, 0.62)
	add_child(_backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 64)
	margin.add_theme_constant_override("margin_right", 64)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_bottom", 48)
	add_child(margin)

	_center_hbox = HBoxContainer.new()
	_center_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_center_hbox.add_theme_constant_override("separation", 28)
	margin.add_child(_center_hbox)

	# Left Main Menu Navigation Panel
	_nav_panel = PanelContainer.new()
	_nav_panel.custom_minimum_size = Vector2(390, 560)
	_nav_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_nav_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.09, 0.08, 0.94), Color(0.84, 0.68, 0.28, 0.85), 16, 2))
	_center_hbox.add_child(_nav_panel)

	var nav_vbox := VBoxContainer.new()
	nav_vbox.add_theme_constant_override("separation", 14)
	_nav_panel.add_child(nav_vbox)

	_lbl_title = Label.new()
	_lbl_title.text = ConfigManager.t("app_title")
	_lbl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_title.add_theme_font_size_override("font_size", 32)
	_lbl_title.add_theme_color_override("font_color", Color(0.97, 0.82, 0.38))
	nav_vbox.add_child(_lbl_title)

	_lbl_sub = Label.new()
	_lbl_sub.text = ConfigManager.t("menu_subtitle")
	_lbl_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_sub.add_theme_font_size_override("font_size", 14)
	_lbl_sub.add_theme_color_override("font_color", Color(0.75, 0.82, 0.77))
	nav_vbox.add_child(_lbl_sub)

	var sep_top := HSeparator.new()
	nav_vbox.add_child(sep_top)

	# 1. TOP OF MENU: Game section (New Game / Resume / Quick Save / Quick Load)
	_btn_game = Button.new()
	_btn_game.text = ConfigManager.t("menu_section_game")
	_style_button(_btn_game, true, false)
	_btn_game.pressed.connect(func():
		AudioSfx.play_ui_click()
		_toggle_game_panel()
	)
	nav_vbox.add_child(_btn_game)

	# 2. Settings (Display, Graphics & Controls sub-tabs)
	_btn_settings = Button.new()
	_btn_settings.text = ConfigManager.t("menu_settings")
	_style_button(_btn_settings)
	_btn_settings.pressed.connect(func():
		AudioSfx.play_ui_click()
		_toggle_settings_panel()
	)
	nav_vbox.add_child(_btn_settings)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav_vbox.add_child(spacer)

	_lbl_controls_hint = Label.new()
	_lbl_controls_hint.text = ConfigManager.t("menu_controls_hint")
	_lbl_controls_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl_controls_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_controls_hint.add_theme_font_size_override("font_size", 12)
	_lbl_controls_hint.add_theme_color_override("font_color", Color(0.68, 0.74, 0.70))
	nav_vbox.add_child(_lbl_controls_hint)

	# 4. BOTTOM OF MENU: Quit
	_btn_quit = Button.new()
	_btn_quit.text = ConfigManager.t("menu_quit")
	_style_button(_btn_quit, false, true)
	_btn_quit.pressed.connect(func():
		AudioSfx.play_ui_click()
		ConfigManager.save_config()
		get_tree().quit()
	)
	nav_vbox.add_child(_btn_quit)

	# Right Settings Sub-panel
	_sub_panel = PanelContainer.new()
	_sub_panel.custom_minimum_size = Vector2(640, 640)
	_sub_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sub_panel.visible = false
	_sub_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.08, 0.07, 0.95), Color(0.84, 0.68, 0.28, 0.75), 16, 2))
	_center_hbox.add_child(_sub_panel)

	var sub_outer := VBoxContainer.new()
	sub_outer.add_theme_constant_override("separation", 12)
	_sub_panel.add_child(sub_outer)

	var header_row := HBoxContainer.new()
	sub_outer.add_child(header_row)

	_sub_title = Label.new()
	_sub_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub_title.add_theme_font_size_override("font_size", 24)
	_sub_title.add_theme_color_override("font_color", Color(0.97, 0.82, 0.38))
	header_row.add_child(_sub_title)

	var btn_close_sub := Button.new()
	btn_close_sub.text = "✕"
	_style_button(btn_close_sub)
	btn_close_sub.pressed.connect(func():
		AudioSfx.play_ui_click()
		_pending_active = false
		_active_tab = ""
		_sub_panel.visible = false
	)
	header_row.add_child(btn_close_sub)

	sub_outer.add_child(HSeparator.new())

	_settings_tabs = HBoxContainer.new()
	_settings_tabs.add_theme_constant_override("separation", 12)
	sub_outer.add_child(_settings_tabs)

	_btn_tab_display = Button.new()
	_btn_tab_display.text = ConfigManager.t("tab_display")
	_btn_tab_display.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_tab_display.pressed.connect(func():
		AudioSfx.play_ui_click()
		_open_subtab("display")
	)
	_settings_tabs.add_child(_btn_tab_display)

	_btn_tab_graphics = Button.new()
	_btn_tab_graphics.text = ConfigManager.t("tab_graphics")
	_btn_tab_graphics.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_tab_graphics.pressed.connect(func():
		AudioSfx.play_ui_click()
		_open_subtab("graphics")
	)
	_settings_tabs.add_child(_btn_tab_graphics)

	_btn_tab_controls = Button.new()
	_btn_tab_controls.text = ConfigManager.t("tab_controls")
	_btn_tab_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_tab_controls.pressed.connect(func():
		AudioSfx.play_ui_click()
		_open_subtab("controls")
	)
	_settings_tabs.add_child(_btn_tab_controls)

	_sub_scroll = ScrollContainer.new()
	_sub_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sub_outer.add_child(_sub_scroll)

	_sub_vbox = VBoxContainer.new()
	_sub_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sub_vbox.add_theme_constant_override("separation", 12)
	_sub_scroll.add_child(_sub_vbox)

	_settings_footer = VBoxContainer.new()
	_settings_footer.add_theme_constant_override("separation", 8)
	_settings_footer.visible = false
	sub_outer.add_child(_settings_footer)

	_settings_footer.add_child(HSeparator.new())
	_btn_apply = Button.new()
	_btn_apply.text = ConfigManager.t("disp_apply")
	_style_button(_btn_apply, true, false)
	_btn_apply.pressed.connect(func():
		AudioSfx.play_ui_click()
		_apply_settings()
	)
	_settings_footer.add_child(_btn_apply)

	_cfg_path_lbl = Label.new()
	_cfg_path_lbl.text = ConfigManager.t("disp_cfg_path") % ConfigManager.get_config_path()
	_cfg_path_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cfg_path_lbl.add_theme_font_size_override("font_size", 12)
	_cfg_path_lbl.add_theme_color_override("font_color", Color(0.65, 0.72, 0.68))
	_settings_footer.add_child(_cfg_path_lbl)

	# Confirmation modal overlay for Load & Delete actions inside Saves submenu
	_confirm_overlay = ColorRect.new()
	_confirm_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.color = Color(0.01, 0.02, 0.02, 0.72)
	_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_overlay.visible = false
	add_child(_confirm_overlay)

	var c_center := CenterContainer.new()
	c_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.add_child(c_center)

	var c_panel := PanelContainer.new()
	c_panel.custom_minimum_size = Vector2(460, 0)
	c_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.10, 0.09, 0.98), Color(0.92, 0.76, 0.34, 0.92), 14, 2))
	c_center.add_child(c_panel)

	var c_vbox := VBoxContainer.new()
	c_vbox.add_theme_constant_override("separation", 14)
	c_panel.add_child(c_vbox)

	_confirm_title = Label.new()
	_confirm_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_title.add_theme_font_size_override("font_size", 22)
	_confirm_title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.42))
	c_vbox.add_child(_confirm_title)

	_confirm_body = Label.new()
	_confirm_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_body.add_theme_font_size_override("font_size", 15)
	_confirm_body.add_theme_color_override("font_color", Color(0.86, 0.92, 0.88))
	c_vbox.add_child(_confirm_body)

	var c_btns := HBoxContainer.new()
	c_btns.add_theme_constant_override("separation", 14)
	c_vbox.add_child(c_btns)

	_confirm_yes_btn = Button.new()
	_confirm_yes_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_yes_btn.text = ConfigManager.t("confirm_yes")
	_style_button(_confirm_yes_btn, true, false)
	_confirm_yes_btn.pressed.connect(func():
		AudioSfx.play_ui_click()
		var cb := _confirm_cb
		_confirm_overlay.visible = false
		_confirm_cb = Callable()
		if cb.is_valid():
			cb.call()
	)
	c_btns.add_child(_confirm_yes_btn)

	_confirm_no_btn = Button.new()
	_confirm_no_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_no_btn.text = ConfigManager.t("confirm_no")
	_style_button(_confirm_no_btn, false, false)
	_confirm_no_btn.pressed.connect(func():
		AudioSfx.play_ui_click()
		_confirm_overlay.visible = false
		_confirm_cb = Callable()
	)
	c_btns.add_child(_confirm_no_btn)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not _rebind_target.is_empty():
		var kind := str(_rebind_target.get("kind", "kbd"))
		var sc := str(_rebind_target["scope"])
		var act := str(_rebind_target["action"])
		var vp := get_viewport()
		if kind == "joy":
			if event is InputEventKey:
				var jk := event as InputEventKey
				if vp: vp.set_input_as_handled()
				if jk.pressed and not jk.echo:
					if jk.physical_keycode == KEY_BACKSPACE or jk.physical_keycode == KEY_DELETE:
						if not _pending_joy_controls.has(sc): _pending_joy_controls[sc] = {}
						_pending_joy_controls[sc][act] = ""
						_rebind_target.clear()
						AudioSfx.play_ui_click()
						_refresh_joy_rebind_buttons()
					elif jk.physical_keycode == KEY_ESCAPE or jk.keycode == KEY_ESCAPE:
						_rebind_target.clear()
						AudioSfx.play_ui_click()
						_refresh_joy_rebind_buttons()
				return
			elif event is InputEventJoypadButton:
				var jb := event as InputEventJoypadButton
				if vp: vp.set_input_as_handled()
				if jb.pressed:
					if not _pending_joy_controls.has(sc): _pending_joy_controls[sc] = {}
					_pending_joy_controls[sc][act] = ConfigManager.encode_joy_button(jb.button_index)
					_rebind_target.clear()
					AudioSfx.play_ui_click()
					_refresh_joy_rebind_buttons()
				return
			elif event is InputEventJoypadMotion:
				var jm := event as InputEventJoypadMotion
				if absf(jm.axis_value) >= 0.55:
					if vp: vp.set_input_as_handled()
					if not _pending_joy_controls.has(sc): _pending_joy_controls[sc] = {}
					_pending_joy_controls[sc][act] = ConfigManager.encode_joy_axis(jm.axis, 1 if jm.axis_value > 0.0 else -1)
					_rebind_target.clear()
					AudioSfx.play_ui_click()
					_refresh_joy_rebind_buttons()
				return
		elif event is InputEventKey:
			var rk := event as InputEventKey
			if vp:
				vp.set_input_as_handled()
			if rk.pressed and not rk.echo:
				if rk.physical_keycode != KEY_ESCAPE and rk.keycode != KEY_ESCAPE:
					var enc := ConfigManager.encode_key_event(rk)
					if enc > 0:
						if not _pending_controls.has(sc):
							_pending_controls[sc] = {}
						_pending_controls[sc][act] = enc
				_rebind_target.clear()
				AudioSfx.play_ui_click()
				_refresh_rebind_buttons()
			return
	if _confirm_overlay and _confirm_overlay.visible and event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.physical_keycode == KEY_ESCAPE:
			AudioSfx.play_ui_click()
			_confirm_overlay.visible = false
			_confirm_cb = Callable()
			var vp := get_viewport()
			if vp:
				vp.set_input_as_handled()


func _refresh_language_texts() -> void:
	if _lbl_title: _lbl_title.text = ConfigManager.t("app_title")
	if _lbl_sub: _lbl_sub.text = ConfigManager.t("menu_subtitle")
	if _btn_game: _btn_game.text = ConfigManager.t("menu_section_game")
	if _btn_settings: _btn_settings.text = ConfigManager.t("menu_settings")
	if _lbl_controls_hint: _lbl_controls_hint.text = ConfigManager.t("menu_controls_hint")
	if _btn_quit: _btn_quit.text = ConfigManager.t("menu_quit")
	if _btn_tab_display: _btn_tab_display.text = ConfigManager.t("tab_display")
	if _btn_tab_graphics: _btn_tab_graphics.text = ConfigManager.t("tab_graphics")
	if _btn_tab_controls: _btn_tab_controls.text = ConfigManager.t("tab_controls")
	if _btn_apply: _btn_apply.text = ConfigManager.t("disp_apply")
	if _cfg_path_lbl: _cfg_path_lbl.text = ConfigManager.t("disp_cfg_path") % ConfigManager.get_config_path()
	if _confirm_yes_btn: _confirm_yes_btn.text = ConfigManager.t("confirm_yes")
	if _confirm_no_btn: _confirm_no_btn.text = ConfigManager.t("confirm_no")
	if _pending_active:
		_pending_disp["language"] = ConfigManager.get_current_language()
	if _sub_panel and _sub_panel.visible and _active_tab != "":
		_open_subtab(_active_tab)


func _toggle_game_panel() -> void:
	if _sub_panel.visible and _active_tab == "game":
		_pending_active = false
		_active_tab = ""
		_sub_panel.visible = false
		return
	_open_subtab("game")


func _toggle_settings_panel() -> void:
	if _sub_panel.visible and _active_tab != "game" and _active_tab != "saves":
		_pending_active = false
		_active_tab = ""
		_sub_panel.visible = false
		return
	_open_subtab("display")


func _clear_tab_widget_refs() -> void:
	_btn_play = null; _btn_resume = null; _btn_save = null; _btn_load = null
	_opt_res = null; _opt_win_mode = null; _opt_vsync = null; _opt_fps = null; _opt_lang = null; _chk_show_fps = null
	_sld_scale = null; _sld_aa = null; _sld_shadows = null; _sld_dist = null; _sld_lod_detail = null
	_sld_trees = null; _sld_foliage = null; _sld_terrain_detail = null
	_sld_gi = null; _sld_ssao = null; _sld_ssil = null; _sld_ssr = null; _sld_fog = null
	_sld_glow = null; _sld_god_rays = null; _sld_clouds = null
	_chk_retro_video = null; _chk_retro_audio = null
	_opt_preset = null; _opt_weather = null; _opt_time = null; _sld_day_dur = null; _sld_vol = null
	_gfx_slider_updaters.clear()
	_rebind_target.clear()
	_rebind_btns.clear()
	_gp_status_lbl = null


func _open_subtab(tab: String) -> void:
	var is_game_or_saves := (tab == "game" or tab == "saves")
	if is_game_or_saves:
		_pending_active = false
	elif not _pending_active:
		_sync_pending_from_config()
		_pending_active = true
	_active_tab = tab
	_sub_panel.visible = true
	_settings_tabs.visible = not is_game_or_saves
	if _settings_footer:
		_settings_footer.visible = not is_game_or_saves
	_sub_title.text = ConfigManager.t("menu_saves_title") if tab == "saves" else (ConfigManager.t("menu_section_game") if tab == "game" else ConfigManager.t("settings_title"))
	_style_button(_btn_game, is_game_or_saves, false)
	_style_button(_btn_settings, not is_game_or_saves, false)
	_style_button(_btn_tab_display, tab == "display", false)
	_style_button(_btn_tab_graphics, tab == "graphics", false)
	_style_button(_btn_tab_controls, tab == "controls", false)
	for child in _sub_vbox.get_children():
		_sub_vbox.remove_child(child)
		child.queue_free()
	_clear_tab_widget_refs()
	if tab == "game":
		_build_game_panel()
	elif tab == "saves":
		_build_saves_panel()
	elif tab == "graphics":
		_build_graphics_panel()
	elif tab == "display":
		_build_display_panel()
	elif tab == "controls":
		_build_controls_panel()


func _build_game_panel() -> void:
	var saves := ConfigManager.list_saves()
	var has_save := (not saves.is_empty()) or ConfigManager.has_save()
	if is_game_started:
		_btn_resume = Button.new()
		_btn_resume.text = ConfigManager.t("menu_resume")
		_style_button(_btn_resume, true, false)
		_btn_resume.pressed.connect(func():
			AudioSfx.play_ui_click()
			close_menu()
			resume_requested.emit()
		)
		_sub_vbox.add_child(_btn_resume)

		_btn_save = Button.new()
		_btn_save.text = ConfigManager.t("menu_save_f5")
		_style_button(_btn_save, false, false)
		_btn_save.pressed.connect(func():
			AudioSfx.play_ui_click()
			save_game_requested.emit()
		)
		_sub_vbox.add_child(_btn_save)

		if has_save:
			_btn_load = Button.new()
			_btn_load.text = ConfigManager.t("menu_load_clean")
			_style_button(_btn_load, false, false)
			_btn_load.pressed.connect(func():
				AudioSfx.play_ui_click()
				_open_subtab("saves")
			)
			_sub_vbox.add_child(_btn_load)

		_sub_vbox.add_child(HSeparator.new())

	_btn_play = Button.new()
	_btn_play.text = ConfigManager.t("menu_new_game")
	_style_button(_btn_play, not is_game_started, false)
	_btn_play.pressed.connect(func():
		AudioSfx.play_ui_click()
		close_menu()
		new_game_requested.emit()
	)
	_sub_vbox.add_child(_btn_play)

	if not is_game_started and has_save:
		_btn_load = Button.new()
		_btn_load.text = ConfigManager.t("menu_load_clean")
		_style_button(_btn_load, true, false)
		_btn_load.pressed.connect(func():
			AudioSfx.play_ui_click()
			_open_subtab("saves")
		)
		_sub_vbox.add_child(_btn_load)

	var save_info := Label.new()
	save_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	save_info.add_theme_font_size_override("font_size", 13)
	if has_save:
		var ts := ConfigManager.get_save_timestamp()
		save_info.text = ConfigManager.t("menu_save_ready") % (ts if ts != "" else ConfigManager.get_saves_dir())
		save_info.add_theme_color_override("font_color", Color(0.62, 0.90, 0.72))
	else:
		save_info.text = ConfigManager.t("menu_no_save")
		save_info.add_theme_color_override("font_color", Color(0.68, 0.74, 0.70))
	_sub_vbox.add_child(save_info)


func _show_confirm_dialog(title: String, body: String, is_danger: bool, on_yes: Callable) -> void:
	if _confirm_overlay == null:
		return
	_confirm_title.text = title
	_confirm_body.text = body
	_confirm_yes_btn.text = ConfigManager.t("confirm_yes")
	_confirm_no_btn.text = ConfigManager.t("confirm_no")
	_style_button(_confirm_yes_btn, not is_danger, is_danger)
	_confirm_cb = on_yes
	_confirm_overlay.visible = true


func _make_scissors_icon() -> Control:
	var ic := Control.new()
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.draw.connect(func():
		var c := ic.size * 0.5
		var col := Color(0.96, 0.88, 0.84)
		# Crisp vector scissors blades & finger loops
		ic.draw_line(c + Vector2(-9, -9), c + Vector2(6, 7), col, 2.4, true)
		ic.draw_line(c + Vector2(9, -9), c + Vector2(-6, 7), col, 2.4, true)
		ic.draw_arc(c + Vector2(-6, 8), 4.2, 0.0, TAU, 16, col, 2.0, true)
		ic.draw_arc(c + Vector2(6, 8), 4.2, 0.0, TAU, 16, col, 2.0, true)
		ic.draw_circle(c + Vector2(0, -1), 1.8, col)
	)
	return ic


func _build_saves_panel() -> void:
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	_sub_vbox.add_child(top_bar)

	var btn_back := Button.new()
	btn_back.text = ConfigManager.t("menu_saves_back")
	_style_button(btn_back, false, false)
	btn_back.pressed.connect(func():
		AudioSfx.play_ui_click()
		_open_subtab("game")
	)
	top_bar.add_child(btn_back)

	var saves := ConfigManager.list_saves()
	var dir_lbl := Label.new()
	dir_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dir_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dir_lbl.add_theme_font_size_override("font_size", 12)
	dir_lbl.add_theme_color_override("font_color", Color(0.68, 0.78, 0.72))
	dir_lbl.text = ConfigManager.t("menu_saves_folder") % [saves.size(), ConfigManager.MAX_SAVE_SLOTS, ConfigManager.get_saves_dir()]
	top_bar.add_child(dir_lbl)

	if saves.is_empty():
		var emp := Label.new()
		emp.text = ConfigManager.t("menu_no_save")
		emp.add_theme_color_override("font_color", Color(0.68, 0.74, 0.70))
		_sub_vbox.add_child(emp)
		return

	for si: int in range(saves.size()):
		var sv: Dictionary = saves[si]
		var sid := str(sv["id"])
		var ts_txt := str(sv.get("saved_at", sid))
		var z_key := str(sv.get("zone", "zone_valley"))
		var z_txt := ConfigManager.t(z_key)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_sub_vbox.add_child(row)

		# Clicking anywhere on the save card opens Load Confirmation (no separate Load button)
		var card_btn := Button.new()
		card_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_btn.custom_minimum_size = Vector2(0, 106)
		card_btn.set_meta("save_id", sid)
		var norm_sb := _make_button_style(Color(0.08, 0.13, 0.11, 0.96), Color(0.84, 0.68, 0.28, 0.85 if si == 0 else 0.35))
		var hov_sb := _make_button_style(Color(0.14, 0.25, 0.20, 0.99), Color(1.0, 0.86, 0.42, 1.0))
		card_btn.add_theme_stylebox_override("normal", norm_sb)
		card_btn.add_theme_stylebox_override("hover", hov_sb)
		card_btn.add_theme_stylebox_override("pressed", _make_button_style(Color(0.10, 0.18, 0.14, 0.98), Color(1.0, 0.86, 0.42, 1.0)))
		card_btn.add_theme_stylebox_override("focus", hov_sb)
		card_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card_btn.pressed.connect(func():
			AudioSfx.play_ui_click()
			_show_confirm_dialog(
				ConfigManager.t("confirm_load_title"),
				ConfigManager.t("confirm_load_body") % [ts_txt, z_txt],
				false,
				func(): load_slot_requested.emit(sid)
			)
		)
		row.add_child(card_btn)

		var card_m := MarginContainer.new()
		card_m.set_anchors_preset(Control.PRESET_FULL_RECT)
		card_m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_m.add_theme_constant_override("margin_left", 8)
		card_m.add_theme_constant_override("margin_right", 8)
		card_m.add_theme_constant_override("margin_top", 8)
		card_m.add_theme_constant_override("margin_bottom", 8)
		card_btn.add_child(card_m)

		var inner_h := HBoxContainer.new()
		inner_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner_h.add_theme_constant_override("separation", 12)
		card_m.add_child(inner_h)

		var thumb := TextureRect.new()
		thumb.custom_minimum_size = Vector2(160, 90)
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var shot_p := str(sv.get("shot_path", ""))
		if shot_p != "" and FileAccess.file_exists(shot_p):
			var img := Image.load_from_file(shot_p)
			if img != null and not img.is_empty():
				thumb.texture = ImageTexture.create_from_image(img)
		inner_h.add_child(thumb)

		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_col.add_theme_constant_override("separation", 4)
		inner_h.add_child(info_col)

		var title_l := Label.new()
		title_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_l.text = ("★ " if si == 0 else "#%d  " % (si + 1)) + ts_txt
		title_l.add_theme_font_size_override("font_size", 15)
		title_l.add_theme_color_override("font_color", Color(0.98, 0.86, 0.42) if si == 0 else Color(0.88, 0.94, 0.90))
		info_col.add_child(title_l)

		var sub_l := Label.new()
		sub_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sub_l.text = "%s  •  %d %s" % [z_txt, int(sv.get("chips", 0)), ConfigManager.t("hud_chips_word")]
		sub_l.add_theme_font_size_override("font_size", 13)
		sub_l.add_theme_color_override("font_color", Color(0.68, 0.84, 0.76))
		info_col.add_child(sub_l)

		# Right-side Scissors Icon button -> Delete Confirmation modal
		var btn_del := Button.new()
		btn_del.custom_minimum_size = Vector2(54, 106)
		btn_del.set_meta("delete_id", sid)
		btn_del.tooltip_text = ConfigManager.t("menu_save_del_btn")
		_style_button(btn_del, false, true)
		btn_del.add_child(_make_scissors_icon())
		btn_del.pressed.connect(func():
			AudioSfx.play_ui_click()
			_show_confirm_dialog(
				ConfigManager.t("confirm_del_title"),
				ConfigManager.t("confirm_del_body") % [ts_txt, z_txt],
				true,
				func():
					ConfigManager.delete_save(sid)
					_open_subtab("saves")
			)
		)
		row.add_child(btn_del)


func _style_bind_btn(btn: Button, listening: bool, duplicate_warn: bool) -> void:
	var bg := Color(0.28, 0.22, 0.08, 0.98) if listening else (Color(0.28, 0.16, 0.08, 0.95) if duplicate_warn else Color(0.08, 0.15, 0.13, 0.96))
	var bd := Color(1.0, 0.86, 0.32, 1.0) if listening else (Color(0.96, 0.62, 0.24, 0.95) if duplicate_warn else Color(0.76, 0.64, 0.30, 0.72))
	var sb := _make_panel_style(bg, bd, 6, 2 if listening else 1)
	sb.content_margin_left = 8; sb.content_margin_right = 8
	sb.content_margin_top = 4; sb.content_margin_bottom = 4
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", _make_panel_style(bg.lightened(0.10), Color(1.0, 0.88, 0.44), 6, 1))
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("focus", sb)
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", Color(1.0, 0.94, 0.68) if listening else Color(0.96, 0.96, 0.88))
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _get_pending_bind(scope: String, action: String) -> int:
	if _pending_controls.has(scope) and (_pending_controls[scope] as Dictionary).has(action):
		return int(_pending_controls[scope][action])
	return ConfigManager.get_bind(scope, action)


func _refresh_rebind_buttons() -> void:
	var groups := [
		["main"],
		["minigame_p1", "minigame_p2"],
		["retro_p1", "retro_p2"],
	]
	var dup_keys: Dictionary = {}
	for grp in groups:
		var counts: Dictionary = {}
		for sc: String in grp:
			if not ConfigManager.DEFAULT_CONTROLS.has(sc):
				continue
			for act: String in (ConfigManager.DEFAULT_CONTROLS[sc] as Dictionary).keys():
				var kv := _get_pending_bind(sc, act)
				counts[kv] = int(counts.get(kv, 0)) + 1
		for sc: String in grp:
			if not ConfigManager.DEFAULT_CONTROLS.has(sc):
				continue
			for act: String in (ConfigManager.DEFAULT_CONTROLS[sc] as Dictionary).keys():
				var kv := _get_pending_bind(sc, act)
				if int(counts.get(kv, 0)) > 1:
					dup_keys[sc + "." + act] = true
	for bk: String in _rebind_btns.keys():
		var btn: Button = _rebind_btns[bk]
		if not is_instance_valid(btn):
			continue
		var parts := bk.split(".")
		var sc := parts[0]
		var act := parts[1]
		var listening := (not _rebind_target.is_empty() and str(_rebind_target["scope"]) == sc and str(_rebind_target["action"]) == act)
		btn.text = ConfigManager.t("ctrl_press_key", "...") if listening else ConfigManager.format_bind(_get_pending_bind(sc, act))
		_style_bind_btn(btn, listening, dup_keys.has(bk))


func _make_bind_button(scope: String, action: String, min_w: float) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(min_w, 32)
	btn.clip_text = true
	var bk := scope + "." + action
	_rebind_btns[bk] = btn
	btn.pressed.connect(func():
		AudioSfx.play_ui_click()
		if not _rebind_target.is_empty() and str(_rebind_target["scope"]) == scope and str(_rebind_target["action"]) == action:
			_rebind_target.clear()
		else:
			_rebind_target = {"scope": scope, "action": action}
		_refresh_rebind_buttons()
	)
	return btn


func _add_ctrl_header(title_text: String, p1_lbl: String = "", p2_lbl: String = "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var cat_lbl := Label.new()
	cat_lbl.text = title_text
	cat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cat_lbl.add_theme_font_size_override("font_size", 17)
	cat_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.36))
	row.add_child(cat_lbl)
	if p1_lbl != "":
		var l1 := Label.new()
		l1.text = p1_lbl
		l1.custom_minimum_size.x = 148
		l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l1.add_theme_font_size_override("font_size", 13)
		l1.add_theme_color_override("font_color", Color(0.55, 0.94, 0.76))
		row.add_child(l1)
	if p2_lbl != "":
		var l2 := Label.new()
		l2.text = p2_lbl
		l2.custom_minimum_size.x = 148
		l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l2.add_theme_font_size_override("font_size", 13)
		l2.add_theme_color_override("font_color", Color(0.99, 0.78, 0.42))
		row.add_child(l2)
	_sub_vbox.add_child(row)


func _get_pending_joy_bind(scope: String, action: String) -> String:
	if _pending_joy_controls.has(scope) and (_pending_joy_controls[scope] as Dictionary).has(action):
		return str(_pending_joy_controls[scope][action])
	return ConfigManager.get_joy_bind(scope, action)


func _pending_joy_profile_eff() -> String:
	var p := str(_pending_gamepad.get("profile", ConfigManager.gamepad.get("profile", "auto")))
	if p != "auto":
		return p
	var connected := Input.get_connected_joypads()
	if not connected.is_empty():
		return ConfigManager.detect_joypad_profile(int(connected[0]))
	return "xbox"


func _refresh_joy_rebind_buttons() -> void:
	var prof := _pending_joy_profile_eff()
	var groups := [["main"], ["minigame_p1"], ["minigame_p2"], ["retro_p1"], ["retro_p2"]]
	var dup_keys: Dictionary = {}
	for grp in groups:
		var counts: Dictionary = {}
		for sc: String in grp:
			if not ConfigManager.DEFAULT_JOY_CONTROLS.has(sc):
				continue
			for act: String in (ConfigManager.DEFAULT_JOY_CONTROLS[sc] as Dictionary).keys():
				var bs := _get_pending_joy_bind(sc, act)
				if bs != "":
					counts[bs] = int(counts.get(bs, 0)) + 1
		for sc: String in grp:
			if not ConfigManager.DEFAULT_JOY_CONTROLS.has(sc):
				continue
			for act: String in (ConfigManager.DEFAULT_JOY_CONTROLS[sc] as Dictionary).keys():
				var bs := _get_pending_joy_bind(sc, act)
				if bs != "" and int(counts.get(bs, 0)) > 1:
					dup_keys[sc + "." + act] = true
	for bk: String in _rebind_btns.keys():
		var btn: Button = _rebind_btns[bk]
		if not is_instance_valid(btn):
			continue
		var parts := bk.split(".")
		var sc := parts[0]
		var act := parts[1]
		var listening := (not _rebind_target.is_empty() and str(_rebind_target.get("kind", "kbd")) == "joy" and str(_rebind_target["scope"]) == sc and str(_rebind_target["action"]) == act)
		btn.text = ConfigManager.t("ctrl_press_key", "...") if listening else ConfigManager.format_joy_bind(_get_pending_joy_bind(sc, act), prof)
		_style_bind_btn(btn, listening, dup_keys.has(bk))


func _make_joy_bind_button(scope: String, action: String, min_w: float) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(min_w, 32)
	btn.clip_text = true
	var bk := scope + "." + action
	_rebind_btns[bk] = btn
	btn.pressed.connect(func():
		AudioSfx.play_ui_click()
		if not _rebind_target.is_empty() and str(_rebind_target.get("kind", "kbd")) == "joy" and str(_rebind_target["scope"]) == scope and str(_rebind_target["action"]) == action:
			_rebind_target.clear()
		else:
			_rebind_target = {"kind": "joy", "scope": scope, "action": action}
		_refresh_joy_rebind_buttons()
	)
	return btn


func _update_gp_status_label() -> void:
	if not is_instance_valid(_gp_status_lbl):
		return
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		_gp_status_lbl.text = ConfigManager.t("gp_none_connected", "No gamepads connected")
		_gp_status_lbl.add_theme_color_override("font_color", Color(0.76, 0.72, 0.64))
	else:
		var parts: Array[String] = []
		for d in pads:
			var prof := ConfigManager.detect_joypad_profile(int(d)).to_upper()
			parts.append("#%d: %s (%s)" % [int(d) + 1, Input.get_joy_name(int(d)), prof])
		_gp_status_lbl.text = " • ".join(parts)
		_gp_status_lbl.add_theme_color_override("font_color", Color(0.55, 0.94, 0.76))


func _make_dev_option(setting_key: String, label_key: String) -> void:
	var opt := OptionButton.new()
	opt.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	opt.add_item(ConfigManager.t("gp_dev_auto", "Auto (Kbd + Pad)"), -1)
	opt.add_item(ConfigManager.t("ctrl_dev_kbd", "Keyboard"), -2)
	for i in range(4):
		opt.add_item(ConfigManager.t("gp_pad_num", "Gamepad %d") % (i + 1), i)
	var cur := int(_pending_gamepad.get(setting_key, -1))
	for idx in range(opt.item_count):
		if opt.get_item_id(idx) == cur:
			opt.selected = idx
			break
	opt.item_selected.connect(func(_idx: int):
		AudioSfx.play_ui_click()
		_pending_gamepad[setting_key] = opt.get_selected_id()
	)
	_add_row(ConfigManager.t(label_key), opt)


func _build_controls_panel() -> void:
	if _pending_controls.is_empty():
		_pending_controls = ConfigManager.get_controls_copy()
	if _pending_gamepad.is_empty():
		_pending_gamepad = ConfigManager.get_gamepad_copy()
	if _pending_joy_controls.is_empty():
		_pending_joy_controls = ConfigManager.get_joy_controls_copy()
	_rebind_btns.clear()
	_rebind_target.clear()

	# Keyboard / Gamepad sub-tabs
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	var btn_kbd := Button.new()
	btn_kbd.text = ConfigManager.t("ctrl_dev_kbd", "Keyboard")
	btn_kbd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_bind_btn(btn_kbd, _controls_subtab == "kbd", false)
	btn_kbd.pressed.connect(func():
		AudioSfx.play_ui_click()
		_controls_subtab = "kbd"
		_open_subtab("controls")
	)
	mode_row.add_child(btn_kbd)
	var btn_gp := Button.new()
	btn_gp.text = ConfigManager.t("ctrl_dev_gp", "Gamepad")
	btn_gp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_bind_btn(btn_gp, _controls_subtab == "joy", false)
	btn_gp.pressed.connect(func():
		AudioSfx.play_ui_click()
		_controls_subtab = "joy"
		_open_subtab("controls")
	)
	mode_row.add_child(btn_gp)
	_sub_vbox.add_child(mode_row)

	if _controls_subtab == "joy":
		_build_gamepad_subpanel()
		return

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	var tip_l := Label.new()
	tip_l.text = ConfigManager.t("ctrl_press_hint", "Click a key to rebind (Esc — cancel)")
	tip_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_l.add_theme_font_size_override("font_size", 13)
	tip_l.add_theme_color_override("font_color", Color(0.74, 0.84, 0.79))
	top_bar.add_child(tip_l)
	var btn_reset := Button.new()
	btn_reset.text = ConfigManager.t("ctrl_reset", "Reset to Defaults")
	_style_bind_btn(btn_reset, false, false)
	btn_reset.pressed.connect(func():
		AudioSfx.play_ui_click()
		_rebind_target.clear()
		_pending_controls = ConfigManager.DEFAULT_CONTROLS.duplicate(true)
		_refresh_rebind_buttons()
	)
	top_bar.add_child(btn_reset)
	_sub_vbox.add_child(top_bar)

	# 1. Main Game (editable)
	_add_ctrl_header(ConfigManager.t("ctrl_tab_main", "Main Game"))
	var main_rows := [
		["forward", ConfigManager.t("ctrl_act_up", "Forward / Up")],
		["back", ConfigManager.t("ctrl_act_down", "Back / Down")],
		["left", ConfigManager.t("ctrl_act_left", "Left")],
		["right", ConfigManager.t("ctrl_act_right", "Right")],
		["sprint", ConfigManager.t("ctrl_d_walk_sprint")],
		["jump", ConfigManager.t("ctrl_d_walk_jump")],
		["interact", ConfigManager.t("ctrl_d_walk_use")],
		["lantern", ConfigManager.t("ctrl_d_walk_flash")],
		["quests", ConfigManager.t("ctrl_d_walk_quest")],
		["camera", ConfigManager.t("ctrl_d_race_cam")],
		["reset", ConfigManager.t("ctrl_d_race_rst")],
		["save", ConfigManager.t("ctrl_d_walk_f5")],
		["load", ConfigManager.t("ctrl_d_walk_f9")],
	]
	for item in main_rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var dl := Label.new()
		dl.text = str(item[1])
		dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 14)
		dl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.89))
		row.add_child(dl)
		row.add_child(_make_bind_button("main", str(item[0]), 180.0))
		_sub_vbox.add_child(row)

	for info_pair in [
		[ConfigManager.t("ctrl_k_walk_look"), ConfigManager.t("ctrl_d_walk_look")],
		[ConfigManager.t("ctrl_k_bino_zoom"), ConfigManager.t("ctrl_d_bino_zoom")],
		[ConfigManager.t("ctrl_k_walk_esc"), ConfigManager.t("ctrl_d_walk_esc")],
	]:
		var irow := HBoxContainer.new()
		irow.add_theme_constant_override("separation", 10)
		var il := Label.new()
		il.text = "%s — %s" % [str(info_pair[0]), str(info_pair[1])]
		il.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		il.add_theme_font_size_override("font_size", 12)
		il.add_theme_color_override("font_color", Color(0.68, 0.76, 0.72))
		irow.add_child(il)
		_sub_vbox.add_child(irow)

	_sub_vbox.add_child(HSeparator.new())

	# 2. Minigames (P1 | P2)
	var p1_t := ConfigManager.t("ctrl_p1", "Player 1")
	var p2_t := ConfigManager.t("ctrl_p2", "Player 2")
	_add_ctrl_header(ConfigManager.t("ctrl_tab_mini", "Minigames"), p1_t, p2_t)
	var mini_rows := [
		["up", ConfigManager.t("ctrl_act_up", "Up")],
		["down", ConfigManager.t("ctrl_act_down", "Down")],
		["left", ConfigManager.t("ctrl_act_left", "Left")],
		["right", ConfigManager.t("ctrl_act_right", "Right")],
		["action", ConfigManager.t("ctrl_act_action", "Action")],
		["action_alt", ConfigManager.t("ctrl_act_action_alt", "Action (alt.)")],
	]
	for item in mini_rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var dl := Label.new()
		dl.text = str(item[1])
		dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dl.add_theme_font_size_override("font_size", 14)
		dl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.89))
		row.add_child(dl)
		row.add_child(_make_bind_button("minigame_p1", str(item[0]), 148.0))
		row.add_child(_make_bind_button("minigame_p2", str(item[0]), 148.0))
		_sub_vbox.add_child(row)

	_sub_vbox.add_child(HSeparator.new())

	# 3. Retro Games (P1 | P2)
	_add_ctrl_header(ConfigManager.t("ctrl_tab_retro", "Retro Games"), p1_t, p2_t)
	var retro_rows := [
		["up", ConfigManager.t("ctrl_act_up", "Up")],
		["down", ConfigManager.t("ctrl_act_down", "Down")],
		["left", ConfigManager.t("ctrl_act_left", "Left")],
		["right", ConfigManager.t("ctrl_act_right", "Right")],
		["b", "NES B / Sega A"],
		["a", "NES A / Sega B"],
		["c", "Sega C"],
		["x", "Sega X"],
		["y", "Sega Y"],
		["z", "Sega Z"],
		["select", "Select / Mode"],
		["start", "Start"],
	]
	for item in retro_rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var dl := Label.new()
		dl.text = str(item[1])
		dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dl.add_theme_font_size_override("font_size", 14)
		dl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.89))
		row.add_child(dl)
		row.add_child(_make_bind_button("retro_p1", str(item[0]), 148.0))
		row.add_child(_make_bind_button("retro_p2", str(item[0]), 148.0))
		_sub_vbox.add_child(row)

	_refresh_rebind_buttons()


func _build_gamepad_subpanel() -> void:
	_gp_status_lbl = Label.new()
	_gp_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gp_status_lbl.add_theme_font_size_override("font_size", 13)
	_sub_vbox.add_child(_gp_status_lbl)
	_update_gp_status_label()

	var prof_row := HBoxContainer.new()
	prof_row.add_theme_constant_override("separation", 8)
	var prof_lbl := Label.new()
	prof_lbl.text = ConfigManager.t("gp_profile", "Gamepad Type")
	prof_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prof_lbl.add_theme_font_size_override("font_size", 14)
	prof_lbl.add_theme_color_override("font_color", Color(0.92, 0.93, 0.90))
	prof_row.add_child(prof_lbl)
	var opt_prof := OptionButton.new()
	opt_prof.custom_minimum_size.x = 165
	var prof_labels := [
		["auto", ConfigManager.t("gp_profile_auto", "Auto")],
		["xbox", "Xbox"],
		["ps", "PlayStation"],
		["nintendo", "Nintendo"],
		["sega", "Sega 6-Button"],
		["generic", ConfigManager.t("gp_profile_generic", "Generic / Custom")],
	]
	var cur_prof := str(_pending_gamepad.get("profile", "auto"))
	for i in range(prof_labels.size()):
		opt_prof.add_item(str(prof_labels[i][1]), i)
		opt_prof.set_item_metadata(i, str(prof_labels[i][0]))
		if str(prof_labels[i][0]) == cur_prof:
			opt_prof.selected = i
	opt_prof.item_selected.connect(func(idx: int):
		AudioSfx.play_ui_click()
		_pending_gamepad["profile"] = str(opt_prof.get_item_metadata(idx))
		_refresh_joy_rebind_buttons()
	)
	prof_row.add_child(opt_prof)
	var btn_preset := Button.new()
	btn_preset.text = ConfigManager.t("gp_apply_preset", "Apply Preset")
	_style_bind_btn(btn_preset, false, false)
	btn_preset.pressed.connect(func():
		AudioSfx.play_ui_click()
		var p := str(_pending_gamepad.get("profile", "auto"))
		var eff := _pending_joy_profile_eff() if p == "auto" else p
		ConfigManager.apply_joy_profile_to_dict(_pending_joy_controls, eff)
		_refresh_joy_rebind_buttons()
	)
	prof_row.add_child(btn_preset)
	_sub_vbox.add_child(prof_row)

	_make_dev_option("main_device", "gp_dev_main")
	_make_dev_option("p1_device", "gp_dev_p1")
	_make_dev_option("p2_device", "gp_dev_p2")

	var sld_dz := _make_slider("gp_deadzone", 0.10, 0.60, 0.05, _fmt_pct, func(v: float): _pending_gamepad["deadzone"] = v)
	sld_dz.set_value_no_signal(float(_pending_gamepad.get("deadzone", 0.25)))
	var sld_ls := _make_slider("gp_look_sens", 0.8, 6.0, 0.2, func(v: float) -> String: return "%.1f" % v, func(v: float): _pending_gamepad["look_sens"] = v)
	sld_ls.set_value_no_signal(float(_pending_gamepad.get("look_sens", 2.4)))
	for cb in _gfx_slider_updaters:
		cb.call()

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	var tip_l := Label.new()
	tip_l.text = ConfigManager.t("gp_press_hint", "Press button or stick (Backspace — clear, Esc — cancel)")
	tip_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_l.add_theme_font_size_override("font_size", 12)
	tip_l.add_theme_color_override("font_color", Color(0.74, 0.84, 0.79))
	top_bar.add_child(tip_l)
	var btn_reset := Button.new()
	btn_reset.text = ConfigManager.t("ctrl_reset", "Reset Defaults")
	_style_bind_btn(btn_reset, false, false)
	btn_reset.pressed.connect(func():
		AudioSfx.play_ui_click()
		_rebind_target.clear()
		_pending_joy_controls = ConfigManager.DEFAULT_JOY_CONTROLS.duplicate(true)
		ConfigManager.apply_joy_profile_to_dict(_pending_joy_controls, _pending_joy_profile_eff())
		_refresh_joy_rebind_buttons()
	)
	top_bar.add_child(btn_reset)
	_sub_vbox.add_child(top_bar)

	_add_ctrl_header(ConfigManager.t("ctrl_tab_main", "Main Game"))
	var main_rows := [
		["forward", ConfigManager.t("ctrl_act_up", "Forward / Up")],
		["back", ConfigManager.t("ctrl_act_down", "Back / Down")],
		["left", ConfigManager.t("ctrl_act_left", "Left")],
		["right", ConfigManager.t("ctrl_act_right", "Right")],
		["sprint", ConfigManager.t("ctrl_d_walk_sprint")],
		["jump", ConfigManager.t("ctrl_d_walk_jump")],
		["interact", ConfigManager.t("ctrl_d_walk_use")],
		["lantern", ConfigManager.t("ctrl_d_walk_flash")],
		["quests", ConfigManager.t("ctrl_d_walk_quest")],
		["camera", ConfigManager.t("ctrl_d_race_cam")],
		["reset", ConfigManager.t("ctrl_d_race_rst")],
		["pause", ConfigManager.t("ctrl_d_walk_esc")],
		["save", ConfigManager.t("ctrl_d_walk_f5")],
		["load", ConfigManager.t("ctrl_d_walk_f9")],
	]
	for item in main_rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var dl := Label.new()
		dl.text = str(item[1])
		dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.add_theme_font_size_override("font_size", 14)
		dl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.89))
		row.add_child(dl)
		row.add_child(_make_joy_bind_button("main", str(item[0]), 180.0))
		_sub_vbox.add_child(row)

	_sub_vbox.add_child(HSeparator.new())
	var p1_t := ConfigManager.t("ctrl_p1", "Player 1")
	var p2_t := ConfigManager.t("ctrl_p2", "Player 2")
	_add_ctrl_header(ConfigManager.t("ctrl_tab_mini", "Minigames"), p1_t, p2_t)
	for item in [
		["up", ConfigManager.t("ctrl_act_up", "Up")],
		["down", ConfigManager.t("ctrl_act_down", "Down")],
		["left", ConfigManager.t("ctrl_act_left", "Left")],
		["right", ConfigManager.t("ctrl_act_right", "Right")],
		["action", ConfigManager.t("ctrl_act_action", "Action")],
		["action_alt", ConfigManager.t("ctrl_act_action_alt", "Action (alt.)")],
	]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var dl := Label.new()
		dl.text = str(item[1])
		dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dl.add_theme_font_size_override("font_size", 14)
		dl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.89))
		row.add_child(dl)
		row.add_child(_make_joy_bind_button("minigame_p1", str(item[0]), 148.0))
		row.add_child(_make_joy_bind_button("minigame_p2", str(item[0]), 148.0))
		_sub_vbox.add_child(row)

	_sub_vbox.add_child(HSeparator.new())
	_add_ctrl_header(ConfigManager.t("ctrl_tab_retro", "Retro Games"), p1_t, p2_t)
	for item in [
		["up", ConfigManager.t("ctrl_act_up", "Up")],
		["down", ConfigManager.t("ctrl_act_down", "Down")],
		["left", ConfigManager.t("ctrl_act_left", "Left")],
		["right", ConfigManager.t("ctrl_act_right", "Right")],
		["b", "NES B / Sega A"],
		["a", "NES A / Sega B"],
		["c", "Sega C"],
		["x", "Sega X"],
		["y", "Sega Y"],
		["z", "Sega Z"],
		["select", "Select / Mode"],
		["start", "Start"],
	]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var dl := Label.new()
		dl.text = str(item[1])
		dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dl.add_theme_font_size_override("font_size", 14)
		dl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.89))
		row.add_child(dl)
		row.add_child(_make_joy_bind_button("retro_p1", str(item[0]), 148.0))
		row.add_child(_make_joy_bind_button("retro_p2", str(item[0]), 148.0))
		_sub_vbox.add_child(row)

	_refresh_joy_rebind_buttons()


func _add_row(label_text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Color(0.92, 0.93, 0.90))
	row.add_child(lbl)
	control.custom_minimum_size.x = 240
	row.add_child(control)
	_sub_vbox.add_child(row)


func _make_slider(label_key: String, min_v: float, max_v: float, step_v: float, fmt_cb: Callable, on_changed: Callable, disabled: bool = false) -> HSlider:
	var sld := HSlider.new()
	sld.scrollable = false
	sld.min_value = min_v
	sld.max_value = max_v
	sld.step = step_v
	sld.editable = not disabled
	if disabled:
		sld.modulate = Color(0.60, 0.64, 0.62)
	sld.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var base_title := ConfigManager.t(label_key)
	_add_row(base_title, sld)
	var row_lbl := sld.get_parent().get_child(0) as Label
	var update_lbl := func() -> void:
		if is_instance_valid(row_lbl):
			row_lbl.text = "%s: %s" % [base_title, str(fmt_cb.call(sld.value))]
	_gfx_slider_updaters.append(update_lbl)
	sld.value_changed.connect(func(v: float):
		update_lbl.call()
		on_changed.call(v)
	)
	return sld


func _fmt_pct(v: float) -> String:
	return "%d%%" % roundi(v * 100.0)


func _fmt_list_name(v: float, key_prefix: String, fallback_arr: Array[String]) -> String:
	var idx := clampi(roundi(v), 0, fallback_arr.size() - 1)
	return ConfigManager.t("%s%d" % [key_prefix, idx], fallback_arr[idx])


func _make_combo(label_key: String, opt_keys_prefix: String, fallback_names: Array[String], on_selected: Callable) -> OptionButton:
	var opt := OptionButton.new()
	opt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	opt.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for i in range(fallback_names.size()):
		opt.add_item(ConfigManager.t("%s%d" % [opt_keys_prefix, i], fallback_names[i]))
	opt.item_selected.connect(func(idx: int):
		AudioSfx.play_ui_click()
		on_selected.call(idx)
	)
	_add_row(ConfigManager.t(label_key), opt)
	return opt


func _detect_gfx_preset(g: Dictionary) -> int:
	for i: int in range(GFX_PRESETS.size()):
		var preset: Dictionary = GFX_PRESETS[i]
		var matched := true
		for k in preset.keys():
			var pv: Variant = preset[k]
			var gv: Variant = g.get(k, pv)
			if pv is int:
				if roundi(float(gv)) != int(pv):
					matched = false
					break
			elif absf(float(gv) - float(pv)) > 0.01:
				matched = false
				break
		if matched:
			return i
	return GFX_PRESETS.size()


func _sync_preset_combo() -> void:
	if not is_instance_valid(_opt_preset):
		return
	var g := _pending_gfx if not _pending_gfx.is_empty() else ConfigManager.graphics
	var idx := _detect_gfx_preset(g)
	if _opt_preset.selected != idx:
		_opt_preset.selected = idx


func _apply_gfx_preset_to_pending(idx: int) -> void:
	if idx < 0 or idx >= GFX_PRESETS.size():
		return
	var preset: Dictionary = GFX_PRESETS[idx]
	for k in preset.keys():
		_pending_gfx[k] = preset[k]
	_sync_graphics_controls()


func _on_gfx_slider(v: float, key: String, is_int: bool) -> void:
	_pending_gfx[key] = roundi(v) if is_int else v
	_sync_preset_combo()


func _make_retro_toggle(label_key: String, cfg_key: String) -> CheckButton:
	var chk := CheckButton.new()
	var init_on := int(_pending_gfx.get(cfg_key, ConfigManager.graphics.get(cfg_key, 0))) > 0
	chk.button_pressed = init_on
	chk.text = ConfigManager.t("retro_enhanced", "Покращене") if init_on else ConfigManager.t("opt_off", "Вимкнено")
	chk.toggled.connect(func(on: bool):
		_pending_gfx[cfg_key] = 1 if on else 0
		chk.text = ConfigManager.t("retro_enhanced", "Покращене") if on else ConfigManager.t("opt_off", "Вимкнено")
	)
	_add_row(ConfigManager.t(label_key), chk)
	return chk


func _build_graphics_panel() -> void:
	_gfx_slider_updaters.clear()
	var compat := ConfigManager.is_compatibility_renderer()
	if compat:
		var info := Label.new()
		info.text = ConfigManager.t("gfx_compat_note")
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_font_size_override("font_size", 13)
		info.add_theme_color_override("font_color", Color(0.70, 0.85, 0.76))
		_sub_vbox.add_child(info)

	_opt_preset = _make_combo("gfx_preset", "preset_", GFX_PRESET_NAMES, _apply_gfx_preset_to_pending)
	_opt_preset.add_item(ConfigManager.t("preset_custom", "Custom"))
	_opt_preset.set_item_disabled(GFX_PRESET_NAMES.size(), true)

	_sld_scale = _make_slider("gfx_render_scale", 0.50, 1.50, 0.05, _fmt_pct, _on_gfx_slider.bind("render_scale", false))
	_sld_aa = _make_slider("gfx_aa", 0.0, float(ConfigManager.AA_NAMES.size() - 1), 1.0,
		func(v: float) -> String: return _fmt_list_name(v, "aa_", ConfigManager.AA_NAMES),
		_on_gfx_slider.bind("antialiasing", true))
	_sld_shadows = _make_slider("gfx_shadows", 0.0, float(ConfigManager.SHADOW_NAMES.size() - 1), 1.0,
		func(v: float) -> String: return _fmt_list_name(v, "sh_", ConfigManager.SHADOW_NAMES),
		_on_gfx_slider.bind("shadows", true))
	_sld_trees = _make_slider("gfx_trees", 0.40, 1.60, 0.05, _fmt_pct, _on_gfx_slider.bind("tree_density", false))
	_sld_foliage = _make_slider("gfx_foliage", 0.40, 1.60, 0.05, _fmt_pct, _on_gfx_slider.bind("foliage_density", false))
	_sld_dist = _make_slider("gfx_dist", 0.35, 1.50, 0.05, _fmt_pct, _on_gfx_slider.bind("view_distance", false))
	_sld_lod_detail = _make_slider("gfx_lod_detail", 0.25, 1.50, 0.05, _fmt_pct, _on_gfx_slider.bind("lod_detail", false))
	_sld_terrain_detail = _make_slider("gfx_terrain_detail", 0.0, 2.0, 1.0,
		func(v: float) -> String: return _fmt_list_name(v, "td_", ConfigManager.TERRAIN_DETAIL_NAMES),
		_on_gfx_slider.bind("terrain_detail", true))
	_sld_gi = _make_slider("gfx_sdfgi", 0.0, 3.0, 1.0,
		func(v: float) -> String: return _fmt_list_name(v, "q3_", ConfigManager.GI_QUALITY_NAMES),
		_on_gfx_slider.bind("gi_quality", true), compat)
	_sld_ssao = _make_slider("gfx_ssao", 0.0, 2.0, 1.0,
		func(v: float) -> String: return _fmt_list_name(v, "q2_", ConfigManager.QUALITY_2_NAMES),
		_on_gfx_slider.bind("ssao_quality", true), compat)
	_sld_ssil = _make_slider("gfx_ssil", 0.0, 2.0, 1.0,
		func(v: float) -> String: return _fmt_list_name(v, "q2_", ConfigManager.QUALITY_2_NAMES),
		_on_gfx_slider.bind("ssil_quality", true), compat)
	_sld_ssr = _make_slider("gfx_ssr", 0.0, 2.0, 1.0,
		func(v: float) -> String: return _fmt_list_name(v, "q2_", ConfigManager.QUALITY_2_NAMES),
		_on_gfx_slider.bind("ssr_quality", true), compat)
	_sld_fog = _make_slider("gfx_fog", 0.0, 2.0, 1.0,
		func(v: float) -> String: return _fmt_list_name(v, "q2_", ConfigManager.QUALITY_2_NAMES),
		_on_gfx_slider.bind("volumetric_fog", true), compat)
	_sld_glow = _make_slider("gfx_glow", 0.0, 2.0, 1.0,
		func(v: float) -> String: return _fmt_list_name(v, "q2_", ConfigManager.QUALITY_2_NAMES),
		_on_gfx_slider.bind("glow_quality", true))
	_sld_god_rays = _make_slider("gfx_god_rays", 0.0, 2.0, 1.0,
		func(v: float) -> String: return _fmt_list_name(v, "q2_", ConfigManager.QUALITY_2_NAMES),
		_on_gfx_slider.bind("god_rays", true), compat)
	_sld_clouds = _make_slider("gfx_clouds", 0.0, 2.0, 1.0,
		func(v: float) -> String: return _fmt_list_name(v, "q2_", ConfigManager.QUALITY_2_NAMES),
		_on_gfx_slider.bind("clouds_quality", true))
	_chk_retro_video = _make_retro_toggle("gfx_retro_video", "retro_video")
	_chk_retro_audio = _make_retro_toggle("gfx_retro_audio", "retro_audio")
	_opt_weather = _make_combo("gfx_weather", "w_", ConfigManager.WEATHER_MODE_NAMES,
		func(idx: int): _pending_gfx["weather_mode"] = idx)
	_opt_time = _make_combo("gfx_time", "t_", ConfigManager.TIME_MODE_NAMES,
		func(idx: int):
			_pending_gfx["day_time_mode"] = idx
			_sync_day_dur_enabled())
	_sld_day_dur = _make_slider("gfx_day_dur", 1.0, 60.0, 1.0,
		func(v: float) -> String: return ConfigManager.t("unit_min", "%d min") % roundi(v),
		func(v: float): _pending_gfx["day_duration_min"] = v)
	_sld_vol = _make_slider("gfx_volume", 0.0, 1.0, 0.05, _fmt_pct, func(v: float): _pending_audio["master_volume"] = v)

	_sync_graphics_controls()


func _sync_day_dur_enabled() -> void:
	if not is_instance_valid(_sld_day_dur) or not is_instance_valid(_opt_time):
		return
	var is_cycle: bool = (_opt_time.selected == 0)
	_sld_day_dur.editable = is_cycle
	_sld_day_dur.focus_mode = Control.FOCUS_ALL if is_cycle else Control.FOCUS_NONE
	_sld_day_dur.modulate = Color.WHITE if is_cycle else Color(0.58, 0.61, 0.60, 0.55)
	var row_lbl := _sld_day_dur.get_parent().get_child(0) as Label
	if is_instance_valid(row_lbl):
		row_lbl.modulate = Color.WHITE if is_cycle else Color(0.62, 0.65, 0.64, 0.55)


func _sync_graphics_controls() -> void:
	if _sld_scale == null:
		return
	var g := _pending_gfx if not _pending_gfx.is_empty() else ConfigManager.graphics
	var a := _pending_audio if not _pending_audio.is_empty() else ConfigManager.audio
	_sld_scale.set_value_no_signal(float(g.get("render_scale", 0.75)))
	_sld_aa.set_value_no_signal(float(g.get("antialiasing", 1)))
	_sld_shadows.set_value_no_signal(float(g.get("shadows", 1)))
	_sld_trees.set_value_no_signal(float(g.get("tree_density", 1.0)))
	_sld_foliage.set_value_no_signal(float(g.get("foliage_density", 1.0)))
	_sld_dist.set_value_no_signal(float(g.get("view_distance", 0.65)))
	_sld_lod_detail.set_value_no_signal(float(g.get("lod_detail", 0.55)))
	_sld_terrain_detail.set_value_no_signal(float(g.get("terrain_detail", 0)))
	_sld_gi.set_value_no_signal(float(g.get("gi_quality", 0)))
	_sld_ssao.set_value_no_signal(float(g.get("ssao_quality", 0)))
	_sld_ssil.set_value_no_signal(float(g.get("ssil_quality", 0)))
	_sld_ssr.set_value_no_signal(float(g.get("ssr_quality", 0)))
	_sld_fog.set_value_no_signal(float(g.get("volumetric_fog", 0)))
	_sld_glow.set_value_no_signal(float(g.get("glow_quality", 1)))
	_sld_god_rays.set_value_no_signal(float(g.get("god_rays", 1)))
	_sld_clouds.set_value_no_signal(float(g.get("clouds_quality", 1)))
	if _chk_retro_video != null:
		var rv_on := int(g.get("retro_video", 0)) > 0
		_chk_retro_video.set_pressed_no_signal(rv_on)
		_chk_retro_video.text = ConfigManager.t("retro_enhanced", "Покращене") if rv_on else ConfigManager.t("opt_off", "Вимкнено")
	if _chk_retro_audio != null:
		var ra_on := int(g.get("retro_audio", 0)) > 0
		_chk_retro_audio.set_pressed_no_signal(ra_on)
		_chk_retro_audio.text = ConfigManager.t("retro_enhanced", "Покращене") if ra_on else ConfigManager.t("opt_off", "Вимкнено")
	_opt_weather.selected = clampi(int(g.get("weather_mode", 0)), 0, ConfigManager.WEATHER_MODE_NAMES.size() - 1)
	_opt_time.selected = clampi(int(g.get("day_time_mode", 0)), 0, ConfigManager.TIME_MODE_NAMES.size() - 1)
	_sld_day_dur.set_value_no_signal(float(g.get("day_duration_min", 28.0)))
	_sld_vol.set_value_no_signal(float(a.get("master_volume", 0.8)))
	for cb in _gfx_slider_updaters:
		cb.call()
	_sync_day_dur_enabled()
	_sync_preset_combo()


func _build_display_panel() -> void:
	_opt_lang = OptionButton.new()
	var langs := ConfigManager.get_languages()
	for i in range(langs.size()):
		var entry: Dictionary = langs[i]
		_opt_lang.add_item(str(entry.get("name", entry.get("code", "en"))))
		_opt_lang.set_item_metadata(i, str(entry.get("code", "en")))
	_opt_lang.item_selected.connect(func(idx: int):
		AudioSfx.play_ui_click()
		_pending_disp["language"] = str(_opt_lang.get_item_metadata(idx))
	)
	_add_row(ConfigManager.t("disp_lang"), _opt_lang)

	_res_list = ConfigManager.RESOLUTIONS.duplicate()
	if DisplayServer.get_name() != "headless":
		var native := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
		if native.x >= 800 and native.y >= 600 and not _res_list.has(native):
			_res_list.append(native)
			_res_list.sort_custom(func(a: Vector2i, b: Vector2i): return a.x * a.y < b.x * b.y)

	_opt_res = OptionButton.new()
	for r in _res_list:
		_opt_res.add_item("%d x %d" % [r.x, r.y])
	_opt_res.item_selected.connect(func(idx: int):
		var sel_res := _res_list[clampi(idx, 0, _res_list.size() - 1)]
		_pending_disp["width"] = sel_res.x
		_pending_disp["height"] = sel_res.y
	)
	_add_row(ConfigManager.t("disp_res"), _opt_res)

	_opt_win_mode = OptionButton.new()
	for i in range(ConfigManager.WINDOW_MODE_NAMES.size()):
		_opt_win_mode.add_item(ConfigManager.t("win_%d" % i, ConfigManager.WINDOW_MODE_NAMES[i]))
	_opt_win_mode.item_selected.connect(func(idx: int):
		_sync_res_disabled()
		_pending_disp["window_mode"] = idx
	)
	_add_row(ConfigManager.t("disp_win_mode"), _opt_win_mode)

	_opt_vsync = OptionButton.new()
	var vsync_keys := ["opt_off", "opt_on", "vsync_2"]
	for i in range(ConfigManager.VSYNC_NAMES.size()):
		var k: String = vsync_keys[i] if i < vsync_keys.size() else "opt_off"
		_opt_vsync.add_item(ConfigManager.t(k, ConfigManager.VSYNC_NAMES[i]))
	_opt_vsync.item_selected.connect(func(idx: int):
		_sync_fps_disabled()
		_pending_disp["vsync"] = idx
	)
	_add_row(ConfigManager.t("disp_vsync"), _opt_vsync)

	_opt_fps = OptionButton.new()
	for f in [0, 30, 60, 120, 144, 240]:
		_opt_fps.add_item(ConfigManager.t("disp_fps_unlimited") if f == 0 else "%d FPS" % f, f)
	_opt_fps.item_selected.connect(func(_idx: int): _pending_disp["max_fps"] = _opt_fps.get_selected_id())
	_add_row(ConfigManager.t("disp_max_fps"), _opt_fps)

	_chk_show_fps = CheckButton.new()
	var init_fps := bool(_pending_disp.get("show_fps", ConfigManager.display.get("show_fps", false)))
	_chk_show_fps.text = ConfigManager.t("opt_on" if init_fps else "opt_off")
	_chk_show_fps.toggled.connect(func(on: bool):
		_pending_disp["show_fps"] = on
		if _chk_show_fps:
			_chk_show_fps.text = ConfigManager.t("opt_on" if on else "opt_off")
	)
	_add_row(ConfigManager.t("disp_show_fps"), _chk_show_fps)

	_sync_display_controls()


func _apply_settings() -> void:
	if is_instance_valid(_opt_weather): _pending_gfx["weather_mode"] = _opt_weather.selected
	if is_instance_valid(_opt_time): _pending_gfx["day_time_mode"] = _opt_time.selected
	if _opt_res != null and not _opt_res.disabled:
		var sel_res := _res_list[clampi(_opt_res.selected, 0, _res_list.size() - 1)]
		_pending_disp["width"] = sel_res.x
		_pending_disp["height"] = sel_res.y
	if _opt_win_mode != null: _pending_disp["window_mode"] = _opt_win_mode.selected
	if _opt_vsync != null: _pending_disp["vsync"] = _opt_vsync.selected
	if _opt_fps != null: _pending_disp["max_fps"] = _opt_fps.get_selected_id()
	if _chk_show_fps != null: _pending_disp["show_fps"] = _chk_show_fps.button_pressed
	if _opt_lang != null and _opt_lang.selected >= 0 and _opt_lang.selected < _opt_lang.item_count:
		_pending_disp["language"] = str(_opt_lang.get_item_metadata(_opt_lang.selected))

	var prev_weather := int(ConfigManager.graphics.get("weather_mode", 0))
	var prev_time := int(ConfigManager.graphics.get("day_time_mode", 0))
	var prev_dur := float(ConfigManager.graphics.get("day_duration_min", 28.0))
	var prev_lang := ConfigManager.get_current_language()

	for k in _pending_gfx.keys():
		ConfigManager.graphics[k] = _pending_gfx[k]
	for k in _pending_disp.keys():
		ConfigManager.display[k] = _pending_disp[k]
	for k in _pending_audio.keys():
		ConfigManager.audio[k] = _pending_audio[k]

	var new_lang := str(ConfigManager.display.get("language", prev_lang))
	ConfigManager.apply_controls_copy(_pending_controls)
	ConfigManager.apply_gamepad_copy(_pending_gamepad, _pending_joy_controls)
	ConfigManager.apply_all()
	var new_weather := int(ConfigManager.graphics.get("weather_mode", 0))
	if new_weather != prev_weather:
		weather_changed.emit(new_weather)
	if int(ConfigManager.graphics.get("day_time_mode", 0)) != prev_time or not is_equal_approx(float(ConfigManager.graphics.get("day_duration_min", 28.0)), prev_dur):
		time_settings_changed.emit()

	_sync_pending_from_config()
	ConfigManager.save_config()
	if new_lang != prev_lang:
		ConfigManager.set_language(new_lang, false)


func _sync_res_disabled() -> void:
	if _opt_res and _opt_win_mode:
		_opt_res.disabled = (_opt_win_mode.selected == 1)


func _sync_fps_disabled() -> void:
	if _opt_fps and _opt_vsync:
		_opt_fps.disabled = (_opt_vsync.selected != 0)


func _sync_display_controls() -> void:
	if _opt_res == null:
		return
	var d := _pending_disp if not _pending_disp.is_empty() else ConfigManager.display
	var cur := Vector2i(int(d.get("width", 1920)), int(d.get("height", 1080)))
	var idx := _res_list.find(cur)
	if idx < 0:
		idx = 0
	_opt_res.selected = idx
	_opt_win_mode.selected = clampi(int(d.get("window_mode", 0)), 0, ConfigManager.WINDOW_MODE_NAMES.size() - 1)
	_sync_res_disabled()
	_opt_vsync.selected = clampi(int(d.get("vsync", 1)), 0, ConfigManager.VSYNC_NAMES.size() - 1)
	_sync_fps_disabled()
	var fps_target := int(d.get("max_fps", 0))
	for i in range(_opt_fps.item_count):
		if _opt_fps.get_item_id(i) == fps_target:
			_opt_fps.selected = i
			break
	if _chk_show_fps:
		var show_on := bool(d.get("show_fps", false))
		_chk_show_fps.set_pressed_no_signal(show_on)
		_chk_show_fps.text = ConfigManager.t("opt_on" if show_on else "opt_off")
	if _opt_lang:
		var cur_lang := str(d.get("language", ConfigManager.get_current_language()))
		for i in range(_opt_lang.item_count):
			if str(_opt_lang.get_item_metadata(i)) == cur_lang:
				_opt_lang.selected = i
				break
