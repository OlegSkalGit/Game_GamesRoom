extends Node3D

const RaceCarScript := preload("res://scripts/player/race_car.gd")
const QuestMgrScript := preload("res://scripts/autoload/quest_manager.gd")
const IntroSplashScript := preload("res://scripts/ui/intro_splash.gd")
const RouletteOverlayScript := preload("res://scripts/ui/roulette_overlay.gd")
const GamesMapOverlayScript := preload("res://scripts/ui/games_map_overlay.gd")
const RetroConsoleOverlayScript := preload("res://scripts/ui/retro_console_overlay.gd")

var _world: WorldBuilder
var _player: PlayerController
var _race_car
var _quests
var _intro
var _menu: CanvasLayer
var _minigame_host: MinigameHost
var _retro_console

var _hud_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_lbl: Label
var _status_lbl: Label
var _fps_lbl: Label
var _fps_accum: float = 0.0
var _quest_hud_panel: PanelContainer
var _quest_hud_lbl: Label
var _sky_hud_panel: PanelContainer
var _sky_hud_lbl: Label
var _quest_journal_panel: PanelContainer
var _quest_journal_lbl: Label
var _race_hud_lbl: Label
var _race_banner_panel: PanelContainer
var _race_banner_lbl: Label
var _toast_panel: PanelContainer
var _toast_lbl: Label
var _toast_t: float = 0.0
var _portal_overlay: ColorRect

var _bino_layer: CanvasLayer
var _bino_ctrl: Control
var _bino_cam: Camera3D
var _in_binoculars: bool = false
var _bino_yaw: float = 1.25
var _bino_pitch: float = -0.10
var _bino_zoom: float = 4.0

var _is_driving: bool = false
var _in_buggy: bool = false
var _in_horse: bool = false
var _transitioning: bool = false
var _ufo_flight_runs: int = 0
var _saved_cam_tf: Transform3D
var _active_painting_id: String = ""
var _active_painting_is_casino: bool = true
var _return_to_games_map: bool = false
var _games_map_panel: PanelContainer
var _games_map_lbl: Label
var _games_map_title: Label
var _games_map_hint: Label
var _games_map_view
var _games_map_tab_btns: Array[Button] = []
var _games_map_close_btn: Button
var _quest_journal_title: Label
var _quest_journal_hint: Label
var _roulette_ui
var _roulette_cam: Camera3D
var _in_roulette: bool = false
var _active_roulette_bets: Dictionary = {}
var _labyrinth_entered_once: bool = false
var _last_altar_game_id: String = ""
var _was_deep_underground: bool = false
var _horror_flash: ColorRect
var _cached_pause_shot: Image


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var is_headless := (DisplayServer.get_name() == "headless")
	if not is_headless:
		AudioSfx.set_boot_muted(true)
	_intro = IntroSplashScript.new()
	_intro.name = "IntroSplash"
	_intro.process_mode = Node.PROCESS_MODE_ALWAYS
	_intro.set_loading(not is_headless)
	_intro.reveal_world_requested.connect(func():
		if is_instance_valid(_world):
			_world.visible = true
	)
	_intro.finished.connect(func():
		if is_instance_valid(_world):
			_world.visible = true
	)
	add_child(_intro)
	if not is_headless:
		await get_tree().process_frame
		await get_tree().process_frame

	_world = WorldBuilder.new()
	_world.name = "WorldBuilder"
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world)

	_player = PlayerController.new()
	_player.name = "Player"
	_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_player)

	if is_headless:
		_world.build_world(_player, false)
	else:
		await _world.build_world(_player, true)
	_player.set_casino_room(_world.casino_room)
	_player.reset_to_casino_spawn()
	_player.set_controls_active(false)

	_race_car = RaceCarScript.new()
	_race_car.name = "PlayerRaceCar"
	_race_car.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_race_car)
	_race_car.setup(_world.race_track)
	_race_car.exit_car_requested.connect(_exit_race)
	_race_car.hud_updated.connect(func(txt: String): if _race_hud_lbl: _race_hud_lbl.text = txt)
	_race_car.race_banner_updated.connect(_on_race_banner_updated)
	_race_car.race_completed.connect(_on_race_completed)

	_player.target_painting_changed.connect(_on_target_painting_changed)
	_player.interact_painting_requested.connect(_on_interact_painting_requested)
	_player.target_prop_changed.connect(_on_target_prop_changed)
	_player.interact_prop_requested.connect(_on_interact_prop_requested)
	_player.mark_wall_requested.connect(func():
		if _world and _world.labyrinth and _world.labyrinth.has_method("place_wall_mark_from_camera"):
			var prev_cnt: int = _world.labyrinth.get_wall_marks_count()
			if _world.labyrinth.place_wall_mark_from_camera(_player.get_camera()):
				if prev_cnt == 0:
					_show_toast(ConfigManager.t("toast_lab_mark"))
	)
	_player.world_boundary_triggered.connect(func(): _show_toast(ConfigManager.t("toast_world_boundary")))
	_player.cloud_landed.connect(func(cloud_idx: int):
		if _world and _world.sky_clouds:
			_world.sky_clouds.visit_cloud(cloud_idx)
	)
	_player.cloud_jumped.connect(func(cloud_idx: int):
		if _world and _world.sky_clouds:
			_world.sky_clouds.trigger_jump_puff(cloud_idx)
	)
	_player.ground_landed.connect(func():
		if _world:
			if _world.sky_clouds:
				_world.sky_clouds.reset_combo()
			_world.set_world_focus(_player, true)
			if _world.weather:
				_world.weather.sync_visuals_now(false)
		_refresh_quest_ui()
	)
	_player.hand_reach_triggered.connect(func():
		if _player and _player._targeted_prop_id == "" and _player._targeted_painting_id == "" and _player.global_position.y > 16.0:
			if _world and _world.sky_clouds and _player.get_camera():
				var cam := _player.get_camera()
				_world.sky_clouds.try_ring_nearest_bell(cam.global_position, -cam.global_transform.basis.z)
	)

	_quests = QuestMgrScript.new()
	_quests.state_changed.connect(_refresh_quest_ui)
	_sync_vault_door_state(false, true)
	_quests.quest_event.connect(func(msg: String, is_comp: bool):
		_show_toast(msg)
		if is_comp:
			AudioSfx.play_fanfare()
		else:
			AudioSfx.play_powerup()
	)
	if _world and _world.desert_manager:
		var dm := _world.desert_manager
		dm.set_quests(_quests)
		dm.toast_requested.connect(func(msg: String): _show_toast(msg))
		dm.chips_awarded.connect(func(amt: int): if _quests: _quests.add_chips(amt))
		dm.enter_asteroid_requested.connect(func(): _enter_asteroid_from_ufo())
		dm.desert_hub_changed.connect(func(_hid: String, hname: String): _show_toast(hname))
		if dm.get_buggy():
			dm.get_buggy().exit_requested.connect(_exit_buggy)
			dm.get_buggy().valley_entry_blocked.connect(func():
				_exit_buggy()
				_show_toast("В’їзд у центральну локацію на багі заборонено — автоматична висадка!")
			)
		if dm.get_horse():
			dm.get_horse().exit_requested.connect(_exit_horse)

	_build_hud()
	_build_binoculars()
	_refresh_quest_ui()

	if _world and _world.casino_room:
		_world.casino_room.slot_payout.connect(_on_slot_payout)
		_world.casino_room.roulette_spin_finished.connect(_on_roulette_spin_finished)
	if _world and _world.labyrinth:
		_world.labyrinth.teleport_triggered.connect(func():
			_flash_horror_overlay(Color(0.55, 0.16, 0.92, 0.65))
			_show_toast(ConfigManager.t("toast_lab_teleport"))
		)
		_world.labyrinth.teleport_shortcut.connect(func():
			_flash_horror_overlay(Color(0.22, 0.92, 0.62, 0.55))
			_show_toast(ConfigManager.t("toast_lab_shortcut"))
		)
		_world.labyrinth.clue_discovered.connect(func(cnt: int):
			_show_toast(ConfigManager.t("toast_lab_clue") % cnt)
		)
		_world.labyrinth.scare_pulse.connect(func():
			_flash_horror_overlay(Color(0.75, 0.04, 0.08, 0.42))
		)
		_world.labyrinth.dread_pulse.connect(func():
			_flash_horror_overlay(Color(0.32, 0.02, 0.04, 0.34))
		)
		_world.labyrinth.player_caught.connect(func():
			_flash_horror_overlay(Color(0.88, 0.04, 0.06, 0.85))
			_show_toast(ConfigManager.t("toast_lab_caught"))
		)
		_world.labyrinth.random_door_entered.connect(func():
			if _world and _player:
				_world.set_world_focus(_player, true)
				if _world.weather:
					_world.weather.sync_visuals_now(false)
			_flash_horror_overlay(Color(0.58, 0.20, 1.0, 0.68))
			_show_toast(ConfigManager.t("toast_lab_random_door"))
		)
		_world.labyrinth.lava_portal_entered.connect(_enter_lava_from_portal)
	if _world and _world.lava_realm:
		_world.lava_realm.lava_hazard_hit.connect(func(_reason: String):
			_flash_horror_overlay(Color(1.0, 0.22, 0.04, 0.78))
			_show_toast(ConfigManager.t("toast_lava_hazard"))
		)
		_world.lava_realm.exit_to_dungeon_requested.connect(_exit_lava_to_dungeon)
	if _world and _world.asteroid_realm:
		_world.asteroid_realm.abyss_fall_respawned.connect(func():
			_flash_horror_overlay(Color(0.28, 0.65, 1.0, 0.55))
			_show_toast(ConfigManager.t("toast_asteroid_abyss"))
		)
		_world.asteroid_realm.summit_reached.connect(func(bonus: int):
			if _quests:
				_quests.add_chips(bonus)
			_flash_horror_overlay(Color(1.0, 0.86, 0.26, 0.65))
			_show_toast(ConfigManager.t("toast_asteroid_summit") % bonus)
		)
	if _world and _world.sky_clouds:
		_world.sky_clouds.cloud_bonus_awarded.connect(func(_cloud_idx: int, bonus: int, vis_cnt: int, tot_cnt: int):
			if _quests:
				_quests.add_chips(bonus)
				if vis_cnt >= 5:
					_quests.record_step("sky_luna_park", "sky_visit_5")
			var combo: int = _world.sky_clouds.get_combo_multiplier()
			AudioSfx.play_cloud_bonus(combo)
			if combo >= 2:
				_show_toast(ConfigManager.t("toast_balloon_bonus") % [vis_cnt, tot_cnt, bonus, combo])
			else:
				_show_toast(ConfigManager.t("toast_cloud_bonus") % [vis_cnt, tot_cnt, bonus])
		)
		_world.sky_clouds.hoop_boost_triggered.connect(func(_hoop_idx: int, bonus: int):
			if _quests:
				_quests.add_chips(bonus)
				_quests.record_step("sky_luna_park", "sky_hoop")
			_show_toast(ConfigManager.t("toast_balloon_hoop") % bonus)
		)
		_world.sky_clouds.sky_bell_rung.connect(func(_bell_idx: int, bonus: int):
			if _quests:
				_quests.add_chips(bonus)
				_quests.record_step("sky_luna_park", "sky_bell")
			_show_toast(ConfigManager.t("toast_balloon_bell") % bonus)
		)
		_world.sky_clouds.beacon_activated.connect(func(b_idx: int, kind: String, bonus: int):
			if _quests:
				if bonus > 0:
					_quests.add_chips(bonus)
				_quests.record_step("sky_luna_park", "sky_beacon")
			if kind == "checkpoint":
				var alt_m := int(round(_world.sky_clouds.clouds[b_idx]["pos"].y)) if b_idx >= 0 and b_idx < _world.sky_clouds.clouds.size() else 0
				_show_toast(ConfigManager.t("toast_balloon_checkpoint") % [alt_m, bonus])
			elif kind == "firework":
				_show_toast(ConfigManager.t("toast_balloon_firework") % bonus)
			elif kind == "crown":
				_show_toast(ConfigManager.t("toast_crown_discovery") % 500)
		)

	_roulette_ui = RouletteOverlayScript.new()
	_roulette_ui.name = "RouletteOverlay"
	add_child(_roulette_ui)
	_roulette_ui.bet_placed.connect(_on_roulette_bet_placed)
	_roulette_ui.spin_requested.connect(_on_roulette_spin_requested)
	_roulette_ui.exit_requested.connect(_exit_roulette_game)

	_roulette_cam = Camera3D.new()
	_roulette_cam.name = "RouletteCamera"
	_roulette_cam.fov = 52.0
	_roulette_cam.current = false
	add_child(_roulette_cam)

	_minigame_host = MinigameHost.new()
	_minigame_host.name = "MinigameHost"
	_minigame_host.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_minigame_host)
	_minigame_host.exit_requested.connect(_on_minigame_exit_requested)

	_retro_console = RetroConsoleOverlayScript.new()
	_retro_console.name = "RetroConsoleOverlay"
	_retro_console.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_retro_console)
	_retro_console.exit_requested.connect(_exit_retro_console)

	var menu_script := load("res://scripts/ui/main_menu.gd") as GDScript
	_menu = menu_script.new()
	_menu.name = "MainMenu"
	add_child(_menu)
	_menu.visibility_changed.connect(_on_menu_visibility_changed)
	_menu.new_game_requested.connect(_on_new_game_requested)
	_menu.resume_requested.connect(_on_resume_requested)
	_menu.save_game_requested.connect(quick_save)
	_menu.load_game_requested.connect(quick_load)
	_menu.load_slot_requested.connect(func(sid: String): quick_load(sid))
	_menu.weather_changed.connect(_on_weather_changed)
	_menu.time_settings_changed.connect(_on_time_settings_changed)
	ConfigManager.language_changed.connect(_on_language_changed)

	if _world.weather:
		_world.weather.weather_state_changed.connect(_update_status_hud)
	_update_status_hud("")
	if not is_headless:
		# Let initial 3D + UI frames compile pipelines behind the static boot logo
		var stable_frames := 0
		for _wi in range(12):
			var t0 := Time.get_ticks_msec()
			await get_tree().process_frame
			var dt_ms := Time.get_ticks_msec() - t0
			if _wi >= 3 and dt_ms < 95:
				stable_frames += 1
				if stable_frames >= 2:
					break
			else:
				stable_frames = 0
		if is_instance_valid(_world) and is_instance_valid(_intro) and _intro.is_playing():
			_world.visible = false
		AudioSfx.set_boot_muted(false)
	if is_instance_valid(_intro):
		_intro.set_loading(false)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.layer = 10
	add_child(_hud_layer)

	# Painting interaction prompt
	_prompt_panel = PanelContainer.new()
	_prompt_panel.visible = false
	_prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_panel.offset_left = -280
	_prompt_panel.offset_right = 280
	_prompt_panel.offset_top = -125
	_prompt_panel.offset_bottom = -68
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.07, 0.88)
	sb.border_color = Color(0.92, 0.76, 0.30, 0.95)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18; sb.content_margin_right = 18
	sb.content_margin_top = 10; sb.content_margin_bottom = 10
	_prompt_panel.add_theme_stylebox_override("panel", sb)
	_hud_layer.add_child(_prompt_panel)

	_prompt_lbl = Label.new()
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_lbl.add_theme_font_size_override("font_size", 19)
	_prompt_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.76))
	_prompt_panel.add_child(_prompt_lbl)

	# Corner HUD status
	_status_lbl = Label.new()
	_status_lbl.position = Vector2(18, 14)
	_status_lbl.add_theme_font_size_override("font_size", 14)
	_status_lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 0.92, 0.88))
	_status_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	_status_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_status_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_status_lbl.visible = false
	_hud_layer.add_child(_status_lbl)

	# Top-right compact Quest Tracker Pill
	_quest_hud_panel = PanelContainer.new()
	_quest_hud_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_quest_hud_panel.offset_left = -410
	_quest_hud_panel.offset_right = -16
	_quest_hud_panel.offset_top = 12
	_quest_hud_panel.offset_bottom = 66
	_quest_hud_panel.add_theme_stylebox_override("panel", sb)
	_quest_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quest_hud_panel.visible = false
	_hud_layer.add_child(_quest_hud_panel)
	_quest_hud_lbl = Label.new()
	_quest_hud_lbl.add_theme_font_size_override("font_size", 13)
	_quest_hud_lbl.add_theme_color_override("font_color", Color(0.98, 0.94, 0.78))
	_quest_hud_panel.add_child(_quest_hud_lbl)

	# Top-center Sky Luna-Park & Comet Belt HUD Pill (altitude, combo multiplier & glide status)
	_sky_hud_panel = PanelContainer.new()
	_sky_hud_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_sky_hud_panel.offset_left = -310
	_sky_hud_panel.offset_right = 310
	_sky_hud_panel.offset_top = 10
	_sky_hud_panel.offset_bottom = 42
	_sky_hud_panel.add_theme_stylebox_override("panel", sb)
	_sky_hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_hud_panel.visible = false
	_hud_layer.add_child(_sky_hud_panel)
	_sky_hud_lbl = Label.new()
	_sky_hud_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sky_hud_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sky_hud_lbl.add_theme_font_size_override("font_size", 14)
	_sky_hud_lbl.add_theme_color_override("font_color", Color(0.76, 0.96, 1.0))
	_sky_hud_panel.add_child(_sky_hud_lbl)

	# Toggleable [Q] Quest Journal Overlay
	_quest_journal_panel = PanelContainer.new()
	_quest_journal_panel.set_anchors_preset(Control.PRESET_CENTER)
	_quest_journal_panel.offset_left = -330
	_quest_journal_panel.offset_right = 330
	_quest_journal_panel.offset_top = -265
	_quest_journal_panel.offset_bottom = 265
	var jsb := StyleBoxFlat.new()
	jsb.bg_color = Color(0.05, 0.06, 0.08, 0.95)
	jsb.border_color = Color(0.92, 0.76, 0.28)
	jsb.set_border_width_all(3); jsb.set_corner_radius_all(12)
	jsb.content_margin_left = 24; jsb.content_margin_right = 24
	jsb.content_margin_top = 18; jsb.content_margin_bottom = 18
	_quest_journal_panel.add_theme_stylebox_override("panel", jsb)
	_quest_journal_panel.visible = false
	_hud_layer.add_child(_quest_journal_panel)
	var jv := VBoxContainer.new()
	jv.add_theme_constant_override("separation", 10)
	_quest_journal_panel.add_child(jv)
	_quest_journal_title = Label.new()
	_quest_journal_title.text = ConfigManager.t("q_journal_title")
	_quest_journal_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quest_journal_title.add_theme_font_size_override("font_size", 22)
	_quest_journal_title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.34))
	jv.add_child(_quest_journal_title)
	_quest_journal_lbl = Label.new()
	_quest_journal_lbl.add_theme_font_size_override("font_size", 14)
	_quest_journal_lbl.add_theme_color_override("font_color", Color(0.90, 0.92, 0.88))
	_quest_journal_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_journal_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	jv.add_child(_quest_journal_lbl)
	_quest_journal_hint = Label.new()
	_quest_journal_hint.text = ConfigManager.t("q_journal_hint")
	_quest_journal_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quest_journal_hint.add_theme_font_size_override("font_size", 13)
	_quest_journal_hint.add_theme_color_override("font_color", Color(0.75, 0.82, 0.76))
	jv.add_child(_quest_journal_hint)

	# Interactive Games Directory Real Floorplan Map Overlay
	_games_map_panel = PanelContainer.new()
	_games_map_panel.set_anchors_preset(Control.PRESET_CENTER)
	_games_map_panel.offset_left = -580
	_games_map_panel.offset_right = 580
	_games_map_panel.offset_top = -345
	_games_map_panel.offset_bottom = 345
	_games_map_panel.add_theme_stylebox_override("panel", jsb)
	_games_map_panel.visible = false
	_hud_layer.add_child(_games_map_panel)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 8)
	_games_map_panel.add_child(mv)

	var map_hdr_row := HBoxContainer.new()
	map_hdr_row.add_theme_constant_override("separation", 8)
	mv.add_child(map_hdr_row)
	_games_map_title = Label.new()
	_games_map_title.text = ConfigManager.t("map_modal_title")
	_games_map_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_games_map_title.add_theme_font_size_override("font_size", 20)
	_games_map_title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.36))
	map_hdr_row.add_child(_games_map_title)

	_games_map_tab_btns.clear()
	for tab_spec: Array in [
		[-1, "map_tab_all", "Усі (45)"],
		[0, "map_tab_1f", "1-й поверх (20)"],
		[1, "map_tab_base", "Підвал (13)"],
		[2, "map_tab_attic", "Мансарда (12)"],
	]:
		var flt_val: int = int(tab_spec[0])
		var tb := Button.new()
		tb.text = ConfigManager.t(str(tab_spec[1]), str(tab_spec[2]))
		tb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tb.set_meta("map_filter", flt_val)
		tb.set_meta("map_key", str(tab_spec[1]))
		tb.set_meta("map_fb", str(tab_spec[2]))
		tb.pressed.connect(func():
			AudioSfx.play_ui_click()
			_set_games_map_filter(flt_val)
		)
		map_hdr_row.add_child(tb)
		_games_map_tab_btns.append(tb)

	_games_map_close_btn = Button.new()
	_games_map_close_btn.text = "✕"
	_games_map_close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_games_map_close_btn.pressed.connect(func(): _toggle_games_map())
	map_hdr_row.add_child(_games_map_close_btn)

	_games_map_lbl = Label.new()
	_games_map_lbl.text = ConfigManager.t("map_modal_hdr")
	_games_map_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_games_map_lbl.add_theme_font_size_override("font_size", 13)
	_games_map_lbl.add_theme_color_override("font_color", Color(0.76, 0.94, 0.82))
	mv.add_child(_games_map_lbl)

	_games_map_view = GamesMapOverlayScript.new()
	_games_map_view.custom_minimum_size = Vector2(1110, 520)
	_games_map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_games_map_view.game_selected.connect(_launch_game_from_map)
	_games_map_view.hovered_changed.connect(func(info_txt: String):
		if _games_map_lbl:
			_games_map_lbl.text = info_txt if info_txt != "" else ConfigManager.t("map_modal_hdr")
	)
	mv.add_child(_games_map_view)

	_games_map_hint = Label.new()
	_games_map_hint.text = ConfigManager.t("map_modal_hint_click", "Клікніть мишкою по будь-якій грі на карті, щоб запустити (зі збереженим прогресом)  |  [E] або [Esc] — закрити")
	_games_map_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_games_map_hint.add_theme_font_size_override("font_size", 13)
	_games_map_hint.add_theme_color_override("font_color", Color(0.75, 0.84, 0.78))
	mv.add_child(_games_map_hint)
	_set_games_map_filter(-1)

	# Bottom Racing HUD bar
	_race_hud_lbl = Label.new()
	_race_hud_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_race_hud_lbl.offset_left = -460
	_race_hud_lbl.offset_right = 460
	_race_hud_lbl.offset_top = -46
	_race_hud_lbl.offset_bottom = -14
	_race_hud_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_race_hud_lbl.add_theme_font_size_override("font_size", 16)
	_race_hud_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
	_race_hud_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_race_hud_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_race_hud_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_race_hud_lbl.visible = false
	_hud_layer.add_child(_race_hud_lbl)

	# Bold Center Countdown ("3 - 2 - 1 - РУШ!") / Lap / Finish Banner
	_race_banner_panel = PanelContainer.new()
	_race_banner_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_race_banner_panel.offset_left = -330
	_race_banner_panel.offset_right = 330
	_race_banner_panel.offset_top = 84
	_race_banner_panel.offset_bottom = 186
	_race_banner_panel.add_theme_stylebox_override("panel", jsb)
	_race_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_race_banner_panel.visible = false
	_hud_layer.add_child(_race_banner_panel)
	_race_banner_lbl = Label.new()
	_race_banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_race_banner_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_race_banner_lbl.add_theme_font_size_override("font_size", 32)
	_race_banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.32))
	_race_banner_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_race_banner_lbl.add_theme_constant_override("shadow_offset_x", 2)
	_race_banner_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_race_banner_panel.add_child(_race_banner_lbl)

	# Top floating fun-gadget notification toast
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_panel.offset_left = -280
	_toast_panel.offset_right = 280
	_toast_panel.offset_top = 48
	_toast_panel.offset_bottom = 96
	_toast_panel.add_theme_stylebox_override("panel", sb)
	_hud_layer.add_child(_toast_panel)
	_toast_lbl = Label.new()
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 18)
	_toast_lbl.add_theme_color_override("font_color", Color(1.0, 0.96, 0.72))
	_toast_panel.add_child(_toast_lbl)

	# Portal dissolve overlay on higher CanvasLayer
	var portal_layer := CanvasLayer.new()
	portal_layer.layer = 45
	add_child(portal_layer)
	_portal_overlay = ColorRect.new()
	_portal_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_portal_overlay.color = Color(0.06, 0.05, 0.04, 0.0)
	_portal_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portal_overlay.visible = false
	portal_layer.add_child(_portal_overlay)

	_horror_flash = ColorRect.new()
	_horror_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_horror_flash.color = Color(0.8, 0.05, 0.05, 0.0)
	_horror_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_horror_flash.visible = false
	portal_layer.add_child(_horror_flash)

	# Lightweight FPS Overlay (layer 60 so visible both in gameplay & Settings menu)
	var fps_layer := CanvasLayer.new()
	fps_layer.layer = 60
	add_child(fps_layer)
	_fps_lbl = Label.new()
	_fps_lbl.position = Vector2(18, 14)
	_fps_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps_lbl.add_theme_font_size_override("font_size", 15)
	_fps_lbl.add_theme_color_override("font_color", Color(0.62, 0.96, 0.54, 0.95))
	_fps_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_fps_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_fps_lbl.add_theme_constant_override("shadow_offset_y", 1)
	fps_layer.add_child(_fps_lbl)
	ConfigManager.display_changed.connect(_sync_fps_overlay)
	_sync_fps_overlay()


func _exit_tree() -> void:
	if ConfigManager.language_changed.is_connected(_on_language_changed):
		ConfigManager.language_changed.disconnect(_on_language_changed)
	if ConfigManager.display_changed.is_connected(_sync_fps_overlay):
		ConfigManager.display_changed.disconnect(_sync_fps_overlay)


func _build_binoculars() -> void:
	_bino_cam = Camera3D.new()
	_bino_cam.name = "BinocularsCamera"
	_bino_cam.position = Vector3(-20.1, 15.3, 0.0) # Right at West parapet edge overlooking valley, lakes & race track
	_bino_cam.far = 6500.0
	add_child(_bino_cam)

	_bino_layer = CanvasLayer.new()
	_bino_layer.layer = 16
	_bino_layer.visible = false
	add_child(_bino_layer)

	_bino_ctrl = Control.new()
	_bino_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bino_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bino_ctrl.draw.connect(_draw_bino_overlay)
	_bino_layer.add_child(_bino_ctrl)


func _draw_bino_overlay() -> void:
	if not is_instance_valid(_bino_ctrl):
		return
	var sz := _bino_ctrl.size
	if sz.x < 10.0 or sz.y < 10.0:
		return
	var cy := sz.y * 0.5
	var r := minf(sz.x * 0.255, sz.y * 0.42)
	var lx := sz.x * 0.5 - r * 0.74
	var rx := sz.x * 0.5 + r * 0.74
	var mask_col := Color(0.01, 0.01, 0.02, 0.95)

	# Smooth crisp twin-circle mask using exact vertical slices (ZERO polygon triangulation bugs!)
	var min_x := int(maxf(floor(lx - r), 0.0))
	var max_x := int(minf(ceil(rx + r), sz.x))
	if min_x > 0:
		_bino_ctrl.draw_rect(Rect2(0, 0, float(min_x), sz.y), mask_col)
	if max_x < int(sz.x):
		_bino_ctrl.draw_rect(Rect2(float(max_x), 0, sz.x - float(max_x), sz.y), mask_col)

	var step_x := 2
	var x := min_x
	while x < max_x:
		var xc := float(x) + 1.0
		var h_l := sqrt(maxf(0.0, r * r - (xc - lx) * (xc - lx)))
		var h_r := sqrt(maxf(0.0, r * r - (xc - rx) * (xc - rx)))
		var h_open := maxf(h_l, h_r)
		var y_top := maxf(0.0, cy - h_open)
		var y_bot := minf(sz.y, cy + h_open)
		if y_top > 0.0:
			_bino_ctrl.draw_rect(Rect2(float(x), 0.0, float(step_x) + 0.5, y_top), mask_col)
		if y_bot < sz.y:
			_bino_ctrl.draw_rect(Rect2(float(x), y_bot, float(step_x) + 0.5, sz.y - y_bot), mask_col)
		x += step_x

	_bino_ctrl.draw_arc(Vector2(lx, cy), r, 0.0, TAU, 64, Color(0.18, 0.20, 0.22), 5.0)
	_bino_ctrl.draw_arc(Vector2(rx, cy), r, 0.0, TAU, 64, Color(0.18, 0.20, 0.22), 5.0)

	# Center optical rangefinder crosshairs
	var mid := sz * 0.5
	_bino_ctrl.draw_line(mid - Vector2(36, 0), mid - Vector2(10, 0), Color(0.32, 0.96, 0.68, 0.85), 1.5)
	_bino_ctrl.draw_line(mid + Vector2(10, 0), mid + Vector2(36, 0), Color(0.32, 0.96, 0.68, 0.85), 1.5)
	_bino_ctrl.draw_line(mid - Vector2(0, 36), mid - Vector2(0, 10), Color(0.32, 0.96, 0.68, 0.85), 1.5)
	_bino_ctrl.draw_line(mid + Vector2(0, 10), mid + Vector2(0, 36), Color(0.32, 0.96, 0.68, 0.85), 1.5)

	var f := ConfigManager.get_ui_font()
	_bino_ctrl.draw_string(f, Vector2(24, sz.y - 26), ConfigManager.t("bino_hud") % _bino_zoom, HORIZONTAL_ALIGNMENT_CENTER, sz.x - 48, 16, Color(0.95, 0.96, 0.82))


func _refresh_quest_ui() -> void:
	if _quests == null:
		return
	if _quest_hud_lbl:
		var pref_q := ""
		if _player and (_player.global_position.y >= 20.0 or _player.is_sky_airborne()):
			pref_q = "sky_luna_park"
		_quest_hud_lbl.text = _quests.get_hud_summary(pref_q)
	if _quest_journal_lbl:
		_quest_journal_lbl.text = _quests.format_journal_text()


func _is_casino_indoors(p: Vector3) -> bool:
	var in_main_floors := absf(p.x) < 20.5 and absf(p.z) < 9.5 and p.y >= 1.5 and p.y < 12.8
	var in_mansard := p.x > -12.0 and p.x < 19.8 and absf(p.z) < 7.8 and p.y >= 12.8 and p.y < 18.6
	return in_main_floors or in_mansard


func _sync_modal_controls(modal_open: bool) -> void:
	if _player == null or _is_driving or _in_roulette or _in_binoculars or _minigame_host.is_active() or (_retro_console and _retro_console.is_active()):
		return
	if _menu and _menu.visible:
		return
	_player.set_controls_active(not modal_open)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if modal_open else Input.MOUSE_MODE_CAPTURED


func _toggle_quest_journal() -> void:
	if _quest_journal_panel == null:
		return
	_quest_journal_panel.visible = not _quest_journal_panel.visible
	if _quest_journal_panel.visible and _games_map_panel:
		_games_map_panel.visible = false
	_refresh_quest_ui()
	_sync_modal_controls(_quest_journal_panel.visible)
	AudioSfx.play_switch()


func _set_games_map_filter(flt: int) -> void:
	if _games_map_view:
		_games_map_view.set_floor_filter(flt)
	for tb: Button in _games_map_tab_btns:
		if not is_instance_valid(tb):
			continue
		var active := (int(tb.get_meta("map_filter", -1)) == flt)
		tb.modulate = Color(1.0, 0.94, 0.56) if active else Color(0.82, 0.86, 0.84)


func _launch_game_from_map(game_id: String) -> void:
	if _transitioning or _minigame_host.is_active() or (_retro_console and _retro_console.is_active()):
		return
	if _games_map_panel:
		_games_map_panel.visible = false
	_open_minigame_world(game_id, null, false, true)


func _toggle_games_map() -> void:
	if _games_map_panel == null:
		return
	if _games_map_lbl:
		_games_map_lbl.text = ConfigManager.t("map_modal_hdr")
	if _games_map_view and not _games_map_panel.visible:
		_games_map_view.refresh_map()
	_games_map_panel.visible = not _games_map_panel.visible
	if _games_map_panel.visible and _quest_journal_panel:
		_quest_journal_panel.visible = false
	if _quests and _games_map_panel.visible:
		_quests.record_any("games_map")
	_sync_modal_controls(_games_map_panel.visible)
	AudioSfx.play_switch()


func _flash_horror_overlay(col: Color) -> void:
	if _horror_flash == null:
		return
	_horror_flash.color = col
	_horror_flash.visible = true
	var tw := create_tween()
	tw.tween_property(_horror_flash, "color:a", 0.0, 0.72)
	tw.finished.connect(func(): if is_instance_valid(_horror_flash): _horror_flash.visible = false)


func _show_toast(msg: String) -> void:
	if _toast_lbl and _toast_panel:
		_toast_lbl.text = msg
		_toast_panel.visible = true
		_toast_t = 3.0


func _sync_fps_overlay() -> void:
	if _fps_lbl == null:
		return
	var on := bool(ConfigManager.display.get("show_fps", false))
	_fps_lbl.visible = on
	if on:
		_fps_lbl.text = ConfigManager.t("fps_overlay") % int(round(Engine.get_frames_per_second()))


func _update_status_hud(_unused: String) -> void:
	if _status_lbl == null or _world == null or _world.weather == null:
		return
	_status_lbl.text = ConfigManager.t("hud_status") % [_world.weather.get_weather_label(), _world.weather.get_time_label()]


func _on_language_changed() -> void:
	if _quest_journal_title:
		_quest_journal_title.text = ConfigManager.t("q_journal_title")
	if _quest_journal_hint:
		_quest_journal_hint.text = ConfigManager.t("q_journal_hint")
	if _games_map_title:
		_games_map_title.text = ConfigManager.t("map_modal_title")
	if _games_map_hint:
		_games_map_hint.text = ConfigManager.t("map_modal_hint_click", "Клікніть мишкою по будь-якій грі на карті, щоб запустити (зі збереженим прогресом)  |  [E] або [Esc] — закрити")
	for tb: Button in _games_map_tab_btns:
		if is_instance_valid(tb):
			tb.text = ConfigManager.t(str(tb.get_meta("map_key", "")), str(tb.get_meta("map_fb", "")))
	if _games_map_lbl:
		_games_map_lbl.text = ConfigManager.t("map_modal_hdr")
	if _games_map_view:
		_games_map_view.refresh_map()
	_refresh_quest_ui()
	_sync_fps_overlay()
	_update_status_hud("")
	if _bino_ctrl and _in_binoculars:
		_bino_ctrl.queue_redraw()


func _process(delta: float) -> void:
	if _fps_lbl and _fps_lbl.visible:
		_fps_accum += delta
		if _fps_accum >= 0.25:
			_fps_accum = 0.0
			_fps_lbl.text = ConfigManager.t("fps_overlay") % int(round(Engine.get_frames_per_second()))

	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0 and _toast_panel:
			_toast_panel.visible = false

	if _in_binoculars and _bino_cam:
		var pan_spd := delta * (1.2 / maxf(_bino_zoom * 0.45, 1.0))
		if ConfigManager.is_main_held("left"): _bino_yaw += pan_spd
		if ConfigManager.is_main_held("right"): _bino_yaw -= pan_spd
		if ConfigManager.is_main_held("forward"): _bino_pitch = clampf(_bino_pitch + pan_spd, -0.95, 0.65)
		if ConfigManager.is_main_held("back"): _bino_pitch = clampf(_bino_pitch - pan_spd, -0.95, 0.65)
		var b_rs := ConfigManager.get_joy_right_stick("main")
		if b_rs.length_squared() > 0.001:
			_bino_yaw -= b_rs.x * pan_spd * 1.4
			_bino_pitch = clampf(_bino_pitch - b_rs.y * pan_spd * 1.4, -0.95, 0.65)
		var b_z := ConfigManager.get_joy_trigger("main", true) - ConfigManager.get_joy_trigger("main", false)
		if absf(b_z) > 0.05:
			_bino_zoom = clampf(_bino_zoom + b_z * delta * 6.0, 2.0, 14.0)
			if _bino_ctrl: _bino_ctrl.queue_redraw()
		_bino_cam.rotation = Vector3(_bino_pitch, _bino_yaw, 0.0)
		_bino_cam.fov = clampf(72.0 / _bino_zoom, 5.0, 38.0)

	if _world and _world.weather and _player:
		var focus_node: Node3D = _race_car if (_is_driving and _race_car) else (_world.desert_manager.get_buggy() if (_in_buggy and _world.desert_manager) else (_world.desert_manager.get_horse() if (_in_horse and _world.desert_manager) else _player))
		var p: Vector3 = focus_node.global_position
		if _is_driving and _race_car:
			RenderingServer.global_shader_parameter_set(&"sgt_player_position", p)
		if _quests and _menu and not _menu.visible:
			if not _is_driving and p.y < 4.5 and absf(p.x) < 20.0 and absf(p.z) < 9.0:
				if p.x >= -6.8 and p.x < 5.2:
					_quests.record_step("explorer_basement", "exhibition")
				elif p.x < -6.8 and p.z < 0.0:
					_quests.record_step("explorer_basement", "cellar")
				elif p.x < -6.8 and p.z >= 0.0:
					_quests.record_step("explorer_basement", "vault")
			elif _is_driving and _race_car and _world.race_track:
				if _race_car.is_airborne():
					_quests.record_step("stunt_driver", "jump")
				var r_sp: Dictionary = _world.race_track.sample_at_s(_race_car.get_track_s())
				if not r_sp.is_empty() and bool(r_sp.get("is_loop", false)):
					_quests.record_step("stunt_driver", "loop")

		var in_val_main := DesertMath.is_in_valley_box(p.x, p.z)
		if _world.desert_manager and _player:
			_player.set_in_desert_tunnel((not in_val_main) and _world.desert_manager.is_player_underground_desert(p))
		var deep_underground := in_val_main and p.y < -6.0
		var in_labyrinth := deep_underground and p.y >= -36.0
		if deep_underground:
			var just_entered_ug := not _was_deep_underground
			_was_deep_underground = true
			if in_labyrinth and (just_entered_ug or not _labyrinth_entered_once):
				if _player and not _player.is_lantern_on():
					_player.set_lantern_enabled(true)
			if in_labyrinth and not _labyrinth_entered_once:
				_labyrinth_entered_once = true
				_show_toast(ConfigManager.t("toast_lab_enter"))
			if _status_lbl:
				if p.y < -36.0:
					_status_lbl.text = ConfigManager.t("hud_lava_status")
				elif _world.labyrinth:
					_status_lbl.text = ConfigManager.t("lab_hud") % _world.labyrinth.get_clues_found()
		elif _was_deep_underground:
			_was_deep_underground = false
			if _player and _player.is_lantern_on() and _world.weather and not _world.weather.is_dark_time():
				_player.set_lantern_enabled(false)
			_update_status_hud("")
		var indoors := 1.0 if (_is_casino_indoors(p) or deep_underground) else 0.0
		var d_w := Vector2(p.x + 68.0, p.z + 28.0).length() - 36.0
		var d_e := Vector2(p.x - 72.0, p.z - 34.0).length() - 40.0
		var d_s := Vector2(p.x - 25.5, p.z - 54.0).length() - 18.0
		var lake_dist := minf(d_w, minf(d_e, d_s))
		var water_prox := 0.0 if deep_underground else clampf(1.0 - maxf(lake_dist, 0.0) / 36.0, 0.0, 1.0)
		var roulette_prox := 0.0 if deep_underground else (clampf(1.0 - Vector2(p.x, p.z - 0.2).length() / 6.5, 0.0, 1.0) * indoors)
		AudioSfx.set_ambient_state(_world.weather.get_rain_amount(), _world.weather.get_wind_strength(), indoors, water_prox, roulette_prox)
		if not _is_driving:
			if _sky_hud_panel and _sky_hud_lbl:
				var on_ast := _player.is_on_asteroid()
				var in_val_sky := DesertMath.is_in_valley_box(_player.global_position.x, _player.global_position.z)
				var show_sky: bool = (not deep_underground) and (not _in_buggy) and (not _in_horse) and (not (_menu and _menu.visible)) and (not (_minigame_host and _minigame_host.is_active())) and (on_ast or _player.is_sky_airborne() or (in_val_sky and _player.global_position.y >= 34.0))
				_sky_hud_panel.visible = show_sky
				if show_sky and on_ast and _world.asteroid_realm:
					var ast_m := int(round(_player.global_position.y - _world.asteroid_realm.ASTEROID_ORIGIN.y))
					var sum_m := int(round(_world.asteroid_realm.SUMMIT_Y))
					_sky_hud_lbl.text = ConfigManager.t("hud_asteroid_status") % [ast_m, sum_m]
				elif show_sky and _world.sky_clouds:
					var alt_m := int(round(_player.global_position.y))
					var combo_m: int = _world.sky_clouds.get_combo_multiplier()
					var streak_n: int = _world.sky_clouds.get_streak_count()
					var zone_s := (ConfigManager.t("hud_zone_comets_grav") % _world.sky_clouds.get_comet_count()) if _player.global_position.y >= 332.0 else (ConfigManager.t("hud_zone_balloons") % _world.sky_clouds.get_balloon_count())
					var glide_s := ConfigManager.t("hud_gliding_active") if _player.is_gliding() else (ConfigManager.t("hud_glide_ready") if (_player.is_sky_airborne() and not _player.is_on_floor()) else zone_s)
					_sky_hud_lbl.text = ConfigManager.t("hud_sky_combo") % [alt_m, combo_m, streak_n, glide_s]
					if _quest_hud_lbl and _quests and not _quests.is_completed("sky_luna_park"):
						_quest_hud_lbl.text = _quests.get_hud_summary("sky_luna_park")
			if not deep_underground and indoors < 0.5 and not (_minigame_host and _minigame_host.is_active()) and not (_menu and _menu.visible) and is_instance_valid(_world.race_track) and _player and _player.get_camera():
				var p_cam := _player.get_camera()
				var ext_riv: Array[Dictionary] = _world.race_track.get_rivals_audio_info(p_cam.global_position, p_cam.global_transform.basis.x, _player.velocity, 75.0)
				AudioSfx.set_race_audio_state(not ext_riv.is_empty(), false, 0.0, 0.0, false, false, ext_riv)
			else:
				AudioSfx.set_race_audio_state(false)

		if _minigame_host and _minigame_host.is_active():
			var music_id := _active_painting_id
			if _active_painting_id == "python3d":
				var ag := _minigame_host.get_active_game()
				if ag != null and "_world_idx" in ag:
					music_id = "python3d_%d" % int(ag.get("_world_idx"))
			AudioSfx.set_music_mode("minigame", music_id)
		elif _menu and _menu.visible:
			AudioSfx.set_music_mode("menu")
		elif deep_underground:
			AudioSfx.set_music_mode("labyrinth")
		elif indoors > 0.5:
			AudioSfx.set_music_mode("casino")
		else:
			AudioSfx.set_music_mode("forest")


func _input(event: InputEvent) -> void:
	if _menu == null or _minigame_host == null or _world == null:
		return
	if _retro_console and _retro_console.is_active():
		return
	if _menu and _menu.visible and _menu.is_rebinding():
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if ConfigManager.matches_joy_event(event, "main", "save", "main"):
			if _menu and _menu.is_game_started and not _transitioning:
				get_viewport().set_input_as_handled()
				quick_save()
			return
		if ConfigManager.matches_joy_event(event, "main", "load", "main"):
			if not _transitioning:
				get_viewport().set_input_as_handled()
				quick_load()
			return
		if _in_binoculars:
			if ConfigManager.matches_joy_event(event, "main", "interact", "main") or ConfigManager.matches_joy_event(event, "main", "reset", "main") or ConfigManager.matches_joy_event(event, "main", "pause", "main"):
				get_viewport().set_input_as_handled()
				_exit_binoculars()
			return
		if _games_map_panel and _games_map_panel.visible:
			if ConfigManager.matches_joy_event(event, "main", "interact", "main") or ConfigManager.matches_joy_event(event, "main", "reset", "main") or ConfigManager.matches_joy_event(event, "main", "pause", "main"):
				get_viewport().set_input_as_handled()
				_toggle_games_map()
			return
		if _quest_journal_panel and _quest_journal_panel.visible:
			if ConfigManager.matches_joy_event(event, "main", "quests", "main") or ConfigManager.matches_joy_event(event, "main", "interact", "main") or ConfigManager.matches_joy_event(event, "main", "reset", "main") or ConfigManager.matches_joy_event(event, "main", "pause", "main"):
				get_viewport().set_input_as_handled()
				_toggle_quest_journal()
			return
		if not _is_driving and not _in_buggy and not _in_horse and not _in_roulette and not _minigame_host.is_active() and not _transitioning:
			if ConfigManager.matches_joy_event(event, "main", "quests", "main") and not (_menu and _menu.visible):
				get_viewport().set_input_as_handled()
				_toggle_quest_journal()
				return
			if ConfigManager.matches_joy_event(event, "main", "pause", "main"):
				if _menu.visible and _menu.is_game_started:
					get_viewport().set_input_as_handled()
					_menu.close_menu()
					_on_resume_requested()
				elif not _menu.visible:
					get_viewport().set_input_as_handled()
					_pause_to_menu()
				return
		return
	if event is InputEventKey:
		var hk := event as InputEventKey
		if hk.pressed and not hk.echo:
			if ConfigManager.matches_main_key(hk, "save"):
				if _menu and _menu.is_game_started and not _transitioning:
					get_viewport().set_input_as_handled()
					quick_save()
				return
			elif ConfigManager.matches_main_key(hk, "load"):
				if not _transitioning:
					get_viewport().set_input_as_handled()
					quick_load()
				return

	if _is_driving:
		return

	if _in_buggy or _in_horse:
		return
	if _in_binoculars:
		if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var mm := event as InputEventMouseMotion
			var sens := 0.0022 * (72.0 / maxf(_bino_zoom * 72.0 * 0.25, 14.0))
			_bino_yaw -= mm.relative.x * sens
			_bino_pitch = clampf(_bino_pitch - mm.relative.y * sens, -0.95, 0.65)
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				_bino_zoom = clampf(_bino_zoom + 1.0, 2.0, 14.0)
				_bino_ctrl.queue_redraw()
			elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_bino_zoom = clampf(_bino_zoom - 1.0, 2.0, 14.0)
				_bino_ctrl.queue_redraw()
		elif event is InputEventKey:
			var bk := event as InputEventKey
			if bk.pressed and not bk.echo:
				if bk.physical_keycode == KEY_ESCAPE or ConfigManager.matches_main_key(bk, "interact"):
					get_viewport().set_input_as_handled()
					_exit_binoculars()
				elif bk.physical_keycode == KEY_EQUAL or bk.physical_keycode == KEY_KP_ADD:
					_bino_zoom = clampf(_bino_zoom + 1.5, 2.0, 14.0); _bino_ctrl.queue_redraw()
				elif bk.physical_keycode == KEY_MINUS or bk.physical_keycode == KEY_KP_SUBTRACT:
					_bino_zoom = clampf(_bino_zoom - 1.5, 2.0, 14.0); _bino_ctrl.queue_redraw()
		return

	if _in_roulette:
		if not _transitioning and _roulette_ui and event is InputEventKey:
			var rk := event as InputEventKey
			if rk.pressed and not rk.echo and _roulette_ui.handle_key(rk.physical_keycode):
				get_viewport().set_input_as_handled()
		return

	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and _games_map_panel and _games_map_panel.visible:
			if k.physical_keycode == KEY_ESCAPE or ConfigManager.matches_main_key(k, "interact") or k.physical_keycode == KEY_TAB:
				get_viewport().set_input_as_handled()
				_toggle_games_map()
				return
		if k.pressed and not k.echo and _quest_journal_panel and _quest_journal_panel.visible:
			if k.physical_keycode == KEY_ESCAPE or ConfigManager.matches_main_key(k, "quests") or ConfigManager.matches_main_key(k, "interact"):
				get_viewport().set_input_as_handled()
				_toggle_quest_journal()
				return
		if k.pressed and not k.echo and ConfigManager.matches_main_key(k, "quests"):
			if _minigame_host.is_active() or _transitioning or (_menu and _menu.visible):
				return
			get_viewport().set_input_as_handled()
			_toggle_quest_journal()
		elif k.pressed and not k.echo and k.physical_keycode == KEY_ESCAPE:
			if _minigame_host.is_active() or _transitioning:
				return
			if _quest_journal_panel and _quest_journal_panel.visible:
				get_viewport().set_input_as_handled()
				_toggle_quest_journal()
				return
			if _menu.visible:
				if _menu.is_game_started:
					get_viewport().set_input_as_handled()
					_menu.close_menu()
					_on_resume_requested()
			else:
				get_viewport().set_input_as_handled()
				_pause_to_menu()


func _set_world_paused(paused: bool) -> void:
	if get_tree():
		get_tree().paused = paused
	if _world and _world.sky3d:
		if paused:
			_world.sky3d.pause()
		else:
			_world.sky3d.resume()


func _on_menu_visibility_changed() -> void:
	if _menu == null or get_tree() == null:
		return
	if not _menu.visible:
		_set_world_paused(false)
	elif _menu.is_game_started:
		_set_world_paused(true)


func _pause_to_menu() -> void:
	if DisplayServer.get_name() != "headless" and get_viewport() and get_viewport().get_texture():
		_cached_pause_shot = get_viewport().get_texture().get_image()
	_player.set_controls_active(false)
	_prompt_panel.visible = false
	_status_lbl.visible = false
	if _quest_hud_panel: _quest_hud_panel.visible = false
	if _sky_hud_panel: _sky_hud_panel.visible = false
	if _quest_journal_panel: _quest_journal_panel.visible = false
	if _games_map_panel: _games_map_panel.visible = false
	_menu.open_menu()
	_set_world_paused(true)


func _abort_active_modes() -> void:
	_transitioning = false
	if _minigame_host and _minigame_host.is_active():
		_minigame_host.close_game()
	if _retro_console and _retro_console.is_active():
		_retro_console.close_overlay()
	_set_minigame_world_frozen(false)
	if is_instance_valid(_player) and _player.get_camera():
		_player.get_camera().position = Vector3(0.0, PlayerController.EYE_HEIGHT, 0.0)
		_player.get_camera().fov = 74.0
	if _active_painting_is_casino and _world and _world.casino_room and _active_painting_id != "":
		_world.casino_room.set_painting_transition(_active_painting_id, 0.0, 2.2)
	if is_instance_valid(_player):
		_player.velocity = Vector3.ZERO
		if _player.get_body_rig():
			_player.get_body_rig().clear_gestures()
	_active_painting_id = ""
	_return_to_games_map = false
	if _portal_overlay:
		_portal_overlay.visible = false
	if _in_roulette:
		_in_roulette = false
		if _roulette_ui:
			_roulette_ui.close_overlay()
		if _roulette_cam:
			_roulette_cam.current = false
		if _world and _world.casino_room:
			_world.casino_room.update_roulette_chips({})
		_active_roulette_bets.clear()
	if _in_buggy:
		_exit_buggy()
	if _in_horse:
		_exit_horse()
	if _in_binoculars:
		_in_binoculars = false
		if _bino_layer:
			_bino_layer.visible = false
		if _bino_cam:
			_bino_cam.current = false
	if _quest_journal_panel:
		_quest_journal_panel.visible = false
	if _games_map_panel:
		_games_map_panel.visible = false


func _get_save_zone_key() -> String:
	if _is_driving:
		return "zone_race"
	if _player == null:
		return "zone_valley"
	var p := _player.global_position
	if p.y >= PlayerController.ASTEROID_MIN_Y:
		return "zone_asteroid"
	if not DesertMath.is_in_valley_box(p.x, p.z):
		return "zone_desert_%s" % DesertMath.hub_id_at(p.x, p.z)
	if p.y < -36.0:
		return "zone_lava"
	if p.y < -6.0:
		return "zone_labyrinth"
	if p.y >= 20.0:
		return "zone_sky"
	if _is_casino_indoors(p) or (p.y < 4.5 and absf(p.x) < 20.5 and absf(p.z) < 9.5):
		return "zone_casino"
	return "zone_valley"


func quick_save() -> bool:
	if _transitioning or _menu == null or not _menu.is_game_started:
		return false
	var race_st: Dictionary = _race_car.get_save_state()
	if _world and _world.race_track:
		race_st.merge(_world.race_track.get_save_state(), true)
	race_st["is_driving"] = _is_driving
	var world_st: Dictionary = _world.weather.get_save_state() if (_world and _world.weather) else {}
	if _world and _world.ferris_wheel:
		world_st["ferris_angle"] = _world.ferris_wheel.get_save_angle()
		world_st["ferris"] = _world.ferris_wheel.get_save_state()
	if _world and _world.casino_room:
		world_st["disco_mode"] = _world.casino_room.is_disco_enabled()
		world_st["casino"] = _world.casino_room.get_save_state()
	if _world and _world.sky_clouds:
		world_st["sky_clouds"] = _world.sky_clouds.get_save_state()
	if _world and _world.wildlife:
		world_st["wildlife"] = _world.wildlife.get_save_state()
	if _world and _world.asteroid_realm and _world.asteroid_realm.is_built():
		world_st["asteroid"] = _world.asteroid_realm.get_save_state()
	if _world and _world.desert_manager:
		world_st["desert"] = _world.desert_manager.get_save_state()
	var lab_st: Dictionary = _world.labyrinth.get_save_state() if (_world and _world.labyrinth and _world.labyrinth.has_method("get_save_state")) else {}
	lab_st["entered_once"] = _labyrinth_entered_once
	var payload := {
		"meta_info": {"zone": _get_save_zone_key(), "chips": (_quests.chips if _quests else 0)},
		"player": _player.get_save_state(),
		"race": race_st,
		"world": world_st,
		"quests": _quests.get_save_state() if _quests else {},
		"labyrinth": lab_st
	}
	var shot_img: Image = null
	if DisplayServer.get_name() != "headless":
		if _menu and _menu.visible and _cached_pause_shot != null:
			shot_img = _cached_pause_shot
		elif get_viewport() and get_viewport().get_texture():
			shot_img = get_viewport().get_texture().get_image()
	if ConfigManager.save_game_state(payload, shot_img) == OK:
		AudioSfx.play_ui_click()
		_show_toast(ConfigManager.t("toast_saved_n") % [ConfigManager.list_saves().size(), ConfigManager.MAX_SAVE_SLOTS])
		if _menu and _menu.visible and (_menu._active_tab == "game" or _menu._active_tab == "saves"):
			_menu._open_subtab(_menu._active_tab)
		return true
	return false


func quick_load(save_id: String = "") -> bool:
	if _transitioning or not ConfigManager.has_save():
		_show_toast(ConfigManager.t("toast_no_save"))
		return false
	var st := ConfigManager.load_game_state(save_id)
	if st.is_empty():
		_show_toast(ConfigManager.t("toast_no_save"))
		return false

	if is_instance_valid(_intro):
		_intro.skip(true)
	_abort_active_modes()
	if _menu:
		_menu.close_menu()
		_menu.set_game_started(true)

	var world_st: Dictionary = st.get("world", {}) as Dictionary
	if _world:
		if _world.ferris_wheel:
			if world_st.has("ferris"):
				_world.ferris_wheel.apply_save_state(world_st["ferris"] as Dictionary)
			elif world_st.has("ferris_angle"):
				_world.ferris_wheel.set_save_angle(float(world_st["ferris_angle"]))
		if _world.casino_room:
			if world_st.has("casino"):
				_world.casino_room.apply_save_state(world_st["casino"] as Dictionary)
			elif world_st.has("disco_mode"):
				_world.casino_room.set_disco_enabled(bool(world_st["disco_mode"]))
		if _world.sky_clouds:
			_world.sky_clouds.apply_save_state(world_st.get("sky_clouds", {}) as Dictionary)
		if _world.wildlife and world_st.has("wildlife"):
			_world.wildlife.apply_save_state(world_st["wildlife"] as Dictionary)
		if _world.weather:
			_world.weather.apply_save_state(world_st)
		if _world.asteroid_realm:
			if world_st.has("asteroid"):
				_world.asteroid_realm.ensure_built()
				_world.asteroid_realm.apply_save_state(world_st["asteroid"] as Dictionary)
			elif _world.asteroid_realm.is_built():
				_world.asteroid_realm.reset_state()
		if _world.desert_manager and world_st.has("desert"):
			_world.desert_manager.apply_save_state(world_st["desert"] as Dictionary)
	var lab_st: Dictionary = st.get("labyrinth", {}) as Dictionary
	_labyrinth_entered_once = bool(lab_st.get("entered_once", false))
	if _world and _world.labyrinth and _world.labyrinth.has_method("apply_save_state"):
		_world.labyrinth.apply_save_state(lab_st)
	if _quests:
		_quests.apply_save_state(st.get("quests", {}) as Dictionary)
	_sync_vault_door_state(false, true)

	_player.apply_save_state(st.get("player", {}) as Dictionary)
	var race_st: Dictionary = st.get("race", {}) as Dictionary
	if _world and _world.race_track:
		_world.race_track.apply_save_state(race_st)

	var want_driving := bool(race_st.get("is_driving", false))
	if want_driving and _race_car:
		_is_driving = true
		_player.set_controls_active(false)
		_prompt_panel.visible = false
		_race_hud_lbl.visible = true
		_race_car.apply_save_state(race_st)
		if _world:
			_world.set_world_focus(_race_car, true)
	else:
		if _is_driving and _race_car:
			_is_driving = false
			_race_car.stop_race()
			_race_hud_lbl.visible = false
			if _race_banner_panel:
				_race_banner_panel.visible = false
		_player.get_camera().current = true
		if _world:
			_world.set_world_focus(_player, true)
		_player.set_controls_active(true)
		if DisplayServer.get_name() == "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if _world and _world.weather:
		_world.weather.sync_visuals_now(false)
	_set_world_paused(false)
	_status_lbl.visible = false
	if _quest_hud_panel:
		_quest_hud_panel.visible = false
	var focus_pos: Vector3 = (_race_car as Node3D).global_position if (_is_driving and _race_car) else _player.global_position
	_was_deep_underground = DesertMath.is_in_valley_box(focus_pos.x, focus_pos.z) and focus_pos.y < -6.0
	if _was_deep_underground and _world and _world.labyrinth:
		_labyrinth_entered_once = true
		if _status_lbl:
			_status_lbl.text = ConfigManager.t("hud_lava_status") if focus_pos.y < -36.0 else (ConfigManager.t("lab_hud") % _world.labyrinth.get_clues_found())
	else:
		_update_status_hud("")
	_refresh_quest_ui()
	AudioSfx.play_switch()
	_show_toast(ConfigManager.t("toast_loaded"))
	return true


func _on_new_game_requested() -> void:
	if is_instance_valid(_intro):
		_intro.skip(true)
	_abort_active_modes()
	if _is_driving and _race_car:
		_is_driving = false
		_race_car.stop_race()
		_race_hud_lbl.visible = false
		if _race_banner_panel:
			_race_banner_panel.visible = false
	if _quests:
		_quests.apply_save_state({})
	ConfigManager.clear_all_minigame_states()
	if _retro_console:
		_retro_console.clear_all_rom_states()
	_labyrinth_entered_once = false
	_last_altar_game_id = ""
	_was_deep_underground = false
	if _world and _world.casino_room:
		_world.casino_room.apply_save_state({})
	_sync_vault_door_state(false, true)
	if _world and _world.ferris_wheel:
		_world.ferris_wheel.apply_save_state({})
	if _world and _world.race_track and _world.race_track.has_method("reset_state"):
		_world.race_track.reset_state()
	if _world and _world.wildlife:
		_world.wildlife.reset_state()
	if _world and _world.labyrinth and _world.labyrinth.has_method("reset_state"):
		_world.labyrinth.reset_state()
	if _world and _world.lava_realm and _world.lava_realm.has_method("reset_state"):
		_world.lava_realm.reset_state()
	if _world and _world.sky_clouds:
		_world.sky_clouds.reset_state()
	if _world and _world.asteroid_realm and _world.asteroid_realm.is_built():
		_world.asteroid_realm.reset_state()
	_menu.close_menu()
	_menu.set_game_started(true)
	_set_world_paused(false)
	_player.reset_to_casino_spawn()
	_player.get_camera().current = true
	if _world:
		_world.set_world_focus(_player, true)
		if _world.weather:
			_world.weather.sync_visuals_now(true)
	_player.set_controls_active(true)
	_status_lbl.visible = false
	if _quest_hud_panel: _quest_hud_panel.visible = false


func _on_resume_requested() -> void:
	_set_world_paused(false)
	if _is_driving and _race_car:
		_race_car._cam.current = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		_player.get_camera().current = true
		_player.set_controls_active(true)
	_status_lbl.visible = false
	if _quest_hud_panel: _quest_hud_panel.visible = false


func _on_weather_changed(mode: int) -> void:
	if _world and _world.weather:
		_world.weather.set_weather_mode(mode, true)
		_update_status_hud("")


func _on_time_settings_changed() -> void:
	if _world and _world.weather:
		_world.weather.apply_time_settings()
		_update_status_hud("")


func _on_target_painting_changed(painting_id: String, title: String) -> void:
	if painting_id == "" or not _player.controls_enabled:
		if _player._targeted_prop_id == "":
			_prompt_panel.visible = false
	else:
		_prompt_lbl.text = ConfigManager.t("hud_prompt_paint") % ConfigManager.t("g_" + painting_id, title)
		_prompt_panel.visible = true


func _on_target_prop_changed(prop_id: String, title: String) -> void:
	if prop_id == "" or not _player.controls_enabled:
		if _player._targeted_painting_id == "":
			_prompt_panel.visible = false
	elif prop_id.begins_with("asteroid_game_"):
		var gid := prop_id.trim_prefix("asteroid_game_")
		_prompt_lbl.text = ConfigManager.t("hud_prompt_paint") % ConfigManager.t("g_" + gid, title)
		_prompt_panel.visible = true
	elif prop_id == "asteroid_summit_ufo_return":
		_prompt_lbl.text = ConfigManager.t("hud_prompt_prop") % ConfigManager.t("prop_asteroid_ufo_return", title)
		_prompt_panel.visible = true
	elif prop_id.begins_with("lab_game_altar_"):
		_prompt_lbl.text = ConfigManager.t("hud_prompt_prop") % ConfigManager.t("prop_lab_game_altar", title)
		_prompt_panel.visible = true
	elif prop_id.begins_with("lava_game_altar_"):
		_prompt_lbl.text = ConfigManager.t("hud_prompt_prop") % ConfigManager.t("prop_lava_game_altar", title)
		_prompt_panel.visible = true
	else:
		_prompt_lbl.text = ConfigManager.t("hud_prompt_prop") % ConfigManager.t("prop_" + prop_id, title)
		_prompt_panel.visible = true


func _enter_binoculars() -> void:
	_in_binoculars = true
	_bino_yaw = 1.25
	_bino_pitch = -0.10
	_bino_zoom = 4.0
	_player.set_controls_active(false)
	_prompt_panel.visible = false
	_status_lbl.visible = false
	_bino_cam.current = true
	_bino_layer.visible = true
	_bino_ctrl.queue_redraw()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	AudioSfx.play_switch()


func _exit_binoculars() -> void:
	_in_binoculars = false
	_bino_layer.visible = false
	_bino_cam.current = false
	_player.get_camera().current = true
	_player.set_controls_active(true)
	_status_lbl.visible = false
	if _quest_hud_panel:
		_quest_hud_panel.visible = false
	AudioSfx.play_switch()


func _start_race() -> void:
	if _is_driving or _race_car == null:
		return
	_is_driving = true
	_player.set_controls_active(false)
	_prompt_panel.visible = false
	_race_hud_lbl.visible = true
	_race_car.start_race()
	_race_car.reset_physics_interpolation()
	if _world:
		_world.set_world_focus(_race_car, true)


func _exit_race() -> void:
	if not _is_driving:
		return
	_is_driving = false
	_race_car.stop_race()
	_race_hud_lbl.visible = false
	if _race_banner_panel:
		_race_banner_panel.visible = false
	_player.global_position = Vector3(-16.0, 6.45, 60.2)
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	_player.get_camera().reset_physics_interpolation()
	_player.get_camera().current = true
	if _world:
		_world.set_world_focus(_player, true)
		if _world.weather:
			_world.weather.sync_visuals_now(false)
	_player.set_controls_active(true)
	_show_toast(ConfigManager.t("toast_parked"))


func _on_race_banner_updated(text: String, color: Color, show: bool) -> void:
	if _race_banner_panel == null or _race_banner_lbl == null:
		return
	_race_banner_panel.visible = show and _is_driving
	_race_banner_lbl.text = text
	_race_banner_lbl.add_theme_color_override("font_color", color)
	_race_banner_lbl.add_theme_font_size_override("font_size", 46 if text.length() <= 5 else 24)


func _on_race_completed(rank: int, _race_time: float) -> void:
	if _quests:
		var bonus := 250 if rank == 1 else (150 if rank <= 3 else 75)
		_quests.add_chips(bonus)
		_show_toast(ConfigManager.t("toast_race_done") % [rank, bonus])


func _on_interact_prop_requested(prop_id: String) -> void:
	if _transitioning or _minigame_host.is_active() or (_retro_console and _retro_console.is_active()):
		return
	match prop_id:
		"race_start":
			_start_race()
		"binoculars":
			if _quests: _quests.record_any("binoculars")
			_enter_binoculars()
		"quest_board":
			_toggle_quest_journal()
		"vault_safe":
			if _quests:
				if _quests.record_step("vault_heist", "vault_safe"):
					_quests.add_chips(80)
					_show_toast(ConfigManager.t("toast_vault_new"))
				else:
					_show_toast(ConfigManager.t("toast_vault_empty"))
			AudioSfx.play_coin()
		"relic_cup":
			if _quests: _quests.record_any("relic_cup")
			_show_toast(ConfigManager.t("toast_relic_cup"))
			AudioSfx.play_coin()
		"relic_amphora":
			if _quests: _quests.record_any("relic_amphora")
			_show_toast(ConfigManager.t("toast_relic_amphora"))
			AudioSfx.play_coin()
		"retro_console":
			_open_retro_console()
		"vault_door":
			var played_vd: int = _quests.get_played_games_count() if _quests else 0
			var req_vd := _get_vault_unlock_required()
			if played_vd < req_vd:
				_show_toast(ConfigManager.t("toast_vault_door_locked", "🔒 Сейф ретро ігор зачинено! Зіграйте ще у %d міні-ігор (%d/%d).") % [req_vd - played_vd, played_vd, req_vd])
				AudioSfx.play_ui_click()
		"slot_left":
			if _world and _world.casino_room:
				_show_toast(_world.casino_room.trigger_slot(0))
		"slot_right":
			if _world and _world.casino_room:
				_show_toast(_world.casino_room.trigger_slot(1))
		"games_map":
			_toggle_games_map()
		"roulette_spin":
			_enter_roulette_game()
		"disco_button":
			if _world and _world.casino_room:
				var on := _world.casino_room.toggle_disco()
				if _quests: _quests.record_any("disco_button")
				_show_toast(ConfigManager.t("toast_disco_on" if on else "toast_disco_off"))
		"duck_horn":
			AudioSfx.play_duck_call(-0.5)
			AudioSfx.play_duck_call(0.5)
			_show_toast(ConfigManager.t("toast_duck"))
		"bounce_shroom":
			_player.velocity.y = 21.5
			if _quests: _quests.record_any("bounce_shroom")
			AudioSfx.play_boing_launch()
			_show_toast(ConfigManager.t("toast_shroom"))
		"weather_altar":
			if _world and _world.weather:
				var cur_mode := int(ConfigManager.graphics.get("weather_mode", 0))
				var next_mode := (cur_mode + 1) % 6
				if next_mode == 0:
					next_mode = 1
				ConfigManager.graphics["weather_mode"] = next_mode
				_world.weather.set_weather_mode(next_mode)
				_update_status_hud("")
				if _quests: _quests.record_any("weather_altar")
				AudioSfx.play_powerup()
				_show_toast(ConfigManager.t("toast_altar") % _world.weather.get_weather_label())
		"labyrinth_altar":
			if _world and _world.labyrinth:
				if _world.labyrinth.claim_sanctuary():
					if _quests:
						_quests.record_step("conqueror_abyss", "labyrinth_altar")
					AudioSfx.play_fanfare()
					_show_toast(ConfigManager.t("toast_lab_escaped") % 400)
			if _player:
				if _world and _world.labyrinth and _world.labyrinth.has_method("teleport_player_outside_doors"):
					_world.labyrinth.teleport_player_outside_doors(_player)
				elif _world and _world.labyrinth and _world.labyrinth.has_method("teleport_player_to_entrance_doors"):
					_world.labyrinth.teleport_player_to_entrance_doors(_player)
				else:
					_player.global_position = Vector3(14.5, 2.08, 0.2)
					_player.velocity = Vector3.ZERO
				if _world:
					_world.set_world_focus(_player, true)
					if _world.weather:
						_world.weather.sync_visuals_now(false)
				_flash_horror_overlay(Color(0.95, 0.85, 0.35, 0.55))
		"lab_random_door":
			if _world and _world.labyrinth and _world.labyrinth.has_method("teleport_player_random"):
				_world.labyrinth.teleport_player_random(_player)
				_world.set_world_focus(_player, true)
				if _world.weather:
					_world.weather.sync_visuals_now(false)
				_flash_horror_overlay(Color(0.58, 0.20, 1.0, 0.68))
				_show_toast(ConfigManager.t("toast_lab_random_door"))
		_:
			if prop_id.begins_with("lab_lava_portal_"):
				_enter_lava_from_portal()
			elif prop_id.begins_with("lava_exit_"):
				_exit_lava_to_dungeon()
			elif prop_id.begins_with("lab_curio_") and _world and _world.labyrinth and _world.labyrinth.has_method("activate_curio"):
				var res: Dictionary = _world.labyrinth.activate_curio(prop_id, _player)
				if res.is_empty():
					return
				match str(res.get("kind", "")):
					"chips":
						var amt := int(res.get("chips", 50))
						if _quests: _quests.add_chips(amt)
						_flash_horror_overlay(Color(0.95, 0.82, 0.25, 0.45))
						_show_toast(ConfigManager.t("toast_lab_curio_chips") % amt)
					"compass":
						_flash_horror_overlay(Color(0.22, 0.92, 0.62, 0.45))
						_show_toast(ConfigManager.t("toast_lab_curio_compass") % [str(res.get("dir", "")), int(res.get("dist", 0))])
					"curse":
						_flash_horror_overlay(Color(0.86, 0.05, 0.08, 0.72))
						_show_toast(ConfigManager.t("toast_lab_curio_curse"))
					"flare":
						var f_amt := int(res.get("chips", 25))
						if _quests: _quests.add_chips(f_amt)
						_flash_horror_overlay(Color(1.0, 0.95, 0.72, 0.55))
						_show_toast(ConfigManager.t("toast_lab_curio_flare") % f_amt)
					"speed":
						var s_amt := int(res.get("chips", 40))
						if _quests: _quests.add_chips(s_amt)
						if _player and _player.has_method("grant_speed_boost"):
							_player.grant_speed_boost(12.0)
						_flash_horror_overlay(Color(0.24, 0.96, 1.0, 0.52))
						_show_toast(ConfigManager.t("toast_lab_curio_speed") % s_amt)
					"jackpot":
						var j_amt := int(res.get("chips", 120))
						if _quests: _quests.add_chips(j_amt)
						_flash_horror_overlay(Color(1.0, 0.85, 0.22, 0.58))
						_show_toast(ConfigManager.t("toast_lab_curio_jackpot") % j_amt)
			elif (prop_id.begins_with("lab_dice_") or prop_id.begins_with("lab_gong_")) and _world and _world.labyrinth and _world.labyrinth.has_method("activate_fun_prop"):
				var fres: Dictionary = _world.labyrinth.activate_fun_prop(prop_id, _player)
				if fres.is_empty():
					return
				match str(fres.get("kind", "")):
					"dice_chips":
						var da := int(fres.get("chips", 150))
						if _quests: _quests.add_chips(da)
						_flash_horror_overlay(Color(0.98, 0.84, 0.24, 0.60))
						_show_toast(ConfigManager.t("toast_lab_dice_chips") % da)
					"dice_warp":
						_world.set_world_focus(_player, true)
						if _world.weather:
							_world.weather.sync_visuals_now(false)
						_flash_horror_overlay(Color(0.28, 0.95, 0.65, 0.65))
						_show_toast(ConfigManager.t("toast_lab_dice_warp"))
					"dice_beacon":
						var ba := int(fres.get("chips", 50))
						if _quests: _quests.add_chips(ba)
						_flash_horror_overlay(Color(1.0, 0.92, 0.42, 0.55))
						_show_toast(ConfigManager.t("toast_lab_dice_beacon") % ba)
					"dice_jester":
						var ja := int(fres.get("chips", 30))
						if _quests: _quests.add_chips(ja)
						_flash_horror_overlay(Color(0.84, 0.08, 0.22, 0.62))
						_show_toast(ConfigManager.t("toast_lab_dice_jester") % ja)
					"gong":
						var ga := int(fres.get("chips", 25))
						if _quests: _quests.add_chips(ga)
						_flash_horror_overlay(Color(0.96, 0.72, 0.24, 0.52))
						_show_toast(ConfigManager.t("toast_lab_gong") % ga)
			elif prop_id == "comet_ufo_board":
				_enter_asteroid_from_ufo()
			elif prop_id == "asteroid_ufo_return":
				_exit_asteroid_to_comet(false)
			elif prop_id == "asteroid_summit_ufo_return":
				_exit_asteroid_to_comet(true)
			elif prop_id.begins_with("asteroid_game_") and _world and _world.asteroid_realm:
				var agid := prop_id.trim_prefix("asteroid_game_")
				var gs: Dictionary = _world.asteroid_realm.get_game_station(agid)
				_open_minigame_world(agid, gs.get("node") as Node3D, false)
			elif prop_id == "asteroid_summit_claim" and _world and _world.asteroid_realm:
				_world.asteroid_realm.activate_prop(prop_id, _player)
			elif prop_id.begins_with("balloon_") and _world and _world.sky_clouds and _world.sky_clouds.has_method("activate_sky_prop"):
				var sres: Dictionary = _world.sky_clouds.activate_sky_prop(prop_id, _player)
				match str(sres.get("kind", "")):
					"burner":
						_show_toast(ConfigManager.t("toast_balloon_burner"))
					"artifact_game":
						var art_bonus := int(sres.get("bonus", 0))
						if art_bonus > 0 and _quests:
							_quests.add_chips(art_bonus)
						var rgid := str(sres.get("game_id", "mario"))
						var rname := ConfigManager.t("g_" + rgid, str(sres.get("raw_title", rgid)))
						_flash_horror_overlay(Color(0.68, 0.32, 1.0, 0.45))
						_show_toast(ConfigManager.t("toast_artifact_random_game") % [rname, art_bonus])
						_open_minigame_world(rgid, null, false)
			elif prop_id == "desert_enter_buggy" and _world and _world.desert_manager and _world.desert_manager.get_buggy():
				_enter_buggy()
			elif prop_id == "desert_enter_horse" and _world and _world.desert_manager and _world.desert_manager.get_horse():
				_enter_horse()
			elif prop_id.begins_with("desert_altar_"):
				_open_minigame_world(prop_id.substr(13), null, false)
			elif (prop_id.begins_with("hub_beacon_") or prop_id.begins_with("desert_") or prop_id.begins_with("s_") or prop_id.begins_with("e_") or prop_id.begins_with("n_") or prop_id.begins_with("w_") or prop_id.begins_with("se_") or prop_id.begins_with("sw_") or prop_id.begins_with("ne_") or prop_id.begins_with("nw_")) and _world and _world.desert_manager:
				var dres: Dictionary = _world.desert_manager.handle_interact(prop_id, _player, _quests)
				if str(dres.get("open_game", "")) != "":
					_open_minigame_world(str(dres["open_game"]), null, false)
			elif prop_id.begins_with("lab_game_altar_") and _world and _world.labyrinth and _world.labyrinth.has_method("activate_game_altar"):
				var lres: Dictionary = _world.labyrinth.activate_game_altar(prop_id, _player)
				if lres.is_empty():
					return
				_launch_random_minigame_from_altar(int(lres.get("bonus", 0)), Color(0.18, 0.92, 0.86, 0.45))
			elif prop_id.begins_with("lava_game_altar_") and _world and _world.lava_realm and _world.lava_realm.has_method("activate_game_altar"):
				var vres: Dictionary = _world.lava_realm.activate_game_altar(prop_id, _player)
				if vres.is_empty():
					return
				_launch_random_minigame_from_altar(int(vres.get("bonus", 0)), Color(1.0, 0.40, 0.14, 0.48))


func _get_vault_unlock_required() -> int:
	return int(MinigameHost.GAME_SCRIPTS.size() / 2) + 1


func _sync_vault_door_state(announce_unlock: bool = false, instant: bool = false) -> void:
	if _world == null or _world.casino_room == null:
		return
	var req := _get_vault_unlock_required()
	var played: int = _quests.get_played_games_count() if _quests else 0
	var was_open: bool = _world.casino_room._vault_door_unlocked
	_world.casino_room.set_vault_door_progress(played, req, instant)
	if announce_unlock and not was_open and played >= req:
		AudioSfx.play_fanfare()
		_show_toast(ConfigManager.t("toast_vault_door_unlocked", "🔓 Сейф ретро ігор відчинено!"))


func _open_retro_console() -> void:
	if _transitioning or _retro_console == null or _retro_console.is_active() or _minigame_host.is_active() or _in_roulette or _in_binoculars or _is_driving:
		return
	_player.set_controls_active(false)
	_player.velocity = Vector3.ZERO
	_set_minigame_world_frozen(true)
	_prompt_panel.visible = false
	_status_lbl.visible = false
	if _quest_hud_panel:
		_quest_hud_panel.visible = false
	if _games_map_panel:
		_games_map_panel.visible = false
	if _quest_journal_panel:
		_quest_journal_panel.visible = false
	_retro_console.open_overlay()
	AudioSfx.play_switch()


func _exit_retro_console() -> void:
	if _retro_console == null:
		return
	_retro_console.close_overlay()
	_set_minigame_world_frozen(false)
	if is_instance_valid(_player):
		_player.velocity = Vector3.ZERO
		_player.set_controls_active(true)
	_status_lbl.visible = false
	if _quest_hud_panel:
		_quest_hud_panel.visible = false
	AudioSfx.play_switch()


func _on_interact_painting_requested(painting_id: String) -> void:
	if _transitioning or _minigame_host.is_active() or (_retro_console and _retro_console.is_active()) or not _world or not _world.casino_room:
		return
	var info := _world.casino_room.get_painting_by_id(painting_id)
	if info.is_empty():
		return
	_open_minigame_world(painting_id, info["node"] as Node3D, true)


func _launch_random_minigame_from_altar(bonus: int, flash_col: Color) -> void:
	var keys: Array = MinigameHost.GAME_SCRIPTS.keys()
	if keys.is_empty():
		return
	var pool: Array = []
	for k: Variant in keys:
		var ks := str(k)
		if keys.size() <= 1 or ks != _last_altar_game_id:
			pool.append(ks)
	var rgid := str(pool[randi() % pool.size()])
	_last_altar_game_id = rgid
	if bonus > 0 and _quests:
		_quests.add_chips(bonus)
	var rname := ConfigManager.t("g_" + rgid, rgid)
	_flash_horror_overlay(flash_col)
	var msg := ConfigManager.t("toast_altar_random_game", "✦ %s!") % rname
	if bonus > 0:
		msg += " (+%d)" % bonus
	_show_toast(msg)
	_open_minigame_world(rgid, null, false)


func _set_minigame_world_frozen(frozen: bool) -> void:
	if is_instance_valid(_world):
		if _world.sky_clouds and _world.sky_clouds.has_method("set_frozen"):
			_world.sky_clouds.set_frozen(frozen)
		if _world.asteroid_realm and _world.asteroid_realm.has_method("set_frozen"):
			_world.asteroid_realm.set_frozen(frozen)
		if _world.labyrinth and _world.labyrinth.has_method("set_frozen"):
			_world.labyrinth.set_frozen(frozen)
		if _world.lava_realm and _world.lava_realm.has_method("set_frozen"):
			_world.lava_realm.set_frozen(frozen)
		if _world.desert_manager and _world.desert_manager.has_method("set_frozen"):
			_world.desert_manager.set_frozen(frozen)
		if _world.sky3d:
			if frozen:
				_world.sky3d.pause()
			elif not (_menu and _menu.visible):
				_world.sky3d.resume()


func _open_minigame_world(game_id: String, frame_node: Node3D, is_casino_painting: bool, from_map: bool = false) -> void:
	if _transitioning or _minigame_host.is_active():
		return
	if _quests:
		_quests.record_any(game_id)

	_transitioning = true
	_active_painting_id = game_id
	_active_painting_is_casino = is_casino_painting
	_return_to_games_map = from_map
	_player.set_controls_active(false)
	_player.velocity = Vector3.ZERO
	_set_minigame_world_frozen(true)
	_prompt_panel.visible = false
	_status_lbl.visible = false

	AudioSfx.play_portal_dive()

	var cam := _player.get_camera()
	_saved_cam_tf = cam.global_transform
	_portal_overlay.visible = true
	_portal_overlay.color = Color(0.08, 0.06, 0.03, 0.0)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_IN_OUT)
	if is_instance_valid(frame_node):
		# Give the right hand a crisp beat to reach forward onto the painting BEFORE the camera dives in!
		var reach_lead := 0.16
		var z_off := 0.42 if is_casino_painting else 0.56
		var target_tf := Transform3D(frame_node.global_transform.basis, frame_node.to_global(Vector3(0.0, 0.0, z_off)))
		tw.tween_property(cam, "global_transform", target_tf, 0.44).set_delay(reach_lead)
		tw.tween_property(cam, "fov", 58.0, 0.44).set_delay(reach_lead)
		if is_casino_painting:
			tw.tween_method(func(v: float):
				if _world and _world.casino_room:
					_world.casino_room.set_painting_transition(game_id, v, (1.0 - v) * 2.2)
			, 0.0, 1.0, 0.36).set_delay(reach_lead)
		tw.tween_property(_portal_overlay, "color:a", 1.0, 0.22).set_delay(reach_lead + 0.24)
	else:
		tw.tween_property(cam, "fov", 60.0, 0.32)
		tw.tween_property(_portal_overlay, "color:a", 1.0, 0.22).set_delay(0.10)
	await tw.finished

	var opened := _minigame_host.open_game(game_id)
	if not opened:
		_restore_player_camera(cam)
		if is_casino_painting and _world and _world.casino_room:
			_world.casino_room.set_painting_transition(game_id, 0.0, 2.2)
		_active_painting_id = ""
		_return_to_games_map = false
		var err_fade := create_tween()
		err_fade.tween_property(_portal_overlay, "color:a", 0.0, 0.20)
		await err_fade.finished
		_portal_overlay.visible = false
		_transitioning = false
		_set_minigame_world_frozen(false)
		_player.set_controls_active(true)
		_show_toast(ConfigManager.t("mg_open_failed", "Не вдалося відкрити гру: %s") % game_id)
		return
	if _quests and MinigameHost.GAME_SCRIPTS.has(game_id):
		_quests.record_played_game(game_id)
		_sync_vault_door_state(true)

	var fade_out := create_tween()
	fade_out.tween_property(_portal_overlay, "color:a", 0.0, 0.26)
	await fade_out.finished
	_portal_overlay.visible = false
	_transitioning = false


func _restore_player_camera(cam: Camera3D) -> void:
	if cam == null:
		return
	if is_instance_valid(_player):
		cam.position = Vector3(0.0, PlayerController.EYE_HEIGHT, 0.0)
		cam.rotation = Vector3(_player._pitch, _player._yaw, 0.0)
		cam.scale = Vector3.ONE
		_player.reset_physics_interpolation()
	else:
		cam.global_transform = _saved_cam_tf
	cam.fov = 74.0
	cam.reset_physics_interpolation()


func _on_minigame_exit_requested() -> void:
	if _transitioning or not _minigame_host.is_active():
		return
	var reopen_map := _return_to_games_map
	_return_to_games_map = false
	_transitioning = true
	AudioSfx.play_portal_exit()

	_portal_overlay.visible = true
	_portal_overlay.color = Color(0.08, 0.06, 0.03, 0.0)
	var fade_in := create_tween()
	fade_in.tween_property(_portal_overlay, "color:a", 1.0, 0.20)
	await fade_in.finished

	_minigame_host.close_game()
	if _active_painting_is_casino and _world and _world.casino_room and _active_painting_id != "":
		_world.casino_room.set_painting_transition(_active_painting_id, 0.0, 2.2)
	if is_instance_valid(_player):
		_player.velocity = Vector3.ZERO
		if _player.get_body_rig():
			_player.get_body_rig().clear_gestures()

	if reopen_map and _games_map_panel != null:
		if is_instance_valid(_player):
			_restore_player_camera(_player.get_camera())
		if _games_map_lbl:
			_games_map_lbl.text = ConfigManager.t("map_modal_hdr")
		if _games_map_view:
			_games_map_view.refresh_map()
		_games_map_panel.visible = true
		if _quest_journal_panel:
			_quest_journal_panel.visible = false
		_status_lbl.visible = false
		if _quest_hud_panel:
			_quest_hud_panel.visible = false
		var tw_m := create_tween()
		tw_m.tween_property(_portal_overlay, "color:a", 0.0, 0.20)
		await tw_m.finished
		_portal_overlay.visible = false
		_transitioning = false
		_set_minigame_world_frozen(false)
		_sync_modal_controls(true)
		return

	var cam := _player.get_camera()
	_restore_player_camera(cam)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(_portal_overlay, "color:a", 0.0, 0.24)
	await tw.finished

	_portal_overlay.visible = false
	_transitioning = false
	_set_minigame_world_frozen(false)
	_player.set_controls_active(true)
	_status_lbl.visible = false
	if _quest_hud_panel:
		_quest_hud_panel.visible = false


func _on_slot_payout(chips_won: int, msg: String) -> void:
	if _quests:
		_quests.record_any("slot_left")
		if chips_won > 0:
			_quests.add_chips(chips_won)
	_show_toast(msg)


func _enter_roulette_game() -> void:
	if _transitioning or _in_roulette or _minigame_host.is_active() or (_retro_console and _retro_console.is_active()) or _in_binoculars or _is_driving:
		return
	if _world == null or _world.casino_room == null:
		return
	var table := _world.casino_room.get_roulette_table()
	if table == null:
		return
	_transitioning = true
	_player.set_controls_active(false)
	_prompt_panel.visible = false
	_status_lbl.visible = false
	if _quest_hud_panel:
		_quest_hud_panel.visible = false
	if _games_map_panel:
		_games_map_panel.visible = false
	if _quests:
		_quests.record_any("roulette_spin")
		if int(_quests.chips) < 50:
			var bonus: int = 200 - int(_quests.chips)
			_quests.add_chips(bonus)
			_show_toast(ConfigManager.t("toast_welcome_chips") % bonus)

	var p_cam := _player.get_camera()
	var table_center := table.global_position
	var view_pos := table_center + Vector3(0.0, 2.35, 2.25)
	var look_basis := Transform3D(Basis.IDENTITY, view_pos).looking_at(table_center + Vector3(0.0, 1.08, -0.06), Vector3.UP).basis
	var target_tf := Transform3D(look_basis, view_pos)

	_roulette_cam.global_transform = p_cam.global_transform
	_roulette_cam.fov = p_cam.fov
	_roulette_cam.current = true
	AudioSfx.play_switch()

	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_roulette_cam, "global_transform", target_tf, 0.45)
	tw.tween_property(_roulette_cam, "fov", 52.0, 0.45)
	await tw.finished

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_in_roulette = true
	_transitioning = false
	_active_roulette_bets.clear()
	_world.casino_room.update_roulette_chips({})
	if _roulette_ui:
		_roulette_ui.open(_quests.chips if _quests else 200)


func _on_roulette_bet_placed(_total_bet: int) -> void:
	if _world and _world.casino_room and _roulette_ui:
		_world.casino_room.update_roulette_chips(_roulette_ui._bets)


func _on_roulette_spin_requested(bets: Dictionary) -> void:
	if _world == null or _world.casino_room == null:
		return
	var staked := 0
	for k in bets.keys():
		staked += int(bets[k])
	if staked <= 0:
		return
	if _quests:
		_quests.add_chips(-staked)
	_active_roulette_bets = bets.duplicate()
	_world.casino_room.update_roulette_chips(_active_roulette_bets)
	_world.casino_room.start_roulette_spin()


func _on_roulette_spin_finished(win_num: int) -> void:
	var won: int = RouletteOverlayScript.compute_payout(_active_roulette_bets, win_num)
	if won > 0 and _quests:
		_quests.add_chips(won)
	if won >= 250:
		AudioSfx.play_fanfare()
	elif won > 0:
		AudioSfx.play_coin()
	else:
		AudioSfx.play_brick_bump()
	if _world and _world.casino_room:
		_world.casino_room.update_roulette_chips({})
	if _roulette_ui and _in_roulette:
		_roulette_ui.on_spin_result(win_num, won, _quests.chips if _quests else 0)
	_active_roulette_bets.clear()
	if won > 0:
		_show_toast(ConfigManager.t("toast_roulette_win", "🎡 %s — +%d!") % [RouletteOverlayScript.pocket_color_tag(win_num), won])


func _exit_roulette_game() -> void:
	if _transitioning or not _in_roulette:
		return
	if _world and _world.casino_room and _world.casino_room.is_roulette_spinning():
		return
	_transitioning = true
	if _roulette_ui:
		_roulette_ui.close_overlay()
	AudioSfx.play_switch()
	var p_cam := _player.get_camera()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(_roulette_cam, "global_transform", p_cam.global_transform, 0.35)
	tw.tween_property(_roulette_cam, "fov", 74.0, 0.35)
	await tw.finished
	p_cam.current = true
	_in_roulette = false
	_transitioning = false
	_player.set_controls_active(true)
	_status_lbl.visible = false
	if _quest_hud_panel:
		_quest_hud_panel.visible = false


func _enter_buggy() -> void:
	if _in_buggy or _in_horse or _is_driving or _world == null or _world.desert_manager == null:
		return
	var bg := _world.desert_manager.get_buggy()
	if bg == null:
		return
	_in_buggy = true
	_player.set_controls_active(false)
	_player.visible = false
	_prompt_panel.visible = false
	bg.enter_vehicle()
	_show_toast(ConfigManager.t("toast_enter_buggy", "Пустельний Багі: WASD їзда, Shift нітро, F фари, V камера, E вихід."))


func _exit_buggy() -> void:
	if not _in_buggy or _world == null or _world.desert_manager == null:
		return
	var bg := _world.desert_manager.get_buggy()
	_in_buggy = false
	if bg:
		var exit_p := bg.exit_vehicle()
		_player.global_position = exit_p
		_player.velocity = Vector3.ZERO
	_player.visible = true
	_player.get_camera().current = true
	_player.set_controls_active(true)
	_world.set_world_focus(_player, true)


func _enter_horse() -> void:
	if _in_buggy or _in_horse or _is_driving or _world == null or _world.desert_manager == null:
		return
	var hs := _world.desert_manager.get_horse()
	if hs == null:
		return
	_in_horse = true
	_player.set_controls_active(false)
	_player.visible = false
	_prompt_panel.visible = false
	hs.enter_mount()
	_show_toast(ConfigManager.t("toast_enter_horse", "Верхи на скакуні: WASD рух, Shift галоп, Пробіл стрибок, E злізти."))


func _exit_horse() -> void:
	if not _in_horse or _world == null or _world.desert_manager == null:
		return
	var hs := _world.desert_manager.get_horse()
	_in_horse = false
	if hs:
		var exit_p := hs.exit_mount()
		_player.global_position = exit_p
		_player.velocity = Vector3.ZERO
	_player.visible = true
	_player.get_camera().current = true
	_player.set_controls_active(true)
	_world.set_world_focus(_player, true)


func _enter_lava_from_portal() -> void:
	if _world == null or _world.lava_realm == null or _player == null:
		return
	_world.lava_realm.enter_from_portal(_player)
	_world.set_world_focus(_player, true)
	if _world.weather:
		_world.weather.sync_visuals_now(false)
	AudioSfx.play_horror_teleport()
	_flash_horror_overlay(Color(1.0, 0.16, 0.04, 0.76))
	_show_toast(ConfigManager.t("toast_enter_lava"))


func _exit_lava_to_dungeon() -> void:
	if _world == null or _world.labyrinth == null or _player == null:
		return
	_world.labyrinth.teleport_player_random(_player)
	_world.set_world_focus(_player, true)
	if _world.weather:
		_world.weather.sync_visuals_now(false)
	_flash_horror_overlay(Color(0.24, 0.96, 0.88, 0.62))
	_show_toast(ConfigManager.t("toast_lava_exit"))


func _enter_asteroid_from_ufo(animate: bool = true) -> void:
	if _transitioning or _world == null or _world.asteroid_realm == null or _player == null:
		return
	_transitioning = true
	_ufo_flight_runs += 1
	_player.set_controls_active(false)
	_player.velocity = Vector3.ZERO
	_prompt_panel.visible = false
	var cam := _player.get_camera()

	if animate and is_instance_valid(cam):
		if is_instance_valid(_player._body_rig):
			_player._body_rig.visible = false
		_set_minigame_world_frozen(true)
		var ufo_root := _world.sky_clouds.get_node_or_null("HighestCometUFO") as Node3D if _world.sky_clouds else null
		var saucer := ufo_root.get_node_or_null("SaucerMeshRoot") as Node3D if is_instance_valid(ufo_root) else null
		var cpos: Vector3 = _world.sky_clouds.get_highest_comet_pos() if _world.sky_clouds else _player.global_position
		var cam_from := cpos + Vector3(0.0, 3.2, 10.5)
		var cam_to := cpos + Vector3(0.0, 48.0, 22.0)
		var base_rot_y := saucer.rotation.y if is_instance_valid(saucer) else 0.0
		AudioSfx.play_pipe_warp()
		_portal_overlay.visible = true
		_portal_overlay.color = Color(0.06, 0.16, 0.28, 0.0)
		var dep_tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		dep_tw.tween_method(func(t: float) -> void:
			if is_instance_valid(saucer):
				saucer.position = Vector3(0.0, lerpf(2.65, 44.0, t), lerpf(0.0, -10.0, t))
				saucer.rotation.y = base_rot_y + t * 5.8
			if is_instance_valid(cam):
				cam.global_position = cam_from.lerp(cam_to, t)
				cam.fov = lerpf(74.0, 88.0, t)
				var focus_p := (cpos + saucer.position) if is_instance_valid(saucer) else (cpos + Vector3(0.0, t * 38.0, 0.0))
				if cam.global_position.distance_squared_to(focus_p) > 0.5 and absf((focus_p - cam.global_position).normalized().y) < 0.96:
					cam.look_at(focus_p, Vector3.UP)
		, 0.0, 1.0, 0.85)
		dep_tw.tween_property(_portal_overlay, "color:a", 0.96, 0.30).set_delay(0.55)
		await dep_tw.finished
		if is_instance_valid(saucer):
			saucer.position = Vector3(0.0, 2.65, 0.0)
		_set_minigame_world_frozen(false)

	var landed: Vector3 = _world.asteroid_realm.enter_from_ufo(_player)
	_world.set_world_focus(_player, true)
	if _world.weather:
		_world.weather.sync_visuals_now(false)

	if animate and is_instance_valid(cam):
		var ast = _world.asteroid_realm
		var arr_ufo: Node3D = ast.get_arrival_ufo_node() if ast.has_method("get_arrival_ufo_node") else null
		ast.set("_ufo_hover_locked", true)
		var pad_world: Vector3 = ast.ASTEROID_ORIGIN + ast.ARRIVAL_LOCAL
		var arr_cam_from := pad_world + Vector3(0.0, 50.0, 26.0)
		var arr_cam_to := pad_world + Vector3(0.0, 3.6, 11.8)
		var arr_rot0 := arr_ufo.rotation.y if is_instance_valid(arr_ufo) else 0.0
		var arr_tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		arr_tw.tween_property(_portal_overlay, "color:a", 0.0, 0.32)
		arr_tw.tween_method(func(t: float) -> void:
			if is_instance_valid(arr_ufo):
				arr_ufo.position = Vector3(0.0, lerpf(44.0, 1.45, t), lerpf(-8.0, 0.0, t))
				arr_ufo.rotation.y = arr_rot0 + (1.0 - t) * 5.8
			if is_instance_valid(cam):
				cam.global_position = arr_cam_from.lerp(arr_cam_to, t)
				cam.fov = lerpf(88.0, 74.0, t)
				var focus_p := arr_ufo.global_position if is_instance_valid(arr_ufo) else (pad_world + Vector3(0.0, lerpf(44.0, 1.45, t), 0.0))
				if cam.global_position.distance_squared_to(focus_p) > 0.5 and absf((focus_p - cam.global_position).normalized().y) < 0.96:
					cam.look_at(focus_p, Vector3.UP)
		, 0.0, 1.0, 0.90)
		await arr_tw.finished
		if is_instance_valid(arr_ufo):
			arr_ufo.position = Vector3(0.0, 1.45, 0.0)
		ast.set("_ufo_hover_locked", false)
		cam.position = Vector3(0.0, PlayerController.EYE_HEIGHT, 0.0)
		cam.fov = 74.0
		_player.set_view_angles(0.0, 0.22)
		if is_instance_valid(_player._body_rig):
			_player._body_rig.visible = true
		_portal_overlay.visible = false

	AudioSfx.play_pipe_warp()
	_flash_horror_overlay(Color(0.24, 0.96, 1.0, 0.45))
	_show_toast(ConfigManager.t("toast_enter_asteroid"))
	_transitioning = false
	_player.set_controls_active(true)


func _exit_asteroid_to_comet(from_summit: bool = false, animate: bool = true) -> void:
	if _transitioning or _world == null or _world.sky_clouds == null or _player == null:
		return
	_transitioning = true
	_ufo_flight_runs += 1
	_player.set_controls_active(false)
	_player.velocity = Vector3.ZERO
	_prompt_panel.visible = false
	var cam := _player.get_camera()

	if animate and is_instance_valid(cam) and _world.asteroid_realm:
		if is_instance_valid(_player._body_rig):
			_player._body_rig.visible = false
		var ast = _world.asteroid_realm
		ast.set("_ufo_hover_locked", true)
		var ufo_n: Node3D = (ast.get_summit_ufo_node() if from_summit and ast.has_method("get_summit_ufo_node") else (ast.get_arrival_ufo_node() if ast.has_method("get_arrival_ufo_node") else null))
		var ufo_world := ufo_n.global_position if is_instance_valid(ufo_n) else _player.global_position
		var ufo_base_pos := ufo_n.position if is_instance_valid(ufo_n) else Vector3(0.0, 1.45, 0.0)
		var ufo_rot0 := ufo_n.rotation.y if is_instance_valid(ufo_n) else 0.0
		var cam_from := ufo_world + Vector3(0.0, 2.8, 11.5)
		var cam_to := ufo_world + Vector3(0.0, 54.0, 28.0)
		AudioSfx.play_pipe_warp()
		_portal_overlay.visible = true
		_portal_overlay.color = Color(0.06, 0.16, 0.28, 0.0)
		var dep_tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		dep_tw.tween_method(func(t: float) -> void:
			if is_instance_valid(ufo_n):
				ufo_n.position = ufo_base_pos + Vector3(0.0, lerpf(0.0, 48.0, t), 0.0)
				ufo_n.rotation.y = ufo_rot0 + t * 5.8
			if is_instance_valid(cam):
				cam.global_position = cam_from.lerp(cam_to, t)
				cam.fov = lerpf(74.0, 88.0, t)
				var look_p := ufo_n.global_position if is_instance_valid(ufo_n) else (ufo_world + Vector3(0.0, t * 44.0, 0.0))
				if cam.global_position.distance_squared_to(look_p) > 0.5 and absf((look_p - cam.global_position).normalized().y) < 0.96:
					cam.look_at(look_p, Vector3.UP)
		, 0.0, 1.0, 0.85)
		dep_tw.tween_property(_portal_overlay, "color:a", 0.96, 0.30).set_delay(0.55)
		await dep_tw.finished
		if is_instance_valid(ufo_n):
			ufo_n.position = ufo_base_pos
		ast.set("_ufo_hover_locked", false)

	var dest: Vector3 = _world.sky_clouds.get_highest_comet_pos() + Vector3(0.0, 0.08, 0.0)
	_player.global_position = dest
	_player.velocity = Vector3.ZERO
	_player._sky_airborne = true
	_player._on_comet_airborne = true
	_player._standing_cloud_idx = -1
	_player.reset_physics_interpolation()
	_world.sky_clouds._sync_all_saved_positions()
	_world.set_world_focus(_player, true)
	if _world.weather:
		_world.weather.sync_visuals_now(false)

	if animate and is_instance_valid(cam):
		_set_minigame_world_frozen(true)
		var h_root := _world.sky_clouds.get_node_or_null("HighestCometUFO") as Node3D
		var saucer_h := h_root.get_node_or_null("SaucerMeshRoot") as Node3D if is_instance_valid(h_root) else null
		var h_rot0 := saucer_h.rotation.y if is_instance_valid(saucer_h) else 0.0
		var cam_land_from := dest + Vector3(0.0, 48.0, 22.0)
		var cam_land_to := dest + Vector3(0.0, 3.2, 10.5)
		var land_tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		land_tw.tween_property(_portal_overlay, "color:a", 0.0, 0.32)
		land_tw.tween_method(func(t: float) -> void:
			if is_instance_valid(saucer_h):
				saucer_h.position = Vector3(0.0, lerpf(44.0, 2.65, t), lerpf(-10.0, 0.0, t))
				saucer_h.rotation.y = h_rot0 + (1.0 - t) * 5.8
			if is_instance_valid(cam):
				cam.global_position = cam_land_from.lerp(cam_land_to, t)
				cam.fov = lerpf(88.0, 74.0, t)
				var focus_p := (dest + saucer_h.position) if is_instance_valid(saucer_h) else (dest + Vector3(0.0, lerpf(44.0, 2.65, t), 0.0))
				if cam.global_position.distance_squared_to(focus_p) > 0.5 and absf((focus_p - cam.global_position).normalized().y) < 0.96:
					cam.look_at(focus_p, Vector3.UP)
		, 0.0, 1.0, 0.90)
		await land_tw.finished
		if is_instance_valid(saucer_h):
			saucer_h.position = Vector3(0.0, 2.65, 0.0)
		cam.position = Vector3(0.0, PlayerController.EYE_HEIGHT, 0.0)
		cam.fov = 74.0
		_player.set_view_angles(0.0, -0.04)
		if is_instance_valid(_player._body_rig):
			_player._body_rig.visible = true
		_portal_overlay.visible = false
		_set_minigame_world_frozen(false)

	AudioSfx.play_pipe_warp()
	_flash_horror_overlay(Color(0.32, 0.90, 1.0, 0.45))
	_show_toast(ConfigManager.t("toast_exit_asteroid"))
	_transitioning = false
	_player.set_controls_active(true)
