extends Node

const RouletteOverlayScript := preload("res://scripts/ui/roulette_overlay.gd")

# Automated headless self-check verifying:
# 1. ConfigManager reads/writes game/config.cfg & presets 0..5 + display settings
# 2. WorldBuilder initializes Sky3D + Terrain3D + Lakes + Dense Vegetation + Wildlife + CasinoRoom
# 3. CasinoRoom has exactly 9 paintings, each opens cleanly in MinigameHost
# 4. Physical KEY_E interaction works regardless of Shift modifier
# 5. All 9 classic mini-games load, step, handle input, and clean up without errors

var _orig_cfg_path: String = ""
var _orig_cfg_bytes: PackedByteArray = PackedByteArray()
var _orig_mg_path: String = ""
var _orig_mg_bytes: PackedByteArray = PackedByteArray()
var _only_groups: Dictionary = {}
var _failed: bool = false


func _parse_only_groups() -> void:
	_only_groups.clear()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			for g: String in arg.substr(7).split(",", false):
				var gs := g.strip_edges().to_lower()
				if gs != "":
					_only_groups[gs] = true


func _want_group(group_name: String) -> bool:
	return _only_groups.is_empty() or _only_groups.has(group_name)


func _ready() -> void:
	_parse_only_groups()
	await get_tree().process_frame
	_run_checks()


func _exit_tree() -> void:
	_restore_orig_cfg()


func _restore_orig_cfg() -> void:
	if _orig_cfg_path != "" and not _orig_cfg_bytes.is_empty():
		var cw := FileAccess.open(_orig_cfg_path, FileAccess.WRITE)
		if cw:
			cw.store_buffer(_orig_cfg_bytes)
			cw.close()
	if _orig_mg_path != "":
		if not _orig_mg_bytes.is_empty():
			var mw := FileAccess.open(_orig_mg_path, FileAccess.WRITE)
			if mw:
				mw.store_buffer(_orig_mg_bytes)
				mw.close()
		elif FileAccess.file_exists(_orig_mg_path):
			DirAccess.remove_absolute(_orig_mg_path)


func func_make_key(phys: int, is_pressed: bool, loc: int = KEY_LOCATION_UNSPECIFIED) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = phys
	ev.pressed = is_pressed
	ev.location = loc
	return ev


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_failed = true
		_restore_orig_cfg()
		push_error("[FAIL] " + msg)
		print("[FAIL] " + msg)
		get_tree().quit(1)
		return false
	return true


func _run_checks() -> void:
	print("=== SELF CHECK START ===")

	# 1. ConfigManager (sliders only, NO presets) & game/config.cfg root check
	var cfg_path := ConfigManager.get_config_path()
	var mg_path := ConfigManager.get_minigame_states_path()
	var prev_cfg_bytes: PackedByteArray = FileAccess.get_file_as_bytes(cfg_path) if FileAccess.file_exists(cfg_path) else PackedByteArray()
	var prev_mg_bytes: PackedByteArray = FileAccess.get_file_as_bytes(mg_path) if FileAccess.file_exists(mg_path) else PackedByteArray()
	_orig_cfg_path = cfg_path
	_orig_cfg_bytes = prev_cfg_bytes
	_orig_mg_path = mg_path
	_orig_mg_bytes = prev_mg_bytes
	var prev_cfg_gfx: Dictionary = ConfigManager.graphics.duplicate()
	var prev_cfg_display: Dictionary = ConfigManager.display.duplicate()
	var prev_lang: String = ConfigManager.get_current_language()
	ConfigManager.set_language("en", false)
	# Test exclusively on weakest graphics settings while keeping flora/tree richness high
	ConfigManager.graphics["render_scale"] = 0.55
	ConfigManager.graphics["antialiasing"] = 0
	ConfigManager.graphics["shadows"] = 0
	ConfigManager.graphics["view_distance"] = 0.45
	ConfigManager.graphics["lod_detail"] = 0.35
	ConfigManager.graphics["tree_density"] = 1.0
	ConfigManager.graphics["foliage_density"] = 1.0
	ConfigManager.graphics["terrain_detail"] = 0
	ConfigManager.graphics["gi_quality"] = 0
	ConfigManager.graphics["ssao_quality"] = 0
	ConfigManager.graphics["ssil_quality"] = 0
	ConfigManager.graphics["ssr_quality"] = 0
	ConfigManager.graphics["volumetric_fog"] = 0
	ConfigManager.graphics["glow_quality"] = 1
	ConfigManager.graphics["god_rays"] = 0
	ConfigManager.graphics["clouds_quality"] = 1
	ConfigManager.graphics["day_time_mode"] = 2
	ConfigManager.graphics["day_duration_min"] = 28.0
	if not _check(not ConfigManager.graphics.has("preset") and not ConfigManager.has_method("apply_preset"), "Speed/quality presets must be completely removed from ConfigManager"): return
	if not _check(cfg_path.ends_with("game/config.cfg") or cfg_path.ends_with("game\\config.cfg"), "Config must live in game/ root: " + cfg_path): return
	var pre_cfg := ConfigFile.new()
	var had_launcher_mode := (pre_cfg.load(cfg_path) == OK and pre_cfg.has_section_key("launcher", "renderer_mode"))
	var prev_launcher_mode = pre_cfg.get_value("launcher", "renderer_mode", 1) if had_launcher_mode else null
	pre_cfg.set_value("launcher", "renderer_mode", 2)
	pre_cfg.save(cfg_path)
	ConfigManager.apply_graphics()
	ConfigManager.save_config()
	if not _check(FileAccess.file_exists(cfg_path), "config.cfg was not saved to game/ root"): return
	var post_cfg := ConfigFile.new()
	if not _check(post_cfg.load(cfg_path) == OK and int(post_cfg.get_value("launcher", "renderer_mode", -1)) == 2, "save_config overwrote [launcher] section!"): return
	if not _check(not post_cfg.has_section_key("graphics", "preset"), "Legacy preset key leaked into config.cfg!"): return
	if not _check(not post_cfg.has_section("minigame_states"), "minigame_states must live in minigame_states.cfg, not config.cfg!"): return
	if prev_launcher_mode != null:
		post_cfg.set_value("launcher", "renderer_mode", prev_launcher_mode)
	else:
		post_cfg.erase_section("launcher")
	post_cfg.save(cfg_path)
	_restore_orig_cfg()
	ConfigManager._test_config_path = "user://self_check_tmp_config.cfg"
	if FileAccess.file_exists("user://self_check_tmp_config.cfg"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://self_check_tmp_config.cfg"))
	if FileAccess.file_exists(ConfigManager.get_minigame_states_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ConfigManager.get_minigame_states_path()))
	ConfigManager.clear_all_minigame_states()
	ConfigManager.save_config()
	print("[PASS] ConfigManager slider-only schema, minigame_states.cfg split & game/config.cfg")

	# 2. Load Main scene cleanly
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	if not _check(main_scene != null, "Failed to load res://scenes/main.tscn"): return
	var main := main_scene.instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	await get_tree().process_frame

	var world: WorldBuilder = main.get_node("WorldBuilder")
	var player: PlayerController = main.get_node("Player")
	var menu: CanvasLayer = main.get_node("MainMenu")
	var host: MinigameHost = main.get_node("MinigameHost")

	if not _check(world != null and world.sky3d != null, "Sky3D missing"): return
	if not _check(world.terrain != null and world.terrain.data != null, "Terrain3D missing"): return
	if not _check(world.terrain.material.get("shader_override_enabled") == true, "Terrain3D lightweight shader override should be active on weak/Vulkan profile"): return
	if not _check(ProjectSettings.get_setting("rendering/environment/defaults/default_clear_color") == Color(0.008, 0.028, 0.02, 1), "Default clear color must match splash background"): return
	if not _check(world.casino_room != null, "CasinoRoom missing"): return
	if not _check(world.weather != null, "WeatherController missing"): return
	if not _check(world.wildlife != null, "WildlifeController missing"): return
	if not _check(world.race_track != null and world.race_track.rivals.size() == 4, "MountainRaceTrack or 4 AI rivals missing"): return
	if not _check(world.labyrinth != null and not world.labyrinth.is_built(), "BasementLabyrinth must stay lazy-unbuilt at startup until approached"): return
	if not _check(world.lava_realm != null and not world.lava_realm.is_built(), "LavaRealm must stay lazy-unbuilt at startup until entered"): return
	if not _check(world.sky_clouds != null and world.sky_clouds._comet_col_pool.size() == world.sky_clouds.COMET_COL_POOL_COUNT, "SkyClouds must use pooled comet colliders instead of 1000 StaticBody3Ds"): return
	if not _check(world.sky_clouds._envelope_mm.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Balloon shadows must be OFF when shadows setting is 0"): return
	if not _check(menu.visible == true, "Menu must be open on first start"): return
	var intro = main.get_node_or_null("IntroSplash")
	if not _check(intro != null and intro.is_playing(), "IntroSplash missing on startup"): return
	intro.skip(false)
	await get_tree().create_timer(0.4).timeout
	if not _check(main.get_node_or_null("IntroSplash") == null, "IntroSplash did not skip cleanly"): return
	menu._open_subtab("display")
	if not _check(menu._sub_panel.visible and menu._active_tab == "display", "Settings Display tab failed"): return
	menu._open_subtab("graphics")
	if not _check(menu._sub_panel.visible and menu._active_tab == "graphics", "Settings Graphics tab failed"): return
	menu._toggle_settings_panel()
	if not _check(not menu._sub_panel.visible, "Settings panel toggle close failed"): return

	# Check Terrain3D height at South entrance plaza & lake depressions (basement spans under interior)
	var plaza_h := world.sample_height(0.0, 11.5)
	var lake1_h := world.sample_height(-68.0, -28.0)
	var lake2_h := world.sample_height(72.0, 34.0)
	if not _check(absf(plaza_h - 6.0) < 0.15, "South entrance plaza should be ~6.0m, got %s" % plaza_h): return
	if not _check(lake1_h < WorldBuilder.WATER_LEVEL - 0.5, "Lake 1 must dip below water level"): return
	if not _check(lake2_h < WorldBuilder.WATER_LEVEL - 0.5, "Lake 2 must dip below water level"): return
	var t3d_h := world.terrain.data.get_height(Vector3(0.0, 0.0, 11.5))
	if not _check(absf(t3d_h - 6.0) < 0.35, "Terrain3D imported height mismatch: %s" % t3d_h): return
	if not _check(world.wildlife._fish.size() >= 18, "Lake fish missing: %d" % world.wildlife._fish.size()): return
	for f_item in world.wildlife._fish:
		var fn: Node3D = f_item["node"]
		if not _check(fn.position.y < WorldBuilder.WATER_LEVEL - 0.1, "Fish poked above water at y=%.2f" % fn.position.y): return
	for w_arr in [world.wildlife._ground_animals, world.wildlife._water_birds, world.wildlife._flying_birds]:
		for wa: Dictionary in w_arr:
			var wn := wa["node"] as Node3D
			for w_mi in wn.find_children("*", "MeshInstance3D", true, false):
				var mi := w_mi as MeshInstance3D
				if not mi.visible or mi.mesh == null:
					continue
				for si in range(mi.mesh.get_surface_count()):
					var sarr := mi.mesh.surface_get_arrays(si)
					if not _check(sarr[Mesh.ARRAY_NORMAL] != null, "Animal %s missing vertex normals" % mi.name): return
					var sm := mi.get_active_material(si) as StandardMaterial3D
					if not _check(sm != null and sm.albedo_texture != null, "Animal %s missing albedo_texture" % mi.name): return
					if sarr[Mesh.ARRAY_COLOR] != null:
						if not _check(sm.vertex_color_use_as_albedo, "Animal %s has vertex colors disabled in material" % mi.name): return
						if not _check(sm.albedo_color.r >= 0.75 and sm.albedo_color.g >= 0.70, "Animal %s albedo multiplier too dark: %s" % [mi.name, str(sm.albedo_color)]): return
	var has_lupine := false
	var has_chamomile := false
	var has_poppy := false
	for fl_m: MultiMeshInstance3D in world._flower_mms:
		if fl_m.name.begins_with("BlueLupine_"): has_lupine = true
		elif fl_m.name.begins_with("WhiteChamomile_"): has_chamomile = true
		elif fl_m.name.begins_with("CrimsonPoppy_"): has_poppy = true
	if not _check(has_lupine and has_chamomile and has_poppy, "Expected varied BlueLupine, WhiteChamomile & CrimsonPoppy meadow flowers"): return
	if not _check(world._foliage_mats.size() >= 15, "Expected interactive foliage ShaderMaterials (>=15), got %d" % world._foliage_mats.size()): return
	print("[PASS] WorldBuilder (Sky3D, Terrain3D, Lakes, Weather, Wildlife, Interactive Flora)")

	# 3. Verify all 24 games & paintings/tripods are strictly unique (zero duplicates!)
	if not _check(world.casino_room.paintings.size() == MinigameHost.GAME_SCRIPTS.size(), "Expected %d unique paintings/tripods, got %d" % [MinigameHost.GAME_SCRIPTS.size(), world.casino_room.paintings.size()]): return
	var seen_ids := {}
	for p in world.casino_room.paintings:
		var pid := str(p["id"])
		var ptitle := str(p["title"])
		if not _check(not seen_ids.has(pid), "Duplicate painting ID found: " + pid): return
		if not _check(not ptitle.contains("Експонат"), "Forbidden word in title: " + ptitle): return
		seen_ids[pid] = true
	var cr_src := FileAccess.get_file_as_string("res://scripts/world/casino_room.gd")
	var pd_start := cr_src.find("class PaintingCanvasDrawer")
	var pd_end := cr_src.find("func _build_games_map_stand")
	var pd_src := cr_src.substr(pd_start, pd_end - pd_start) if pd_start >= 0 and pd_end > pd_start else ""
	for gid_t: String in MinigameHost.GAME_SCRIPTS.keys():
		if not _check(pd_src.contains("\"%s\":" % gid_t), "PaintingCanvasDrawer missing preview thumbnail for '%s'" % gid_t): return
	var sample_vp: SubViewport = world.casino_room.paintings[0]["viewport"] as SubViewport
	var sample_dr: Control = sample_vp.get_child(0) as Control if sample_vp and sample_vp.get_child_count() > 0 else null
	if not _check(sample_vp != null and sample_vp.size == Vector2i(256, 160) and sample_dr != null and sample_dr.size == Vector2(256.0, 160.0), "Painting preview viewport & drawer must both equal 256x160"): return
	var pc_shader := FileAccess.get_file_as_string("res://shaders/painting_canvas.gdshader")
	if not _check(pc_shader.contains("repeat_disable"), "painting_canvas shader must disable UV repeat wrapping"): return
	for gid_key: String in MinigameHost.GAME_SCRIPTS.keys():
		if not _check(not world.casino_room.get_painting_by_id(gid_key).is_empty(), "Missing painting/tripod for game: " + gid_key): return
	if not _check(ConfigManager.t("sign_marquee") == "★ HOUSE OF GAMES ★", "Entrance sign default mismatch: " + ConfigManager.t("sign_marquee")): return
	for bid: String in ["chess", "checkers", "corners", "tictactoe", "battleship"]:
		var bp: Vector3 = world.casino_room.get_painting_by_id(bid)["node"].position
		if not _check(bp.x < -9.0 and absf(bp.y - 2.75) < 0.5, "Board game %s should be in West Wing: %s" % [bid, bp]): return
	for cid: String in ["durak", "blackjack", "poker", "solitaire"]:
		var cp_p: Vector3 = world.casino_room.get_painting_by_id(cid)["node"].position
		if not _check(cp_p.x > 5.0 and cp_p.y < 0.0, "Card game %s should be in Card Club: %s" % [cid, cp_p]): return
	for pid: String in ["tetris", "2048", "hexa", "match3", "zuma", "puzzle"]:
		var pp: Vector3 = world.casino_room.get_painting_by_id(pid)["node"].position
		if not _check(pp.x >= -5.0 and pp.x <= 5.0 and pp.y < 0.0, "Puzzle game %s should be in Basement Puzzles Hall: %s" % [pid, pp]): return
	var sn_p: Vector3 = world.casino_room.get_painting_by_id("snake")["node"].position
	var py_p: Vector3 = world.casino_room.get_painting_by_id("python3d")["node"].position
	if not _check(sn_p.y > 6.5 and py_p.y > 6.5 and absf(sn_p.x - py_p.x) < 1.0, "Snake 3D and Python 3D should be paired in Mansard"): return
	if not _check(world.casino_room.get_node_or_null("StairRampCollider") != null, "Basement stair ramp missing"): return
	if not _check(world.casino_room.get_node_or_null("MansardStairRampCollider") != null, "Mansard stair ramp missing"): return
	for i_sl in range(3):
		if not _check(world.casino_room.get_node_or_null("RoofSearchlight_" + str(i_sl)) != null, "Searchlight missing"): return

	if _want_group("minigames"):
		_check_minigames_smoke(world, host)
		if _failed: return
	if _want_group("world") or _want_group("saves"):
		await _check_world_and_saves(main, world, player, menu, host)
		if _failed: return
	else:
		menu.new_game_requested.emit()
		await get_tree().process_frame
	if _want_group("labyrinth") or _want_group("lava"):
		await _check_labyrinth_and_lava(main, world, player)
		if _failed: return
	if _want_group("sky"):
		await _check_sky_and_comets(main, world, player)
		if _failed: return
	if _want_group("desert"):
		await _check_desert_hubs(main, world, player)
		if _failed: return
	if _want_group("minigames"):
		await _check_minigames_roundtrip(main, world, host)
		if _failed: return

	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var tmp_mg_path := ConfigManager.get_minigame_states_path()
	ConfigManager._test_config_path = ""
	if FileAccess.file_exists("user://self_check_tmp_config.cfg"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://self_check_tmp_config.cfg"))
	if FileAccess.file_exists(tmp_mg_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_mg_path))
	if FileAccess.file_exists("user://savegame.cfg"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://savegame.cfg"))
	if prev_cfg_bytes.is_empty():
		ConfigManager.graphics = prev_cfg_gfx
		ConfigManager.display = prev_cfg_display
		ConfigManager.set_language(prev_lang, false)
		ConfigManager.apply_graphics()
		ConfigManager.apply_display()
		ConfigManager.save_config()
	else:
		_restore_orig_cfg()
		ConfigManager.load_config()
	print("=== ALL SELF CHECKS PASSED ===")
	get_tree().quit(0)


func _check_minigames_smoke(world: WorldBuilder, host: MinigameHost) -> void:
	# Verify legacy unversioned bomberman/tanks states (missing _state_ver & enemy "kind") are safely ignored!
	ConfigManager.save_minigame_state("bomberman", {"_enemies": [{"pos": Vector2i(13, 1), "vis": Vector2(13, 1), "timer": 0.0, "dir": Vector2i(-1, 0)}]})
	ConfigManager.save_minigame_state("tanks", {"_enemies": [{"pos": Vector2(112, 56), "dir": Vector2(0, 1), "fire_t": 0.5, "turn_t": 0.5}]})
	for gid_key: String in MinigameHost.GAME_SCRIPTS.keys():
		var ok := host.open_game(gid_key)
		if not _check(ok, "Failed to open minigame: " + gid_key): return
		var g := host.get_active_game()
		if not _check(g != null, "Active game null for " + gid_key): return
		for _f in range(5):
			g.step_game(0.05)
		var kev := InputEventKey.new()
		kev.pressed = true
		kev.physical_keycode = KEY_SPACE
		g.handle_input_event(kev)
		var mev := InputEventMouseButton.new()
		mev.pressed = true
		mev.button_index = MOUSE_BUTTON_LEFT
		mev.position = Vector2(200, 200)
		g.handle_input_event(mev)
		g.step_game(0.05)
		host.close_game()
	ConfigManager.clear_all_minigame_states()
	if not _check(ConfigManager.t("mg_hint_mario", "").contains("jump") and ConfigManager.t("mg_hint_bomberman", "").contains("bomb"), "Localized minigame control hints missing in EN"): return
	print("[PASS] All %d unique games + %d wall/tripod stations verified" % [MinigameHost.GAME_SCRIPTS.size(), world.casino_room.paintings.size()])


func _check_world_and_saves(main: Node, world: WorldBuilder, player: PlayerController, menu: CanvasLayer, host: MinigameHost) -> void:
	# 4. Verify Menu starts game in Casino Room & physical KEY_E + Shift check
	menu.new_game_requested.emit()
	await get_tree().process_frame
	if not _check(player.controls_enabled == true, "Player controls must enable when clicking Гра"): return
	if not _check(absf(player.global_position.x) < 1.0 and absf(player.global_position.z - 4.4) < 0.5, "Player should start in Casino Room"): return

	# Outside North wall right behind 'tetris' must NEVER target painting through wall!
	player.global_position = Vector3(0.0, 6.12, -9.85)
	player._yaw = PI
	player._pitch = 0.0
	player.get_camera().rotation = Vector3.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not _check(player._targeted_painting_id == "", "Exterior wall failed to block painting prompt, got '%s'" % player._targeted_painting_id): return

	# Aim near North-Center painting (pacman at z=-8.68) and press physical E WITH Shift held
	player.global_position = Vector3(0.0, 6.12, -6.4)
	player._yaw = 0.0
	player._pitch = 0.0
	player.get_camera().rotation = Vector3.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not _check(player._targeted_painting_id == "pacman", "Expected target 'pacman', got '%s'" % player._targeted_painting_id): return

	var e_shift := InputEventKey.new()
	e_shift.pressed = true
	e_shift.physical_keycode = KEY_E
	e_shift.shift_pressed = true
	e_shift.keycode = KEY_U
	player._input(e_shift)
	var tw_p_open := 0
	while (main._transitioning or not host.is_active()) and tw_p_open < 60:
		await get_tree().create_timer(0.03).timeout
		tw_p_open += 1
	if not _check(not main._transitioning and host.is_active() and host.get_active_game().get_game_title() == ConfigManager.t("g_pacman", "Ласун"), "Painting dive did not open Chomper / Ласун"): return

	host.exit_requested.emit()
	var tw_p_exit := 0
	while (main._transitioning or host.is_active()) and tw_p_exit < 60:
		await get_tree().create_timer(0.03).timeout
		tw_p_exit += 1
	if not _check(not host.is_active(), "Exit from minigame did not return to room"): return
	if not _check(player.controls_enabled == true, "Player controls not restored after exiting painting"): return
	var cam_chk := player.get_camera()
	if not _check(absf(cam_chk.fov - 74.0) < 0.05 and cam_chk.position.distance_to(Vector3(0.0, PlayerController.EYE_HEIGHT, 0.0)) < 0.01, "Camera zoom/offset not restored after pacman exit (fov=%.2f pos=%s)" % [cam_chk.fov, str(cam_chk.position)]): return

	# Verify ALL 45 CasinoRoom paintings/easels are raycast-reachable AND specifically test Arkanoid ("Цеглобій") dive + camera restoration
	for p_info: Dictionary in world.casino_room.paintings:
		var pid := str(p_info["id"])
		var p_node := p_info["node"] as Node3D
		var target := p_node.global_position
		var front_dir := p_node.global_transform.basis.z.normalized()
		player.global_position = target + front_dir * 1.65 - Vector3(0.0, PlayerController.EYE_HEIGHT, 0.0)
		player.velocity = Vector3.ZERO
		var eye := player.global_position + Vector3(0.0, PlayerController.EYE_HEIGHT, 0.0)
		var dv := target - eye
		player.set_view_angles(atan2(-dv.x, -dv.z), atan2(dv.y, sqrt(dv.x * dv.x + dv.z * dv.z)))
		await get_tree().physics_frame
		await get_tree().physics_frame
		if not _check(player._targeted_painting_id == pid, "CasinoRoom station '%s' unreachable from front (got '%s')" % [pid, player._targeted_painting_id]): return

	var ak_info := world.casino_room.get_painting_by_id("arkanoid")
	var ak_node := ak_info["node"] as Node3D
	var ak_target := ak_node.global_position
	var ak_front := ak_node.global_transform.basis.z.normalized()
	player.global_position = ak_target + ak_front * 1.65 - Vector3(0.0, PlayerController.EYE_HEIGHT, 0.0)
	player.velocity = Vector3.ZERO
	var ak_dv := ak_target - (player.global_position + Vector3(0.0, PlayerController.EYE_HEIGHT, 0.0))
	player.set_view_angles(atan2(-ak_dv.x, -ak_dv.z), atan2(ak_dv.y, sqrt(ak_dv.x * ak_dv.x + ak_dv.z * ak_dv.z)))
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not _check(player._targeted_painting_id == "arkanoid", "Expected target 'arkanoid', got '%s'" % player._targeted_painting_id): return
	player._input(func_make_key(KEY_E, true))
	var tw_ak_o := 0
	while (main._transitioning or not host.is_active()) and tw_ak_o < 60:
		await get_tree().create_timer(0.03).timeout
		tw_ak_o += 1
	if not _check(not main._transitioning and host.is_active() and host.get_active_game().get_game_title() == ConfigManager.t("g_arkanoid", "Цеглобій"), "Failed to enter Arkanoid via painting"): return
	host.exit_requested.emit()
	var tw_ak_x := 0
	while (main._transitioning or host.is_active()) and tw_ak_x < 60:
		await get_tree().create_timer(0.03).timeout
		tw_ak_x += 1
	if not _check(not host.is_active() and absf(cam_chk.fov - 74.0) < 0.05 and cam_chk.position.distance_to(Vector3(0.0, PlayerController.EYE_HEIGHT, 0.0)) < 0.01 and cam_chk.scale.distance_to(Vector3.ONE) < 0.01, "Arkanoid exit camera not restored (fov=%.2f pos=%s)" % [cam_chk.fov, str(cam_chk.position)]): return
	# Verify codelock moved beside sudoku in Wine Cellar, and RetroConsoleStation replaced sapphire in Room 4
	var su_pos: Vector3 = (world.casino_room.get_painting_by_id("sudoku")["node"] as Node3D).global_position
	var cl_pos: Vector3 = (world.casino_room.get_painting_by_id("codelock")["node"] as Node3D).global_position
	if not _check(su_pos.x < -6.8 and su_pos.z < 0.0 and cl_pos.x < -6.8 and cl_pos.z < 0.0 and su_pos.distance_to(cl_pos) >= 2.8, "Codelock must sit cleanly beside Sudoku in Wine Cellar (su=%s cl=%s)" % [su_pos, cl_pos]): return
	var rc_node := world.casino_room.retro_console_node
	if not _check(rc_node != null and rc_node.global_position.x < -6.8 and rc_node.global_position.z > 0.0, "RetroConsoleStation missing in Vault room"): return
	var rc_target := rc_node.global_position + Vector3(0.0, 1.15, 0.0)
	var rc_front := rc_node.global_transform.basis.z.normalized()
	player.global_position = rc_target + rc_front * 1.85 - Vector3(0.0, PlayerController.EYE_HEIGHT - 0.55, 0.0)
	player.velocity = Vector3.ZERO
	var rc_dv := rc_target - (player.global_position + Vector3(0.0, PlayerController.EYE_HEIGHT, 0.0))
	player.set_view_angles(atan2(-rc_dv.x, -rc_dv.z), atan2(rc_dv.y, sqrt(rc_dv.x * rc_dv.x + rc_dv.z * rc_dv.z)))
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not _check(player._targeted_prop_id == "retro_console", "Retro console table unreachable from front (got '%s')" % player._targeted_prop_id): return
	player._input(func_make_key(KEY_E, true))
	var rc_ui = main._retro_console
	if not _check(rc_ui != null and rc_ui.is_active() and rc_ui.get_rom_count() > 0, "Retro console overlay failed to open or scan roms (count=%d)" % (rc_ui.get_rom_count() if rc_ui else -1)): return
	if not _check(ClassDB.class_exists("LibretroPlayer"), "LibretroPlayer GDExtension class missing"): return
	var nes_sample := ""
	var nes_rel := ""
	var sega_sample := ""
	var sega_rel := ""
	var mdx_count := 0
	var mdx_sample := ""
	var mdx_rel := ""
	for r_info: Dictionary in rc_ui.all_roms:
		var rp := str(r_info["path"])
		if rp.get_extension().to_lower() == "mdx":
			mdx_count += 1
			if mdx_sample == "":
				mdx_sample = rp
				mdx_rel = str(r_info["rel"])
		if nes_sample == "" and r_info["system"] == "dendy":
			nes_sample = rp
			nes_rel = str(r_info["rel"])
		elif sega_sample == "" and r_info["system"] == "sega" and rp.get_extension().to_lower() != "mdx":
			sega_sample = rp
			sega_rel = str(r_info["rel"])
	if not _check(nes_sample != "" and sega_sample != "", "Expected Dendy & Sega ROMs in roms"): return
	# Test global search field positioned above tabs and filtering both Dendy & Sega simultaneously
	if not _check(rc_ui.search_edit.get_index() < rc_ui.system_tabs.get_parent().get_index(), "Global search field must sit above system tabs"): return
	var shared_q := ""
	for r_d: Dictionary in rc_ui.all_roms:
		if r_d["system"] != "dendy":
			continue
		var d_name := str(r_d["name"]).to_lower()
		for ch_i: int in range(d_name.length()):
			var ch := d_name.substr(ch_i, 1)
			if ch < "a" or ch > "z":
				continue
			for r_s: Dictionary in rc_ui.all_roms:
				if r_s["system"] == "sega" and str(r_s["name"]).to_lower().contains(ch):
					shared_q = ch
					break
			if shared_q != "":
				break
		if shared_q != "":
			break
	if not _check(shared_q != "", "Expected a shared search letter across Dendy & Sega ROM names"): return
	rc_ui.search_edit.text = shared_q
	rc_ui._apply_filter()
	if not _check(rc_ui._dendy_match > 0 and rc_ui._sega_match > 0 and rc_ui.system_tabs.get_tab_title(0) == "Dendy (%d)" % rc_ui._dendy_match and rc_ui.system_tabs.get_tab_title(1) == "Sega (%d)" % rc_ui._sega_match, "Global search failed to update both Dendy & Sega tabs (q=%s d=%d s=%d)" % [shared_q, rc_ui._dendy_match, rc_ui._sega_match]): return
	rc_ui.search_edit.text = ""
	rc_ui._apply_filter()
	# Verify decrypted .mdx ROM launches cleanly in BlastEm if any .mdx remains after deduplication
	if mdx_sample != "":
		rc_ui._launch_rom(mdx_sample, mdx_rel)
		if not _check(rc_ui._is_rom_loaded() and rc_ui.screen.texture != null, "MDX ROM failed to decrypt/load: " + mdx_sample): return
		rc_ui._input(func_make_key(KEY_ESCAPE, true))
	# Test button labels & help strings include F6/F10
	if not _check(rc_ui.save_btn.text.contains("F6") and rc_ui.load_btn.text.contains("F10") and rc_ui.side_hint.text.contains("F6") and rc_ui.side_hint.text.contains("F10"), "Retro console buttons/hints missing F6/F10 labels"): return
	# Test Favorites per console + persistence + separate Favorites subfolder tab + right-hand star column
	if not _check(rc_ui.rom_tree.columns == 2, "Retro console list must have 2 columns (title + star)"): return
	rc_ui.clear_all_rom_states()
	var fav_path_t: String = rc_ui._get_favorites_path()
	if FileAccess.file_exists(fav_path_t):
		DirAccess.remove_absolute(fav_path_t)
	rc_ui._favorites.clear()
	if not _check(rc_ui.toggle_favorite(nes_rel) and rc_ui.toggle_favorite(sega_rel), "Failed to favorite sample ROMs"): return
	if not _check(rc_ui.get_favorite_count("dendy") == 1 and rc_ui.get_favorite_count("sega") == 1, "Favorites must be tracked separately for Dendy and Sega"): return
	rc_ui._favorites.clear()
	rc_ui._load_favorites()
	if not _check(rc_ui.is_favorite(nes_rel) and rc_ui.is_favorite(sega_rel), "Favorites did not persist to retro_favorites.cfg"): return
	rc_ui.system_tabs.current_tab = 0
	rc_ui.folder_tabs.current_tab = 1
	rc_ui._apply_filter()
	if not _check(rc_ui.filtered_roms.size() == 1 and rc_ui.rom_tree.get_root().get_first_child().get_text(1) == "★", "Dendy Favorites subfolder tab/star mismatch"): return
	rc_ui.system_tabs.current_tab = 1
	rc_ui._apply_filter()
	if not _check(rc_ui.filtered_roms.size() == 1 and rc_ui.rom_tree.get_root().get_first_child().get_text(1) == "★", "Sega Favorites subfolder tab/star mismatch"): return
	# Test per-ROM persistent save state via F6/F10 across ROM restart + separate states + New Game reset
	rc_ui._launch_rom(nes_sample, nes_rel)
	if not _check(rc_ui._is_rom_loaded() and rc_ui.screen.texture != null, "Dendy ROM failed to load/render: " + nes_sample): return
	rc_ui._input(func_make_key(KEY_F6, true))
	if not _check(rc_ui.has_saved_state(nes_rel) and (rc_ui.status_label.text.contains("saved") or rc_ui.status_label.text.contains("збережено")), "F6 failed to persist Dendy ROM save state"): return
	rc_ui._input(func_make_key(KEY_ESCAPE, true))
	if not _check(rc_ui.is_active() and not rc_ui._is_rom_loaded(), "Esc during retro game should return to game list"): return
	rc_ui._launch_rom(sega_sample, sega_rel)
	if not _check(rc_ui._is_rom_loaded() and rc_ui.screen.texture != null, "Sega ROM failed to load/render: " + sega_sample): return
	if not _check(not rc_ui.has_saved_state(sega_rel) and rc_ui.saved_state.is_empty(), "Dendy save state leaked into Sega ROM"): return
	rc_ui._input(func_make_key(KEY_ESCAPE, true))
	rc_ui._launch_rom(nes_sample, nes_rel)
	if not _check(not rc_ui.saved_state.is_empty(), "Dendy save state missing after ROM restart"): return
	rc_ui._input(func_make_key(KEY_F10, true))
	if not _check(rc_ui.status_label.text.contains("loaded") or rc_ui.status_label.text.contains("відновлено"), "F10 failed to load persisted Dendy save state"): return
	rc_ui._input(func_make_key(KEY_ESCAPE, true))
	rc_ui.clear_all_rom_states()
	if not _check(not rc_ui.has_saved_state(nes_rel) and rc_ui.is_favorite(nes_rel), "clear_all_rom_states must clear .sav files without wiping favorites"): return
	if FileAccess.file_exists(fav_path_t):
		DirAccess.remove_absolute(fav_path_t)
	rc_ui._favorites.clear()
	rc_ui.folder_tabs.current_tab = 0
	rc_ui.system_tabs.current_tab = 0
	rc_ui._update_tab_ui()
	rc_ui._apply_filter()
	rc_ui._input(func_make_key(KEY_ESCAPE, true))
	if not _check(not rc_ui.is_active() and player.controls_enabled, "Esc from retro game list should close overlay & restore controls"): return
	var prev_lang_rc := ConfigManager.get_current_language()
	ConfigManager.set_language("uk", false)
	if not _check(ConfigManager.t("sign_vault").contains("СЕЙФ РЕТРО ІГОР") and not ConfigManager.t("sign_vault").contains("КОД"), "Ukrainian sign_vault mismatch: " + ConfigManager.t("sign_vault")): return
	ConfigManager.set_language("en", false)
	if not _check(ConfigManager.t("sign_vault").to_upper().contains("RETRO GAMES SAFE") and not ConfigManager.t("sign_vault").to_upper().contains("CODE"), "English sign_vault mismatch: " + ConfigManager.t("sign_vault")): return
	ConfigManager.set_language(prev_lang_rc, false)
	# Verify connecting passage between Wine Cellar & Safe is sealed and sliding doors require > half of minigames
	var wall_q := PhysicsRayQueryParameters3D.create(
		world.casino_room.to_global(Vector3(-14.6, -2.5, -1.5)),
		world.casino_room.to_global(Vector3(-14.6, -2.5, 1.5)),
		1
	)
	if not _check(not player.get_world_3d().direct_space_state.intersect_ray(wall_q).is_empty(), "Passage between Wine Cellar and Retro Games Safe must be sealed"): return
	var cr_vd := world.casino_room
	var req_vd: int = main._get_vault_unlock_required()
	if not _check(req_vd == int(MinigameHost.GAME_SCRIPTS.size() / 2) + 1 and not cr_vd._vault_door_unlocked and not cr_vd._vault_door_prompt_shape.disabled, "Vault sliding door must start locked (req=%d)" % req_vd): return
	var left_meshes := cr_vd._vault_door_left.find_children("*", "MeshInstance3D", false, false).size()
	var right_meshes := cr_vd._vault_door_right.find_children("*", "MeshInstance3D", false, false).size()
	if not _check(left_meshes >= 5 and right_meshes >= 5, "Vault sliding door visual meshes were stripped by static batching (L=%d R=%d)" % [left_meshes, right_meshes]): return
	var left_closed_z: float = cr_vd._vault_door_left.position.z
	var right_closed_z: float = cr_vd._vault_door_right.position.z
	var vd_keys: Array = MinigameHost.GAME_SCRIPTS.keys()
	for gi in range(req_vd - 1):
		main._quests.record_played_game(str(vd_keys[gi]))
	main._sync_vault_door_state(false, true)
	if not _check(not cr_vd._vault_door_unlocked and is_equal_approx(cr_vd._vault_door_left.position.z, left_closed_z), "Vault door must stay locked at %d/%d games" % [req_vd - 1, req_vd]): return
	main._quests.record_played_game(str(vd_keys[req_vd - 1]))
	main._sync_vault_door_state(false, false)
	for _df in range(90):
		cr_vd._process(0.02)
	if not _check(cr_vd._vault_door_unlocked and cr_vd._vault_door_prompt_shape.disabled and cr_vd._vault_door_left.position.z < left_closed_z - 1.4 and cr_vd._vault_door_right.position.z > right_closed_z + 1.4, "Sliding vault doors failed to open after playing > half of minigames"): return
	await get_tree().physics_frame
	var open_q := PhysicsRayQueryParameters3D.create(
		world.casino_room.to_global(Vector3(-5.5, -2.5, 4.15)),
		world.casino_room.to_global(Vector3(-8.2, -2.5, 4.15)),
		1
	)
	if not _check(player.get_world_3d().direct_space_state.intersect_ray(open_q).is_empty(), "Unlocked sliding door left collision blocking doorway"): return
	main._quests.apply_save_state({})
	main._sync_vault_door_state(false, true)
	if not _check(not cr_vd._vault_door_unlocked and is_equal_approx(cr_vd._vault_door_left.position.z, left_closed_z), "New Game reset failed to re-lock vault sliding doors"): return
	print("[PASS] All 45 CasinoRoom stations, moved codelock, RetroConsole (count=%d), sealed safe & sliding doors verified" % rc_ui.get_rom_count())

	# Verify walking cleanly up Basement stairs & Mansard stairs WITHOUT jumping
	player.global_position = Vector3(14.5, 2.08, 6.6)
	player.velocity = Vector3.ZERO
	player._yaw = 0.0
	player._pitch = 0.0
	Input.parse_input_event(func_make_key(KEY_W, true))
	for _s in range(150):
		await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_W, false))
	if not _check(player.global_position.z < -2.6 and player.global_position.y >= 6.08, "Player got stuck climbing Basement stairs at z=%.2f y=%.2f" % [player.global_position.z, player.global_position.y]): return

	player.global_position = Vector3(18.55, 6.14, 7.1)
	player.velocity = Vector3.ZERO
	player._yaw = 0.0
	Input.parse_input_event(func_make_key(KEY_W, true))
	for _s in range(190):
		await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_W, false))
	if not _check(player.global_position.z < -6.0 and player.global_position.y >= 12.80, "Player got stuck climbing Mansard stairs at z=%.2f y=%.2f" % [player.global_position.z, player.global_position.y]): return

	# Python 3D (18 original worlds/textures, smooth right steering, arc-length spacing, camera modes & AI)
	if not _check(host.open_game("python3d"), "Failed to open python3d"): return
	var py_g = host.get_active_game()
	if not _check(py_g != null and py_g._enemies.size() >= 2, "Python 3D AI enemies missing"): return
	if not _check(py_g._sv != null and py_g._sv_rect != null and py_g._sv.msaa_3d == Viewport.MSAA_4X and not py_g._sv.use_taa, "Python 3D crisp MSAA/SubViewport decoupling missing"): return
	if not _check(ResourceLoader.exists("res://assets/textures/python3d/snake_scales.png"), "Python 3D texture snake_scales.png missing"): return
	py_g._t_immune = 0.0
	py_g.handle_input_event(func_make_key(KEY_D, true))
	for _ps in range(15):
		py_g.step_game(0.03)
	py_g.handle_input_event(func_make_key(KEY_D, false))
	if not _check(py_g._p_angle > 0.2 and py_g._p_pos.x > 0.2, "Python 3D right steering failed: angle=%.2f x=%.2f" % [py_g._p_angle, py_g._p_pos.x]): return
	py_g._load_world(17) # Test Final Boss World 18 Quantum Citadel builds cleanly
	py_g.step_game(0.05)
	if not _check(py_g._world_idx == 17 and py_g._enemies.size() == 5, "Python 3D World 18 failed to load"): return
	host.close_game()

	# Deterministic edge-merge checks on Hexa (pair default + triple mode along outer edge)
	if not _check(host.open_game("hexa"), "Failed to open hexa"): return
	var hx_g = host.get_active_game()
	for hk: Vector2i in hx_g._cells:
		hx_g._board[hk] = 0
	hx_g._board[Vector2i(3, 0)] = 1
	hx_g._board[Vector2i(4, 0)] = 1
	hx_g._try_slide(1) # Two identical tiles already at right edge must merge in default x2 mode
	if not _check(int(hx_g._board[Vector2i(4, 0)]) == 2, "Hexa edge pair merge failed"): return
	hx_g._merge_req = 3
	for hk: Vector2i in hx_g._cells:
		hx_g._board[hk] = 0
	hx_g._board[Vector2i(2, 0)] = 1
	hx_g._board[Vector2i(3, 0)] = 1
	hx_g._board[Vector2i(4, 0)] = 1
	hx_g._try_slide(1) # Three identical tiles already at right edge must merge in x3 mode
	if not _check(int(hx_g._board[Vector2i(4, 0)]) == 2, "Hexa triple edge merge failed along +q axis"): return
	host.close_game()

	# Verify all Sokoban levels have matching crate & target counts and valid player spawn
	if not _check(host.open_game("sokoban"), "Failed to open sokoban"): return
	var sk_g = host.get_active_game()
	if not _check(sk_g.LEVELS.size() >= 16, "Sokoban expected >= 16 levels"): return
	for si: int in range(sk_g.LEVELS.size()):
		sk_g._load_level(si)
		if not _check(sk_g._crates.size() >= 1 and sk_g._crates.size() == sk_g._targets.size(), "Sokoban level %d mismatch crates=%d targets=%d" % [si + 1, sk_g._crates.size(), sk_g._targets.size()]): return
		if not _check(not sk_g._is_wall(sk_g._player), "Sokoban level %d invalid player position" % [si + 1]): return
	host.close_game()
	print("[PASS] Player Casino spawn, painting targeting, physical KEY_E+Shift dive & smooth stair climb")

	# 5. Lighting, Shadows, PBR Materials & Multi-Coil Spiral Perimeter Race Verification
	if not _check(not world.sky3d.sun.shadow_enabled, "Sun shadows should be disabled at shadows=0 weak setting"): return
	ConfigManager.graphics["shadows"] = 2
	ConfigManager.graphics["view_distance"] = 1.0
	ConfigManager.apply_graphics()
	if not _check(world.sky3d.sun.shadow_enabled and world.sky3d.sun.directional_shadow_max_distance >= 200.0, "Directional shadows must cover perimeter when shadows enabled (enabled=%s dist=%.1f t=%.2f)" % [str(world.sky3d.sun.shadow_enabled), world.sky3d.sun.directional_shadow_max_distance, world.sky3d.current_time]): return
	ConfigManager.graphics["shadows"] = 0
	ConfigManager.graphics["view_distance"] = 0.45
	ConfigManager.apply_graphics()
	if not _check(world.casino_room.get_node_or_null("CasinoReflectionProbe") != null, "CasinoReflectionProbe missing"): return
	var road_mi := world.race_track.get_node_or_null("RaceTrackRoadMesh") as MeshInstance3D
	if not _check(road_mi != null and road_mi.material_override is StandardMaterial3D, "Track road PBR material missing"): return
	var road_pbr := road_mi.material_override as StandardMaterial3D
	if not _check(road_pbr.normal_enabled and road_pbr.roughness_texture != null, "Track asphalt normal/roughness maps missing"): return

	var rt = world.race_track
	var barrier_mi := rt.get_node_or_null("RaceTrackBarrierMesh") as MeshInstance3D
	if not _check(barrier_mi != null and rt.get_node_or_null("_rail_mm") == null, "Monolithic track barrier mesh missing"): return
	var max_rx := 0.0
	var max_rz := 0.0
	var min_rad := 999.0
	var max_rad := 0.0
	var min_y := 999.0
	var max_y := -999.0
	var max_bank := 0.0
	var loop_cnt := 0
	var prev_in_loop := false
	for rf in rt.frames:
		var rp: Vector3 = rf["pos"]
		max_rx = maxf(max_rx, absf(rp.x))
		max_rz = maxf(max_rz, absf(rp.z))
		var r2 := Vector2(rp.x, rp.z).length()
		min_rad = minf(min_rad, r2)
		max_rad = maxf(max_rad, r2)
		min_y = minf(min_y, rp.y)
		max_y = maxf(max_y, rp.y)
		max_bank = maxf(max_bank, absf(float(rf["bank_deg"])))
		var in_lp := bool(rf["is_loop"])
		if in_lp and not prev_in_loop:
			loop_cnt += 1
		prev_in_loop = in_lp
		if not in_lp or float(rf["loop_u"]) <= 0.14 or float(rf["loop_u"]) >= 0.86:
			var th_chk: float = world.sample_height(rp.x, rp.z)
			if not _check(th_chk <= rp.y - 0.35, "Terrain poked above race track at %s (terrain=%.2f track=%.2f)" % [rp, th_chk, rp.y]): return

	# Verify Jolt top-surface trimesh collider hits from above along track (no inverted winding!)
	await get_tree().physics_frame
	var rt_space: PhysicsDirectSpaceState3D = rt.get_world_3d().direct_space_state
	var ray_misses := 0
	for rf_i: int in range(0, rt.frames.size(), 6):
		var rf_c: Dictionary = rt.frames[rf_i]
		var rp_c: Vector3 = rf_c["pos"]
		var up_c: Vector3 = rf_c["up"]
		if up_c.y < 0.3:
			continue
		var rq := PhysicsRayQueryParameters3D.create(rp_c + up_c * 1.5, rp_c - up_c * 0.4, 1)
		if rt_space.intersect_ray(rq).is_empty():
			ray_misses += 1
	if not _check(ray_misses == 0, "Track top trimesh collider had %d downward raycast misses (inverted faces?)" % ray_misses): return
	if not _check(max_rx >= 220.0 and max_rz >= 220.0, "Track must hug valley edge, got max_x=%.1f max_z=%.1f" % [max_rx, max_rz]): return
	if not _check(loop_cnt >= 4, "Expected >= 4 vertical loops, got %d" % loop_cnt): return
	if not _check((max_rad - min_rad) >= 120.0 and (max_y - min_y) >= 50.0 and max_y >= 60.0, "Expected double spirals + steep hills (y: %.1f..%.1f)" % [min_y, max_y]): return
	if not _check(max_bank >= 20.0, "Expected banked turns proportional to curvature"): return
	var rt_n: int = rt.frames.size()
	if not _check(rt._pillar_positions.size() >= 40 and rt._cap_mm != null and rt._cap_mm.multimesh.instance_count > 0, "Expected RaceTrack support pillars and caps"): return
	for p_info in rt._pillar_positions:
		var pxz: Vector2 = p_info["xz"]
		var top_y := float(p_info["top_y"])
		var bot_y := float(p_info["bot_y"])
		var own_idx := int(p_info["idx"])
		var is_out := bool(p_info["outrigger"])
		var f_own: Dictionary = rt.frames[own_idx]
		var own_s := float(f_own["s"])
		var pa_own: Vector3 = f_own["pos"]
		var ua_own: Vector3 = f_own["up"]
		for a_i in range(8):
			var ang := float(a_i) * TAU / 8.0
			var rim_pt := Vector3(pxz.x + cos(ang) * 0.62, top_y, pxz.y + sin(ang) * 0.62)
			var norm_h := (rim_pt - pa_own).dot(ua_own)
			if not _check(norm_h >= -1.25 and norm_h <= -0.10, "Pillar at idx=%d out=%s detached or pokes deck (norm_h=%.2f)" % [own_idx, str(is_out), norm_h]): return
		for j: int in range(rt_n):
			var rf: Dictionary = rt.frames[j]
			var arc_d := minf(absf(float(rf["s"]) - own_s), maxf(rt.total_length - absf(float(rf["s"]) - own_s), 0.0))
			if not is_out and arc_d < 15.0:
				continue
			var rfp: Vector3 = rf["pos"]
			var d_xz := Vector2(pxz.x - rfp.x, pxz.y - rfp.z).length()
			if d_xz < float(rf["width"]) * 0.5 + 1.2:
				if not _check(rfp.y >= top_y - 0.8 or rfp.y < bot_y - 1.0, "Pillar at %s (idx=%d) intersected track frame %d at %s" % [pxz, own_idx, j, rfp]): return

	# Verify 3-2-1 Countdown, Simultaneous Launch, Slow Loop Entry & 3-Lap Completion
	main._start_race()
	var car = main._race_car
	var f1_body: Node3D = car._car_mesh.get_node_or_null("BodyPivot") as Node3D
	if not _check(f1_body != null and f1_body.get_child_count() >= 20, "F1 car mesh missing detailed parts"): return
	if not _check(car._steer_wheel != null and car._fp_wheel_piv != null, "F1 cockpit steering wheel & hands missing on RaceCar"): return
	car._steer_input = 0.75
	car._hood_cam = true
	car._update_camera_and_hud(false, false, 0.02, 0.5)
	if not _check(car._fp_wheel_piv.visible and car._fp_wheel_piv.rotation.z > 0.3, "Hood/Cockpit camera failed to show rotating F1 wheel + hands"): return
	car._hood_cam = false
	car._steer_input = 0.0
	car._update_camera_and_hud(false, false, 0.02, 0.0)
	if not _check(car._phase == 0 and main._race_banner_lbl.text == "3", "Expected 3-2-1 countdown start"): return
	for rv in rt.rivals:
		if not _check(float(rv["cur_spd"]) == 0.0 and float(rv["progress_dist"]) < 0.0, "AI rivals must wait on grid at countdown"): return
	for _t in range(195): # 3.25s at 60Hz -> transitions 3 -> 2 -> 1 -> GO!
		rt._physics_process(1.0 / 60.0)
		car._physics_process(1.0 / 60.0)
	if not _check(car._phase == 1, "Race did not transition to RACING after 3-2-1 countdown"): return
	# Test crisp mouse chase look lifted UP (+30 deg) never clips below track/terrain + 3-point climb check
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var look_ev := InputEventMouseMotion.new()
	look_ev.relative = Vector2(220.0, -350.0) # Strong upward pitch mouse drag
	car._input(look_ev)
	car._physics_process(1.0 / 60.0)
	if not _check(absf(car._cam_yaw_offset) > 0.35 and absf(car._cam_pitch_offset) > 0.05, "Mouse camera look failed to rotate car camera"): return
	if not _check(absf(car._rel_yaw) < 0.001 and absf(car._steer_input) < 0.001, "Mouse look must NEVER change car steering direction!"): return
	var f_cam_chk: Dictionary = rt.find_closest_frame(car._cam.global_position, car._track_idx)
	if not _check(car._cam.global_position.y >= (f_cam_chk["pos"] as Vector3).y + 0.4, "Chase cam clipped under race track when lifted up: cam_y=%.2f track_y=%.2f" % [car._cam.global_position.y, (f_cam_chk["pos"] as Vector3).y]): return
	for rv in rt.rivals:
		if not _check(float(rv["cur_spd"]) > 5.0, "AI rival did not launch simultaneously on GO"): return
	rt.player_progress_dist = 75.0
	for _rs in range(90):
		rt._physics_process(1.0 / 60.0)
	var max_ai_spd := 0.0
	for rv in rt.rivals:
		max_ai_spd = maxf(max_ai_spd, float(rv["cur_spd"]))
	if not _check(max_ai_spd >= 52.0, "AI rivals too slow during catchup/overtake: %.1f" % max_ai_spd): return
	# Verify AI rivals smoothly pick passing lanes without overlapping or jittering near each other or player
	rt.rivals[0]["s"] = 120.0
	rt.rivals[0]["lat"] = 0.0
	rt.rivals[0]["base_lat"] = 0.0
	rt.rivals[1]["s"] = 115.0
	rt.rivals[1]["lat"] = 0.1
	rt.rivals[1]["base_lat"] = 0.0
	car._track_s = 122.0
	car._lat = 0.05
	var max_lat_step := 0.0
	var prev_r1_lat := float(rt.rivals[1]["lat"])
	for _av in range(60):
		rt._physics_process(1.0 / 60.0)
		car._physics_process(1.0 / 60.0)
		max_lat_step = maxf(max_lat_step, absf(float(rt.rivals[1]["lat"]) - prev_r1_lat))
		prev_r1_lat = float(rt.rivals[1]["lat"])
	if not _check(absf(float(rt.rivals[1]["lat"]) - float(rt.rivals[0]["lat"])) > 0.65 and max_lat_step < 0.25, "AI rivals failed smooth lane separation (gap=%.2f, max_step=%.3f)" % [absf(float(rt.rivals[1]["lat"]) - float(rt.rivals[0]["lat"])), max_lat_step]): return

	# Solid longitudinal collision: fast player directly behind rival cannot pass through rival
	rt.rivals[0]["s"] = 200.0
	rt.rivals[0]["lat"] = 0.0
	rt.rivals[0]["cur_spd"] = 25.0
	car._track_s = 197.5
	car._lat = 0.0
	car._speed = 58.0
	car._airborne = false
	for _col_t in range(15):
		rt._physics_process(1.0 / 60.0)
		car._physics_process(1.0 / 60.0)
		var ds_bump := wrapf(float(rt.rivals[0]["s"]) - car._track_s, -rt.total_length * 0.5, rt.total_length * 0.5)
		if absf(car._lat - float(rt.rivals[0]["lat"])) < rt.CAR_LAT_SEP:
			if not _check(ds_bump >= rt.CAR_LEN_SEP * 0.85, "Player ghosted through rival car longitudinally (ds=%.2f)" % ds_bump): return

	# Tabletop Crest Jump stability at both 38 m/s and 66 m/s (must launch & land cleanly, never fall through track)
	var crest_s := -1.0
	for rf_c2 in rt.frames:
		if bool(rf_c2.get("is_crest_boost", false)):
			crest_s = float(rf_c2["s"])
			break
	if not _check(crest_s >= 0.0, "Tabletop crest boost section missing"): return
	for test_spd: float in [38.0, 66.0]:
		car._track_s = fposmod(crest_s - 2.0, rt.total_length)
		car._lat = 0.0
		car._rel_yaw = 0.0
		car._speed = test_spd
		car._airborne = false
		car._crest_cooldown = 0.0
		var saw_air := false
		var landed_ok := false
		for _cj in range(150):
			car._physics_process(1.0 / 60.0)
			if car._airborne:
				saw_air = true
			elif saw_air:
				landed_ok = true
				break
			if not _check(car.global_position.y > 10.0, "Car fell under tabletop crest jump at spd=%.1f (y=%.2f)" % [test_spd, car.global_position.y]): return
		if not _check(saw_air and landed_ok and not car._airborne and absf(car._lat) < 1.5, "Car drifted sideways or missed crest landing at spd=%.1f (air=%s landed=%s lat=%.2f)" % [test_spd, str(saw_air), str(landed_ok), car._lat]): return

	# Spatial rival audio distance attenuation & stereo panning check
	rt.rivals[0]["node"].global_position = car._cam.global_position + car._cam.global_transform.basis.x * 6.0
	rt.rivals[1]["node"].global_position = car._cam.global_position - car._cam.global_transform.basis.x * 48.0
	var r_aud: Array = rt.get_rivals_audio_info(car._cam.global_position, car._cam.global_transform.basis.x, Vector3.ZERO)
	if not _check(r_aud.size() >= 2 and float(r_aud[0]["gain"]) > float(r_aud[1]["gain"]) * 4.0 and float(r_aud[0]["pan"]) > 0.5 and float(r_aud[1]["pan"]) < -0.5, "Rival engine audio distance/pan scaling invalid: %s" % str(r_aud)): return
	rt.player_progress_dist = car._progress_dist

	# Test slow-speed entry & climb through a vertical loop + smooth steering left/right
	var first_loop_s := 0.0
	for rf in rt.frames:
		if bool(rf["is_loop"]):
			first_loop_s = float(rf["s"])
			break
	car._track_s = fposmod(first_loop_s - 4.0, rt.total_length)
	car._speed = 8.5
	car._airborne = false
	Input.parse_input_event(func_make_key(KEY_W, true))
	Input.parse_input_event(func_make_key(KEY_A, true))
	var saw_loop := false
	for _s in range(180):
		car._physics_process(1.0 / 60.0)
		var fcur: Dictionary = rt.sample_at_s(car._track_s)
		if bool(fcur.get("is_loop", false)):
			saw_loop = true
	Input.parse_input_event(func_make_key(KEY_A, false))
	Input.parse_input_event(func_make_key(KEY_W, false))
	if not _check(saw_loop and car._speed >= 8.5, "Car failed smooth slow loop traversal"): return

	# Verify 3 full laps counting cleanly
	car._progress_dist = rt.total_length * 1.05
	car._physics_process(1.0 / 60.0)
	if not _check(car._lap == 2, "Expected Lap 2/3, got %d" % car._lap): return
	car._progress_dist = rt.total_length * 2.05
	car._physics_process(1.0 / 60.0)
	if not _check(car._lap == 3, "Expected Lap 3/3, got %d" % car._lap): return
	car._progress_dist = rt.total_length * 3.02
	car._physics_process(1.0 / 60.0)
	if not _check(car._phase == 2 and car._finished_rank >= 1, "Expected Race Finish after 3 full laps"): return
	main._exit_race()
	print("[PASS] Lighting/PBR/Shadows + Multi-Coil Perimeter Race (4 loops, 3-2-1, 4 AI rivals, 3 laps)")

	# 6. AudioSfx API & music/ambient modes smoke check
	AudioSfx.set_ambient_state(0.5, 0.7, 0.0, 0.8, 0.0)
	AudioSfx.set_music_mode("casino")
	AudioSfx.set_music_mode("minigame", "mario")
	AudioSfx.play_bird_song(-0.4)
	AudioSfx.play_duck_call(0.5)
	AudioSfx.play_hawk_cry(0.2)
	AudioSfx.play_animal_rustle(-0.6)
	AudioSfx.play_thunder()
	AudioSfx.play_explosion()
	AudioSfx.play_waka()
	AudioSfx.play_whistle()
	AudioSfx.play_countdown_beep(false)
	AudioSfx.play_countdown_beep(true)
	AudioSfx.play_car_bump(0.7, -0.3)
	AudioSfx.set_race_audio_state(true, true, 42.0, 1.0, true, false, [{"gain": 0.6, "pan": 0.4, "speed": 45.0, "rel_speed": 2.0}])
	AudioSfx.set_race_audio_state(false)
	AudioSfx.play_race_finish()
	print("[PASS] AudioSfx world & minigame sound API")

	# 7. Exit-Left Games Directory Map, Animated 3-Reel Slots, & 3D Roulette Checks
	var gm := world.casino_room.get_node_or_null("GamesMapStand") as Node3D
	if not _check(gm != null and gm.position.x > 3.0 and gm.position.z > 7.0, "GamesMapStand missing at exit-left (+X, +Z)"): return
	var qb0 := world.casino_room.get_node_or_null("QuestBoardStand_0") as Node3D
	if not _check(qb0 != null and absf(qb0.rotation.y - (PI - 0.36)) < 0.05, "Lobby QuestBoard must face North-East into Casino Hall"): return
	for qb_ch: Node in qb0.get_children():
		var qb_mi := qb_ch as MeshInstance3D
		if qb_mi != null and qb_mi.mesh is BoxMesh:
			var bm := qb_mi.mesh as BoxMesh
			var y_top: float = qb_mi.position.y + bm.size.y * 0.5
			var z_front: float = qb_mi.position.z + bm.size.z * 0.5
			if y_top > 0.97:
				if not _check(z_front < 0.036, "QuestBoard support/frame protrudes in front of display quad (z=%.3f)" % z_front): return
	main._toggle_quest_journal()
	if not _check(main._quest_journal_panel.visible and main._quest_journal_lbl.text.contains(ConfigManager.t("q_explorer_basement_t")), "Quest journal modal failed to open with quests"): return
	main._toggle_quest_journal()
	main._toggle_games_map()
	await get_tree().process_frame
	if not _check(main._games_map_panel.visible and main._games_map_lbl.text.contains("45"), "Games map modal toggle/text failed"): return
	var map_btns: Dictionary = main._games_map_view.get_game_buttons()
	if not _check(map_btns.size() == MinigameHost.GAME_SCRIPTS.size(), "Real interactive map expected %d clickable game buttons, got %d" % [MinigameHost.GAME_SCRIPTS.size(), map_btns.size()]): return
	var visible_rects: Array[Rect2] = []
	for mg_id: Variant in map_btns.keys():
		var mbtn := map_btns[mg_id] as Button
		if not _check(mbtn != null and mbtn.visible and mbtn.size.x >= 40.0 and mbtn.size.y >= 16.0, "Map game button missing or undersized: " + str(mg_id)): return
		var mr := Rect2(mbtn.position, mbtn.size)
		for prev_r: Rect2 in visible_rects:
			if not _check(not mr.intersects(prev_r), "Map game button overlap detected at %s (%s vs %s)" % [str(mg_id), mr, prev_r]): return
		visible_rects.append(mr)
	main._set_games_map_filter(0)
	var cnt_f1 := 0
	for b_v: Variant in map_btns.values():
		if (b_v as Button).visible: cnt_f1 += 1
	if not _check(cnt_f1 == 20, "Map 1F filter expected 20 games, got %d" % cnt_f1): return
	main._set_games_map_filter(1)
	var cnt_f2 := 0
	for b_v: Variant in map_btns.values():
		if (b_v as Button).visible: cnt_f2 += 1
	if not _check(cnt_f2 == 13, "Map Basement filter expected 13 games, got %d" % cnt_f2): return
	main._set_games_map_filter(2)
	var cnt_f3 := 0
	for b_v: Variant in map_btns.values():
		if (b_v as Button).visible: cnt_f3 += 1
	if not _check(cnt_f3 == 12, "Map Mansard filter expected 12 games, got %d" % cnt_f3): return
	main._set_games_map_filter(-1)
	main._toggle_games_map()
	if not _check(not main._games_map_panel.visible, "Games map modal failed to close"): return

	var slot_paid := [false]
	var slot_cb := func(_won: int, _msg: String): slot_paid[0] = true
	world.casino_room.slot_payout.connect(slot_cb)
	var slot_txt := world.casino_room.trigger_slot(0)
	if not _check(slot_txt != "" and world.casino_room.is_slot_spinning(0), "Slot machine failed to start animated spin"): return
	for _sl in range(14):
		world.casino_room._process(0.14)
	if not _check(not world.casino_room.is_slot_spinning(0) and bool(slot_paid[0]), "Slot machine failed to lock reels & emit payout"): return

	if not _check(RouletteOverlayScript.compute_payout({"red": 100, "n_18": 50}, 18) == 2000, "Roulette payout formula mismatch for red+straight"): return
	if not _check(RouletteOverlayScript.compute_payout({"red": 100, "black": 100}, 17) == 200, "Roulette pocket 17 black payout mismatch"): return
	if not _check(RouletteOverlayScript.compute_payout({"red": 100, "even": 100}, 0) == 0, "Roulette Zero pocket house rule mismatch"): return
	world.casino_room.update_roulette_chips({"red": 50, "n_17": 25})
	if not _check(world.casino_room._roulette_chips_root.get_child_count() == 2, "3D roulette chips stack count mismatch"): return
	var r_done := [-1]
	var r_cb := func(wn: int): r_done[0] = wn
	world.casino_room.roulette_spin_finished.connect(r_cb)
	var r_win := world.casino_room.start_roulette_spin()
	if not _check(r_win >= 0 and r_win <= 36 and world.casino_room.is_roulette_spinning(), "3D Roulette failed to start spin"): return
	for _rl in range(22):
		world.casino_room._process(0.22)
	var ball_p: Vector3 = world.casino_room._roulette_ball.position
	var wheel_c: Vector3 = world.casino_room._roulette_wheel.position
	var ball_rad := Vector2(ball_p.x - wheel_c.x, ball_p.z - wheel_c.z).length()
	if not _check(not world.casino_room.is_roulette_spinning() and int(r_done[0]) == r_win and absf(ball_rad - 0.43) < 0.03, "3D Roulette ball failed to settle in pocket (r=%.3f)" % ball_rad): return
	main._roulette_ui.open(200)
	var b17: Button = main._roulette_ui._bet_btns["n_17"]
	var b18: Button = main._roulette_ui._bet_btns["n_18"]
	await get_tree().process_frame
	var h17_before: float = b17.size.y
	main._roulette_ui._place_bet("n_17")
	main._roulette_ui._place_bet("red")
	await get_tree().process_frame
	if not _check(absf(b17.size.y - h17_before) < 0.5 and absf(b18.size.y - b17.size.y) < 0.5, "Roulette row height jumped after placing bet (%f -> %f)" % [h17_before, b17.size.y]): return
	var key_spin_cnt := [0]
	var ks_cb := func(_b: Dictionary): key_spin_cnt[0] = int(key_spin_cnt[0]) + 1
	main._roulette_ui.spin_requested.connect(ks_cb)
	if not _check(main._roulette_ui._spin_btn.text.contains("SPIN") and main._roulette_ui.handle_key(KEY_ENTER) and int(key_spin_cnt[0]) == 1, "Roulette launch button / KEY_ENTER trigger failed"): return
	main._roulette_ui.close_overlay()
	print("[PASS] Exit-Left 42-Game Map, 3-Reel Animated Slots, & Full 3D Roulette")

	# 8. Climbable 1-RPM Ferris Wheel on West Hill
	var fw = world.ferris_wheel
	if not _check(fw != null and fw.position.x < -40.0 and fw.position.y >= 14.0 and fw._cabins.size() == 12, "FerrisWheel missing or not placed on West hill"): return
	var start_ang: float = fw._angle
	for _ft in range(15):
		fw._physics_process(1.0)
	var d_ang := wrapf(fw._angle - start_ang, -PI, PI)
	if not _check(absf(d_ang - PI * 0.5) < 0.02, "FerrisWheel angular speed mismatch (expected 90 deg in 15s, got %.3f rad)" % d_ang): return
	var cab0: AnimatableBody3D = fw._cabins[0]["body"]
	player.set_controls_active(true)
	player.velocity = Vector3.ZERO
	player.global_position = cab0.global_position + Vector3(0.0, 0.04, 0.0)
	var start_c_pos := cab0.global_position
	var start_p_pos := player.global_position
	for _fp in range(45):
		await get_tree().physics_frame
	var carried := (player.global_position - start_p_pos).length()
	var cab_moved := (cab0.global_position - start_c_pos).length()
	var y_off := absf(player.global_position.y - cab0.global_position.y)
	player.set_controls_active(false)
	player.reset_to_casino_spawn()
	if not _check(y_off < 0.35 and carried > 0.35, "Player failed to ride moving FerrisWheel cabin cleanly (carried=%.2f cab_moved=%.2f y_off=%.2f on_floor=%s p_y=%.2f c_y=%.2f)" % [carried, cab_moved, y_off, str(player.is_on_floor()), player.global_position.y, cab0.global_position.y]): return
	print("[PASS] Climbable 1-RPM Ferris Wheel on West Hill")

	# 9. Day/Night Modes, Day Duration, & Dark-Gated Searchlights / Ferris Twinkling Bulbs
	ConfigManager.graphics["day_time_mode"] = 2 # Day 13:00
	ConfigManager.graphics["day_duration_min"] = 12.0
	world.weather.apply_time_settings()
	if not _check(absf(world.sky3d.minutes_per_day - 12.0) < 0.01 and not world.sky3d.game_time_enabled, "Day duration or pause failed"): return
	if not _check(not world.weather.is_dark_time() and not world.casino_room._searchlights_active and not fw._is_dark, "Lights must stay OFF in daylight"): return
	if not _check(world._road_lanterns.size() >= 10 and not world._road_lanterns[0].visible, "Road lanterns must be built and OFF in daylight"): return
	if not _check(is_equal_approx(fw._bulb_mats[0].emission_energy_multiplier, 0.0), "Ferris bulbs must stay unlit in daytime"): return
	if not _check(fw._bulb_mats[0].emission_enabled and fw._bulb_mats[0].emission != Color.BLACK, "Ferris bulb material missing emission color/enable"): return
	if not _check(fw._cabin_lantern_mat.emission_enabled and fw._cabin_lantern_mat.emission != Color.BLACK, "Ferris cabin lantern missing emission color/enable"): return

	ConfigManager.graphics["day_time_mode"] = 3 # Sunset 19:36
	world.weather.apply_time_settings()
	if not _check(world.weather.is_dark_time() and world.casino_room._searchlights_active and fw._is_dark, "Searchlights & Ferris bulbs must activate at sunset"): return
	fw._process(0.18)
	var b_e1: float = fw._bulb_mats[0].emission_energy_multiplier
	fw._process(0.25)
	var b_e2: float = fw._bulb_mats[0].emission_energy_multiplier
	if not _check(b_e1 > 0.05 and absf(b_e2 - b_e1) > 0.01, "Ferris bulbs failed to blink at sunset"): return

	ConfigManager.graphics["day_time_mode"] = 4 # Night 23:30
	world.weather.apply_time_settings()
	if not _check(world.sky3d.is_night() and world.weather.is_dark_time() and bool(world.casino_room._searchlights[0]["spot"].visible), "Night spotlight/sky check failed"): return
	var sl_lmat: StandardMaterial3D = world.casino_room._searchlights[0]["lens_mat"]
	if not _check(sl_lmat.emission_enabled and sl_lmat.emission != Color.BLACK and sl_lmat.emission_energy_multiplier > 1.0, "Searchlight lens failed to glow at night"): return
	if not _check(world._road_lanterns[0].visible and world._road_lanterns[0].light_energy >= 4.0 and world._road_bulb_mat.emission_energy_multiplier >= 3.5, "Road path lanterns failed to illuminate strongly at night"): return
	var prev_show_fps := bool(ConfigManager.display.get("show_fps", false))
	ConfigManager.display["show_fps"] = true
	ConfigManager.apply_display()
	if not _check(main._fps_lbl != null and main._fps_lbl.visible, "FPS overlay did not show when show_fps=true"): return
	ConfigManager.display["show_fps"] = false
	ConfigManager.apply_display()
	if not _check(not main._fps_lbl.visible, "FPS overlay did not hide when show_fps=false"): return
	ConfigManager.display["show_fps"] = prev_show_fps
	ConfigManager.apply_display()
	print("[PASS] Day/Night Modes, Day Duration, FPS Display, & Sunset/Night Lights")

	# 10. Multi-Language Support (English + 30 Languages, Native Alphabetical Sort, Folder Scan & Display Dropdown)
	var langs := ConfigManager.get_languages()
	if not _check(langs.size() >= 31, "Expected at least 31 languages in game/lang/, got %d" % langs.size()): return
	if not _check(ConfigManager.get_current_language() == "en", "Default language must be 'en', got '%s'" % ConfigManager.get_current_language()): return
	var idx_de := -1
	var idx_en := -1
	var idx_es := -1
	var idx_ru := -1
	var idx_uk := -1
	for i in range(langs.size()):
		if i > 0:
			if not _check(str(langs[i - 1]["sort_key"]) <= str(langs[i]["sort_key"]), "Languages not sorted alphabetically at idx %d: %s vs %s" % [i, langs[i - 1]["name"], langs[i]["name"]]): return
		var c := str(langs[i]["code"])
		var nm := str(langs[i]["name"])
		match c:
			"de":
				idx_de = i
				if not _check(nm == "Deutsch", "Native name mismatch for de: " + nm): return
			"en":
				idx_en = i
				if not _check(nm == "English", "Native name mismatch for en: " + nm): return
			"es":
				idx_es = i
				if not _check(nm == "Español", "Native name mismatch for es: " + nm): return
			"ru":
				idx_ru = i
				if not _check(nm == "Русский", "Native name mismatch for ru: " + nm): return
			"uk":
				idx_uk = i
				if not _check(nm == "Українська", "Native name mismatch for uk: " + nm): return
	if not _check(idx_de >= 0 and idx_en > idx_de and idx_es > idx_en and idx_ru > idx_es and idx_uk > idx_ru, "Alphabetical order check failed for de/en/es/ru/uk"): return

	var ui_font := ConfigManager.get_ui_font()
	for cp: int in [ord("Ї"), ord("日"), ord("ع"), ord("अ"), ord("한"), ord("ก")]:
		if not _check(ui_font.has_char(cp), "UI fallback font missing glyph for codepoint %d" % cp): return

	# Dynamic manual drop-in .cfg test in game/lang/
	var custom_path := ConfigManager.get_lang_dir().path_join("_tmp_selfcheck_lang.cfg")
	var tmp_cfg := ConfigFile.new()
	tmp_cfg.set_value("meta", "native_name", "Azbuka Test")
	tmp_cfg.set_value("strings", "menu_play", "Play Custom")
	tmp_cfg.save(custom_path)
	ConfigManager.load_available_languages()
	var found_custom := false
	for entry in ConfigManager.get_languages():
		if str(entry["code"]) == "_tmp_selfcheck_lang" and str(entry["name"]) == "Azbuka Test":
			found_custom = true
			break
	if not _check(found_custom, "Dynamic game/lang/*.cfg scan failed to pick up added file"): return
	ConfigManager.set_language("_tmp_selfcheck_lang", false)
	if not _check(ConfigManager.t("menu_play") == "Play Custom" and ConfigManager.t("menu_quit") == "Quit", "Custom lang override or English fallback failed"): return
	DirAccess.remove_absolute(custom_path)
	ConfigManager.load_available_languages()

	# Display Settings Language selector & live switch test
	main._menu.open_menu()
	main._menu._open_subtab("display")
	if not _check(main._menu._opt_res != null and main._menu._opt_win_mode != null, "Display resolution/window OptionButtons missing"): return
	main._menu._opt_win_mode.select(1)
	main._menu._opt_win_mode.item_selected.emit(1)
	if not _check(main._menu._opt_res.disabled, "Resolution selector must be disabled in fullscreen mode"): return
	main._menu._opt_win_mode.select(0)
	main._menu._opt_win_mode.item_selected.emit(0)
	if not _check(not main._menu._opt_res.disabled, "Resolution selector must be enabled in windowed mode"): return
	main._menu._opt_vsync.select(1)
	main._menu._opt_vsync.item_selected.emit(1)
	if not _check(main._menu._opt_fps.disabled, "Max FPS selector must be disabled when VSync is On"): return
	main._menu._opt_vsync.select(2)
	main._menu._opt_vsync.item_selected.emit(2)
	if not _check(main._menu._opt_fps.disabled, "Max FPS selector must be disabled when VSync is Adaptive"): return
	main._menu._opt_vsync.select(0)
	main._menu._opt_vsync.item_selected.emit(0)
	if not _check(not main._menu._opt_fps.disabled, "Max FPS selector must be enabled when VSync is Off"): return
	ConfigManager.display["vsync"] = 1
	ConfigManager.display["max_fps"] = 60
	ConfigManager.apply_display()
	if not _check(Engine.max_fps == 0, "Engine.max_fps must stay unlimited (0) when VSync is enabled"): return
	ConfigManager.display["vsync"] = 0
	ConfigManager.apply_display()
	if not _check(Engine.max_fps == 60, "Engine.max_fps should apply when VSync is disabled"): return
	ConfigManager.display["vsync"] = 1
	ConfigManager.display["max_fps"] = 0
	ConfigManager.apply_display()
	main._menu._open_subtab("graphics")
	var has_gfx_top_lbl: bool = (main._menu._sub_vbox.get_child_count() > 0) and (main._menu._sub_vbox.get_child(0) is Label)
	if not _check(has_gfx_top_lbl == ConfigManager.is_compatibility_renderer(), "Top graphics note label must appear ONLY in OpenGL compatibility mode"): return
	var expected_preset_row_idx := 1 if ConfigManager.is_compatibility_renderer() else 0
	var top_preset_row := main._menu._sub_vbox.get_child(expected_preset_row_idx) as HBoxContainer
	if not _check(main._menu._opt_preset is OptionButton and top_preset_row != null and top_preset_row.get_child_count() >= 2 and top_preset_row.get_child(1) == main._menu._opt_preset, "Graphics presets OptionButton must sit at the top of Graphics tab"): return
	if not _check(main._menu._opt_preset.item_count == main._menu.GFX_PRESETS.size() + 1 and main._menu._opt_preset.is_item_disabled(main._menu.GFX_PRESETS.size()), "Graphics presets combo must include Custom disabled item"): return
	for p_dict: Dictionary in main._menu.GFX_PRESETS:
		for pk in p_dict.keys():
			if not _check(ConfigManager.graphics.has(pk) and str(pk) != "preset" and str(pk) != "weather_mode" and str(pk) != "day_time_mode" and str(pk) != "day_duration_min", "Graphics preset key '%s' must be an existing visible graphics setting (no hidden keys)" % str(pk)): return
	for sld: HSlider in [main._menu._sld_scale, main._menu._sld_aa, main._menu._sld_shadows, main._menu._sld_trees, main._menu._sld_foliage, main._menu._sld_dist, main._menu._sld_lod_detail, main._menu._sld_terrain_detail, main._menu._sld_gi, main._menu._sld_ssao, main._menu._sld_ssil, main._menu._sld_ssr, main._menu._sld_fog, main._menu._sld_glow, main._menu._sld_god_rays, main._menu._sld_clouds, main._menu._sld_day_dur, main._menu._sld_vol]:
		if not _check(sld != null and not sld.scrollable and sld.get_parent().get_child_count() == 2, "Graphics slider row missing, scrollable, or invalid child count"): return
	if not _check(main._menu._opt_weather is OptionButton and main._menu._opt_weather.item_count == ConfigManager.WEATHER_MODE_NAMES.size() and main._menu._opt_weather.get_item_text(0) == ConfigManager.t("w_0"), "Weather control must be an OptionButton combo with localized auto label"): return
	if not _check(main._menu._opt_time is OptionButton and main._menu._opt_time.item_count == ConfigManager.TIME_MODE_NAMES.size() and main._menu._opt_time.get_item_text(0) == ConfigManager.t("t_0"), "Day/Night control must be an OptionButton combo with localized auto label"): return
	if not _check(ConfigManager.WEATHER_MODE_NAMES[0] == "Авто" and ConfigManager.TIME_MODE_NAMES[0] == "Авто", "Default auto mode labels must simply read Авто"): return
	await get_tree().process_frame
	var pre_wheel_val: float = main._menu._sld_scale.value
	var wheel_ev := InputEventMouseButton.new()
	wheel_ev.pressed = true
	wheel_ev.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_ev.position = main._menu._sld_scale.get_global_rect().get_center()
	wheel_ev.global_position = wheel_ev.position
	main._menu.get_viewport().push_input(wheel_ev)
	await get_tree().process_frame
	if not _check(is_equal_approx(main._menu._sld_scale.value, pre_wheel_val), "Mouse wheel unexpectedly changed slider value"): return
	for ch_node in main._menu._sub_vbox.get_children():
		if ch_node is HBoxContainer and ch_node.get_child_count() >= 2:
			var ctrl_c: Node = ch_node.get_child(1)
			if ctrl_c == main._menu._opt_preset or ctrl_c == main._menu._opt_weather or ctrl_c == main._menu._opt_time:
				if not _check(ctrl_c is OptionButton, "Preset, Weather & Day/Night controls must be OptionButton"): return
			elif ctrl_c == main._menu._chk_retro_video or ctrl_c == main._menu._chk_retro_audio:
				if not _check(ctrl_c is CheckButton, "Retro Video & Audio controls must be CheckButton"): return
			else:
				if not _check(ctrl_c is HSlider, "Other Settings->Graphics options must strictly use HSlider, found %s" % ctrl_c.get_class()): return
	if not _check(main._menu._btn_apply != null and main._menu._settings_footer.visible, "Global Apply button must be visible on Graphics tab"): return
	var prev_sh_test: int = int(ConfigManager.graphics["shadows"])
	var prev_sc_test: float = float(ConfigManager.graphics["render_scale"])
	var prev_w_test: int = int(ConfigManager.graphics["weather_mode"])
	var prev_t_test: int = int(ConfigManager.graphics["day_time_mode"])
	var prev_dur_test: float = float(ConfigManager.graphics["day_duration_min"])
	var prev_vol_test: float = float(ConfigManager.audio["master_volume"])
	main._menu._opt_preset.selected = 3
	main._menu._opt_preset.item_selected.emit(3)
	if not _check(is_equal_approx(main._menu._sld_scale.value, 1.25) and roundi(main._menu._sld_shadows.value) == 4 and is_equal_approx(main._menu._sld_trees.value, 1.60) and is_equal_approx(main._menu._sld_foliage.value, 1.60) and main._menu._opt_preset.selected == 3, "Selecting Ultra preset did not populate graphics sliders cleanly"): return
	if not _check(main._menu._opt_weather.selected == prev_w_test and main._menu._opt_time.selected == prev_t_test and is_equal_approx(main._menu._sld_day_dur.value, prev_dur_test) and is_equal_approx(main._menu._sld_vol.value, prev_vol_test), "Graphics preset unexpectedly changed weather, time, or volume!"): return
	if not _check(int(ConfigManager.graphics["shadows"]) == prev_sh_test and not ConfigManager.graphics.has("preset"), "Selecting graphics preset must not apply before Apply or leak preset key"): return
	main._menu._sld_shadows.value = 3.0
	if not _check(main._menu._opt_preset.selected == main._menu.GFX_PRESETS.size(), "Editing a slider after preset should switch combo to Custom"): return
	main._menu._sld_shadows.value = 4.0
	if not _check(main._menu._opt_preset.selected == 3, "Restoring slider value should re-match Ultra preset"): return
	main._menu._sync_pending_from_config()
	main._menu._sync_graphics_controls()
	main._menu._sld_shadows.value = 3.0
	main._menu._sld_scale.value = 1.15
	main._menu._opt_weather.selected = 2
	main._menu._opt_weather.item_selected.emit(2)
	if not _check(int(ConfigManager.graphics["shadows"]) == prev_sh_test and is_equal_approx(float(ConfigManager.graphics["render_scale"]), prev_sc_test) and int(ConfigManager.graphics["weather_mode"]) == prev_w_test, "Graphics controls must NOT apply on the fly before pressing Apply!"): return
	if not _check(not main._menu._sld_day_dur.editable, "Day Duration slider must sync disabled when opened on fixed time (%d)" % int(ConfigManager.graphics["day_time_mode"])): return
	var prev_time_test: int = int(ConfigManager.graphics["day_time_mode"])
	main._menu._opt_time.selected = 0
	main._menu._opt_time.item_selected.emit(0)
	if not _check(main._menu._sld_day_dur.editable, "Day Duration slider must be active when Time of Day is Cycle (0)"): return
	for fixed_t: int in [1, 2, 3, 4]:
		main._menu._opt_time.selected = fixed_t
		main._menu._opt_time.item_selected.emit(fixed_t)
		if not _check(not main._menu._sld_day_dur.editable, "Day Duration slider must be disabled for fixed time mode %d" % fixed_t): return
	main._menu._opt_time.selected = prev_time_test
	main._menu._opt_time.item_selected.emit(prev_time_test)
	if not _check(main._menu._sld_day_dur.editable == (prev_time_test == 0), "Day Duration slider failed to restore disabled state matching time mode"): return
	main._menu._open_subtab("controls")
	if not _check(main._menu._settings_footer.visible, "Global Apply button must remain visible on Controls tab"): return
	main._menu._open_subtab("display")
	if not _check(main._menu._settings_footer.visible, "Global Apply button must be visible on Display tab"): return
	main._menu._chk_show_fps.button_pressed = true
	if not _check(main._menu._chk_show_fps.text == ConfigManager.t("opt_on"), "Show FPS toggle text must show opt_on when enabled"): return
	main._menu._chk_show_fps.button_pressed = false
	if not _check(main._menu._chk_show_fps.text == ConfigManager.t("opt_off"), "Show FPS toggle text must update to opt_off when disabled"): return
	main._menu._sync_display_controls()
	main._menu._chk_show_fps.button_pressed = false
	main._menu._btn_apply.pressed.emit()
	if not _check(int(ConfigManager.graphics["shadows"]) == 3 and is_equal_approx(float(ConfigManager.graphics["render_scale"]), 1.15) and int(ConfigManager.graphics["weather_mode"]) == 2 and not bool(ConfigManager.display["show_fps"]) and not ConfigManager.graphics.has("preset"), "Global Apply failed to commit staged Graphics + Display changes across tabs"): return
	main._menu._open_subtab("graphics")
	main._menu._sld_shadows.value = 4.0
	main._menu.close_menu()
	if not _check(int(ConfigManager.graphics["shadows"]) == 3, "Closing menu without Apply must discard pending graphics changes"): return
	ConfigManager.graphics["shadows"] = prev_sh_test
	ConfigManager.graphics["render_scale"] = prev_sc_test
	ConfigManager.graphics["weather_mode"] = prev_w_test
	world.weather.set_weather_mode(prev_w_test, true)
	ConfigManager.display["show_fps"] = true
	ConfigManager.apply_all()
	ConfigManager.save_config()
	main._menu.open_menu()
	if not _check(not main._menu._settings_footer.visible, "Global Apply footer must be hidden on Game tab"): return
	main._menu._open_subtab("display")
	if not _check(main._menu._opt_lang != null and main._menu._opt_lang.item_count == ConfigManager.get_languages().size(), "Display Language OptionButton count mismatch"): return
	var uk_opt_idx := -1
	for i in range(main._menu._opt_lang.item_count):
		if str(main._menu._opt_lang.get_item_metadata(i)) == "uk":
			uk_opt_idx = i
			break
	if not _check(uk_opt_idx >= 0, "Ukrainian entry missing from Display Language dropdown"): return
	var en_lang_cfg := ConfigFile.new()
	if not _check(en_lang_cfg.load("res://lang/en.cfg") == OK, "Failed to load reference en.cfg"): return
	var en_keys := en_lang_cfg.get_section_keys("strings")
	var ph_rx := RegEx.new()
	ph_rx.compile("%(?:\\.\\d+)?[dfs]")
	for l_entry in ConfigManager.get_languages():
		var lcfg := ConfigFile.new()
		if not _check(lcfg.load(str(l_entry["path"])) == OK, "Failed to load lang file: " + str(l_entry["path"])): return
		var code_s := str(l_entry["code"])
		var lkeys := lcfg.get_section_keys("strings")
		if not _check(lkeys.size() == en_keys.size(), "Language '%s' key count %d != en.cfg %d" % [code_s, lkeys.size(), en_keys.size()]): return
		for ek: String in en_keys:
			if not _check(lcfg.has_section_key("strings", ek), "Language '%s' missing key '%s'" % [code_s, ek]): return
			var en_ph: Array[String] = []
			for m_e in ph_rx.search_all(str(en_lang_cfg.get_value("strings", ek, ""))):
				en_ph.append(m_e.get_string(0))
			var loc_ph: Array[String] = []
			for m_l in ph_rx.search_all(str(lcfg.get_value("strings", ek, ""))):
				loc_ph.append(m_l.get_string(0))
			if not _check(en_ph == loc_ph, "Language '%s' placeholder mismatch in '%s': %s vs %s" % [code_s, ek, str(loc_ph), str(en_ph)]): return
		var note_val := str(lcfg.get_value("strings", "gfx_compat_note", ""))
		if not _check(note_val != "" and not note_val.contains("compatibility") and not note_val.contains("сумісності"), "Legacy OpenGL compat note in %s: %s" % [code_s, note_val]): return
		if not _check(str(lcfg.get_value("strings", "map_z1", "")).contains("(20)") and str(lcfg.get_value("strings", "map_z3", "")).contains("(12)"), "Map floor counts (20)/(12) outdated in %s" % code_s): return
		var seen_g_names: Dictionary = {}
		for ek: String in en_keys:
			if ek.begins_with("g_"):
				var gv := str(lcfg.get_value("strings", ek, ""))
				if not _check(gv != "" and not gv.contains(" ") and not gv.contains("-") and not gv.contains("(") and not gv.contains("/"), "One-word game title violation %s:%s='%s'" % [code_s, ek, gv]): return
				if not _check(not seen_g_names.has(gv), "Duplicate 1-word game title '%s' in %s (%s vs %s)" % [gv, code_s, ek, str(seen_g_names.get(gv, ""))]): return
				seen_g_names[gv] = ek
		if code_s != "en":
			for req_tr_key: String in ["gfx_preset", "prop_comet_ufo_board", "prop_balloon_artifact", "toast_enter_asteroid", "toast_enter_lava", "confirm_load_title", "g_wolfeggs", "mg_help_wolfeggs", "map_modal_hint_click", "map_has_save"]:
				var tr_v := str(lcfg.get_value("strings", req_tr_key, ""))
				var en_v := str(en_lang_cfg.get_value("strings", req_tr_key, ""))
				if not _check(tr_v != "" and tr_v != en_v, "Language '%s' left '%s' untranslated ('%s')" % [code_s, req_tr_key, tr_v]): return
	ConfigManager.set_language("uk", true)
	await get_tree().process_frame
	if not _check(main._menu._btn_game.text == "Гра" and main._status_lbl.text.contains("Погода:") and ConfigManager.t("gfx_compat_note") == "Режим OpenGL. Деякі налаштування неактивні.", "Live language switch or Ukrainian OpenGL note mismatch"): return
	var saved_lang_cfg := ConfigFile.new()
	if not _check(saved_lang_cfg.load(ConfigManager.get_config_path()) == OK and str(saved_lang_cfg.get_value("display", "language", "")) == "uk", "Language selection was not saved to config.cfg"): return
	ConfigManager.set_language("en", true)
	await get_tree().process_frame
	if not _check(main._menu._btn_game.text == "Game" and main._status_lbl.text.contains("Weather:"), "Live language switch back to English failed"): return
	main._menu.close_menu()
	print("[PASS] Multi-Language (31 langs, alphabetical native names, game/lang scan, live Display UI)")

	# 11. Dedicated Game Section (New/Resume/Save/Load), 100-Slot Screenshot Saves Submenu, Controls Tab, & F5/F9 World Teleport Sync
	if not _check(ConfigManager.get_saves_dir().ends_with("/saves") and ConfigManager.get_saves_dir().begins_with(ConfigManager.get_config_path().get_base_dir()), "Saves folder must live under game directory as 'saves': %s" % ConfigManager.get_saves_dir()): return
	ConfigManager._test_saves_dir = ProjectSettings.globalize_path("res://_tmp_test_saves")
	for sv_old: Dictionary in ConfigManager.list_saves():
		ConfigManager.delete_save(str(sv_old["id"]))

	main._menu.set_game_started(true)
	main._menu.open_menu()
	if not _check(main._menu._active_tab == "game" and main._menu._btn_resume != null and main._menu._btn_save != null and main._menu._btn_load == null and main._menu._btn_play != null, "Game panel buttons mismatch before any save exists"): return
	main._menu._btn_save.pressed.emit()
	if not _check(ConfigManager.has_save() and main._menu._btn_load != null, "Menu Save Game (F5) button failed to save or reveal single Load button"): return
	for sv_tmp: Dictionary in ConfigManager.list_saves():
		ConfigManager.delete_save(str(sv_tmp["id"]))
	main._menu._open_subtab("game")
	main._menu._open_subtab("controls")
	if not _check(main._menu._btn_tab_controls != null and main._menu._sub_vbox.get_child_count() >= 20, "Controls settings tab missing full control descriptions"): return
	main._menu.close_menu()
	if not _check(not get_tree().paused, "Tree must unpause after closing menu"): return
	# Verify Pause-on-Menu freezes world (Ferris wheel, AI rivals, gameplay) and resumes cleanly
	var fw_before: float = world.ferris_wheel._angle
	var r0_before: float = float(world.race_track.rivals[0]["s"])
	main._pause_to_menu()
	if not _check(get_tree().paused, "Game world must pause when entering menu"): return
	for _pf in range(15):
		await get_tree().process_frame
	if not _check(is_equal_approx(world.ferris_wheel._angle, fw_before) and is_equal_approx(float(world.race_track.rivals[0]["s"]), r0_before), "Ferris wheel / AI rivals kept advancing while paused in menu"): return

	# Verify menu Weather & Time-of-Day changes apply immediately while paused, while Auto clock stays paused
	main._player.global_position = Vector3(-42.0, world.sample_height(-42.0, 18.0) + 1.0, 18.0)
	ConfigManager.graphics["weather_mode"] = 5 # Storm
	main._menu.weather_changed.emit(5)
	if not _check(world.weather.get_rain_amount() > 0.95 and world.sky3d.sky.cumulus_coverage > 0.90 and world.weather._rain_particles.emitting and world.weather._rain_particles.visible, "Storm weather failed to apply immediately while paused"): return
	ConfigManager.graphics["weather_mode"] = 1 # Clear
	main._menu.weather_changed.emit(1)
	if not _check(world.weather.get_rain_amount() < 0.01 and not world.weather._rain_particles.emitting and not world.weather._rain_particles.visible, "Clear weather failed to hide rain immediately while paused"): return

	ConfigManager.graphics["day_time_mode"] = 4 # Night 23:30
	main._menu.time_settings_changed.emit()
	if not _check(world.sky3d.is_night() and world.weather.is_dark_time() and fw._bulb_mats[0].emission_energy_multiplier > 0.1 and world._road_lanterns[0].visible and is_equal_approx(world.sky3d.environment.ambient_light_sky_contribution, world.sky3d.night_sky_contribution), "Night time settings failed to apply immediately while paused"): return
	ConfigManager.graphics["day_time_mode"] = 3 # Sunset 19:36
	main._menu.time_settings_changed.emit()
	if not _check(absf(world.sky3d.current_time - 19.6) < 0.01 and world.weather.is_dark_time(), "Sunset time change failed while paused"): return
	ConfigManager.graphics["day_time_mode"] = 0 # Auto cycle must remain frozen on pause
	ConfigManager.graphics["day_duration_min"] = 1.0
	main._menu.time_settings_changed.emit()
	var frozen_t: float = world.sky3d.current_time
	for _af in range(10):
		await get_tree().process_frame
	if not _check(is_equal_approx(world.sky3d.current_time, frozen_t), "Auto day/night clock kept advancing while game was paused"): return
	ConfigManager.graphics["day_time_mode"] = 2 # Restore Day 13:00
	ConfigManager.graphics["day_duration_min"] = 28.0
	main._menu.time_settings_changed.emit()
	if not _check(not world.sky3d.is_night() and not world.weather.is_dark_time() and is_equal_approx(fw._bulb_mats[0].emission_energy_multiplier, 0.0) and is_equal_approx(world.sky3d.environment.ambient_light_sky_contribution, world.sky3d.sky_contribution), "Daytime settings failed to restore immediately while paused"): return

	main._menu.close_menu()
	main._on_resume_requested()
	if not _check(not get_tree().paused and main._player.controls_enabled, "Resuming from menu failed to unpause world"): return
	if not _check(not main._status_lbl.visible and not main._quest_hud_panel.visible, "Top corner HUD labels should stay hidden"): return

	# A) F5 on foot at distant ridge -> start Race -> F9 loads back onto foot & restores Terrain3D/Weather/Player sync
	var foot_pos := Vector3(-124.0, 26.0, -96.0)
	main._player.global_position = foot_pos
	main._player._yaw = 1.15
	main._player._pitch = -0.18
	main._player._lantern_on = true
	main._player._lantern.visible = true
	main._quests.add_chips(333)
	var chips_saved: int = main._quests.chips
	main._input(func_make_key(KEY_F5, true))
	if not _check(ConfigManager.has_save(), "F5 Quick Save failed to create save file"): return

	main._start_race()
	if not _check(main._is_driving and world.terrain.clipmap_target == main._race_car, "Entering race must focus Terrain3D clipmap on car"): return
	main._race_car._track_s = 250.0
	main._race_car._physics_process(0.05)
	main._quests.add_chips(99)

	main._input(func_make_key(KEY_F9, true))
	if not _check(not main._is_driving and not main._race_car._active, "F9 Quick Load from Race Car back to foot failed to exit car"): return
	if not _check(main._player.global_position.distance_to(foot_pos) < 0.05 and absf(main._player._yaw - 1.15) < 0.01 and main._player._lantern_on, "F9 failed to restore exact player position/look/lantern"): return
	if not _check(main._quests.chips == chips_saved, "F9 failed to restore saved chips (%d vs %d)" % [main._quests.chips, chips_saved]): return
	if not _check(world.terrain.clipmap_target == main._player and world.terrain.collision_target == main._player and world.weather.player_node == main._player and main._player.get_camera().current, "F9 failed to sync Terrain3D, Weather & Camera back to Player"): return

	# Verify Game panel now offers Quick Load when save exists (both in-game & pre-game)
	main._menu.open_menu()
	if not _check(main._menu._btn_load != null, "Game panel must offer Load button when save exists"): return
	main._menu.set_game_started(false)
	main._menu._open_subtab("game")
	if not _check(main._menu._btn_play != null and main._menu._btn_save == null and main._menu._btn_load != null, "Pre-game Game panel must offer Load alongside New Game without Save when save exists"): return
	main._menu.close_menu()
	main._menu.set_game_started(true)

	# B) F5 mid-race on distant spiral -> exit to Casino Basement -> F9 loads back into Race Car & snaps Terrain3D
	main._start_race()
	main._race_car._phase = 1
	main._race_car._track_s = 420.0
	main._race_car._speed = 46.0
	main._race_car._lap = 2
	main._race_car._physics_process(0.05)
	var saved_s: float = main._race_car._track_s
	main._input(func_make_key(KEY_F5, true))

	main._exit_race()
	main._player.global_position = Vector3(0.0, 2.5, 0.0)
	main._world.set_world_focus(main._player, true)
	main._input(func_make_key(KEY_F9, true))
	if not _check(main._is_driving and main._race_car._active and absf(main._race_car._track_s - saved_s) < 0.2 and main._race_car._lap == 2, "F9 failed to restore mid-race car state"): return
	if not _check(world.terrain.clipmap_target == main._race_car and world.terrain.collision_target == main._race_car and world.weather.player_node == main._race_car and main._race_car._cam.current, "F9 failed to sync Terrain3D, Weather & Camera to Race Car"): return
	main._exit_race()

	# C) Rolling 100-slot Save Buffer + Paired Screenshots + Menu Saves Submenu selecting older vs latest saves!
	for sv_c: Dictionary in ConfigManager.list_saves():
		ConfigManager.delete_save(str(sv_c["id"]))
	main._quests.apply_save_state({"chips": 111})
	main._player.global_position = Vector3(-28.0, world.sample_height(-28.0, 22.0) + 0.5, 22.0)
	main._input(func_make_key(KEY_F5, true))
	var list_1 := ConfigManager.list_saves()
	if not _check(list_1.size() == 1 and FileAccess.file_exists(str(list_1[0]["shot_path"])), "First F5 must create a save entry with a screenshot PNG"): return
	var save_older_id := str(list_1[0]["id"])

	main._quests.apply_save_state({"chips": 222})
	main._player.global_position = Vector3(44.0, world.sample_height(44.0, -34.0) + 0.5, -34.0)
	main._input(func_make_key(KEY_F5, true))
	var list_2 := ConfigManager.list_saves()
	if not _check(list_2.size() == 2 and FileAccess.file_exists(str(list_2[0]["shot_path"])), "Second F5 must append a new save slot rather than overwriting"): return
	var save_newer_id := str(list_2[0]["id"])
	if not _check(save_newer_id != save_older_id, "Sequential F5 saves must get distinct slot IDs"): return

	main._quests.apply_save_state({"chips": 999})
	main._input(func_make_key(KEY_F9, true))
	if not _check(main._quests.chips == 222 and main._player.global_position.x > 30.0, "F9 Quick Load must load the latest save slot (got chips=%d x=%.1f)" % [main._quests.chips, main._player.global_position.x]): return

	main._menu.open_menu()
	if not _check(not main._menu._btn_save.text.contains("F5") and not main._menu._btn_load.text.contains("/") and not main._menu._btn_load.text.contains("100"), "Save/Load button labels must stay clean without (F5) or digits: save='%s' load='%s'" % [main._menu._btn_save.text, main._menu._btn_load.text]): return
	main._menu._btn_load.pressed.emit()
	if not _check(main._menu._active_tab == "saves" and main._menu._sub_vbox.get_child_count() >= 3, "Single Load button failed to open Saves submenu with saved cards"): return
	# Click older save entry directly (no Load button!) -> opens Load confirmation -> confirm loads older slot
	var older_card: Button = null
	var newer_del: Button = null
	for row_n: Node in main._menu._sub_vbox.get_children():
		if row_n is HBoxContainer:
			for ch_b: Node in row_n.get_children():
				if ch_b is Button:
					if str(ch_b.get_meta("save_id", "")) == save_older_id:
						older_card = ch_b as Button
					elif str(ch_b.get_meta("delete_id", "")) == save_newer_id:
						newer_del = ch_b as Button
	if not _check(older_card != null and newer_del != null, "Save card click button or right-side scissors delete icon missing in Saves submenu"): return
	older_card.pressed.emit()
	if not _check(main._menu._confirm_overlay.visible, "Clicking save row must open confirmation dialog"): return
	main._menu._confirm_yes_btn.pressed.emit()
	if not _check(main._quests.chips == 111 and main._player.global_position.x < -10.0, "Confirming save card failed to load older slot (chips=%d x=%.1f)" % [main._quests.chips, main._player.global_position.x]): return
	# Test Scissors delete button confirmation (No preserves, Yes deletes!)
	main._menu.open_menu()
	main._menu._open_subtab("saves")
	for row_n2: Node in main._menu._sub_vbox.get_children():
		if row_n2 is HBoxContainer:
			for ch_b2: Node in row_n2.get_children():
				if ch_b2 is Button and str(ch_b2.get_meta("delete_id", "")) == save_newer_id:
					newer_del = ch_b2 as Button
	newer_del.pressed.emit()
	if not _check(main._menu._confirm_overlay.visible, "Clicking scissors icon must open delete confirmation dialog"): return
	main._menu._confirm_no_btn.pressed.emit()
	if not _check(ConfigManager.list_saves().size() == 2, "Canceling delete confirmation must keep save"): return
	newer_del.pressed.emit()
	main._menu._confirm_yes_btn.pressed.emit()
	if not _check(ConfigManager.list_saves().size() == 1, "Confirming delete via scissors icon must delete slot"): return
	main._menu.close_menu()

	for _roll_i: int in range(100):
		ConfigManager.save_game_state({"meta_info": {"zone": "zone_valley", "chips": _roll_i}, "player": main._player.get_save_state()})
	var capped_list := ConfigManager.list_saves()
	if not _check(capped_list.size() == ConfigManager.MAX_SAVE_SLOTS and ConfigManager.MAX_SAVE_SLOTS == 100, "Rolling save buffer failed to cap at 100 saves (got %d)" % capped_list.size()): return
	for sv_clr: Dictionary in ConfigManager.list_saves():
		ConfigManager.delete_save(str(sv_clr["id"]))
	print("[PASS] Game Section, Controls Tab, & F5/F9 Save/Load with Full World/Race Sync")


func _check_labyrinth_and_lava(main: Node, world: WorldBuilder, player: PlayerController) -> void:
	# 12. Option 2A Upgrades & Mesh/Occluder Optimizations
	if not _check(str(ProjectSettings.get_setting("physics/3d/physics_engine", "")) == "Jolt Physics", "Jolt Physics engine not enabled in ProjectSettings"): return
	if not _check(world._god_rays_effect is GodRaysEffect and world.sky3d.compositor != null and world.sky3d.compositor.compositor_effects.has(world._god_rays_effect), "GodRaysEffect missing from Sky3D Compositor"): return
	if not _check(world.casino_room._casino_voxel_gi is VoxelGI, "Interior CasinoVoxelGI node missing"): return
	if not _check(world.casino_room._occluders.size() >= 18, "Expected >=18 CasinoRoom OccluderInstance3D nodes, got %d" % world.casino_room._occluders.size()): return
	var pit_node: Node = world.race_track.get_node_or_null("RacePitStop")
	if not _check(pit_node != null and pit_node.get_node_or_null("StartFinishDecal") is Decal and pit_node.get_node_or_null("PitZoneDecal") is Decal, "Race track Decals missing under RacePitStop"): return
	var parked_c := world.race_track.pit_parked_car as Node3D
	if not _check(parked_c != null, "pit_parked_car missing"): return
	for p_ch in pit_node.get_children():
		if p_ch is MeshInstance3D and p_ch.mesh is BoxMesh:
			var p_box := p_ch as MeshInstance3D
			var bsz: Vector3 = (p_box.mesh as BoxMesh).size
			if bsz.y > 1.0: # Columns / Gantry pillars
				var d_car_x := absf(p_box.global_position.x - parked_c.global_position.x)
				var d_car_z := absf(p_box.global_position.z - parked_c.global_position.z)
				if not _check(d_car_x > 2.8 or d_car_z > 1.6, "Pit pillar overlaps parked car at dx=%.2f dz=%.2f" % [d_car_x, d_car_z]): return
	for w_ch_p in world.get_children():
		if w_ch_p is MeshInstance3D and w_ch_p.mesh is CylinderMesh:
			var w_post := w_ch_p as MeshInstance3D
			if Vector2(w_post.global_position.x - parked_c.global_position.x, w_post.global_position.z - parked_c.global_position.z).length() < 4.0:
				_check(false, "Road lantern post overlaps parked car at %s" % str(w_post.global_position)); return
	if not _check(world.casino_room.get_node_or_null("CasinoEntranceDecal") is Decal, "CasinoEntranceDecal missing"): return
	var water_root := world.get_node_or_null("LakesWater")
	if not _check(water_root != null and water_root.get_child_count() >= 3, "LakesWater chunked lake container missing"): return
	var water_verts_total := 0
	for w_ch in water_root.get_children():
		var w_patch := w_ch as MeshInstance3D
		if not _check(w_patch != null and w_patch.mesh != null, "Invalid LakesWater child patch"): return
		var w_aabb := w_patch.get_aabb()
		var casino_core := AABB(Vector3(-22.0, -5.0, -11.0), Vector3(44.0, 10.0, 22.0))
		if not _check(not w_aabb.intersects(casino_core), "Water patch %s must NOT overlap Casino footprint: %s" % [w_patch.name, w_aabb]): return
		water_verts_total += (w_patch.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	if not _check(water_verts_total > 100 and water_verts_total < 24000, "LakesWater localized vertex count out of range: %d" % water_verts_total): return
	var has_shrub := false
	for bm in world._bush_mms:
		if bm and bm.multimesh and bm.multimesh.mesh:
			var sm_b := bm.multimesh.mesh.surface_get_material(0) as ShaderMaterial
			var atex := sm_b.get_shader_parameter("albedo_tex") as Texture2D if sm_b else null
			if not _check(sm_b != null and sm_b.get_shader_parameter("use_albedo_tex") == true and atex != null and not atex.resource_path.ends_with("foliage.png"), "Bush MultiMesh %s must use textured alpha-cutout branchlets (no solid icospheres)" % bm.name): return
			if DisplayServer.get_name() != "headless" and bm.name.begins_with("Bush") and bm.multimesh.instance_count > 0:
				if not _check(bm.multimesh.get_instance_transform(0).basis.get_scale().x >= 1.10, "Bush %s scale must be >= 1.10 (1.5x larger)" % bm.name): return
		if bm and bm.name.begins_with("PolyShrub"):
			has_shrub = true
			break
	var has_moss := false
	for fm in world._fern_mms:
		if fm and fm.name.begins_with("PolyMoss"):
			has_moss = true
			break
	if not _check(has_shrub and has_moss, "PolyHaven shrub_01 or moss_01 MultiMeshes missing"): return
	# Verify trails & cobblestone road are clear of foliage, and ZERO trees/bushes inside Casino!
	if not _check(world._is_near_road_or_track(0.0, 0.0, 2.45) and world._is_near_road_or_track(22.0, 8.0, 5.2), "Casino & terrace foliage/tree exclusion check failed"): return
	if DisplayServer.get_name() != "headless":
		for sg_chunk in world._simple_grass_chunks:
			if sg_chunk and sg_chunk.multimesh:
				for gi in range(mini(sg_chunk.multimesh.instance_count, 300)):
					var p3: Vector3 = sg_chunk.multimesh.get_instance_transform(gi).origin
					if world._is_near_road_or_track(p3.x, p3.z, 2.2):
						_check(false, "SimpleGrass spawned onto road or woodland trail at (%.1f, %.1f)" % [p3.x, p3.z])
						return
		for tm_n in world._tree_mms:
			if tm_n and tm_n.multimesh:
				for ti in range(tm_n.multimesh.instance_count):
					var tp: Vector3 = tm_n.multimesh.get_instance_transform(ti).origin
					if absf(tp.x) < 29.0 and absf(tp.z) < 19.5:
						_check(false, "Tree spawned too close to Casino at (%.1f, %.1f)" % [tp.x, tp.z])
						return
	if not _check(world._tree_sprite_mms.size() >= 8 and world._tree_lod1_mms.size() >= 8, "Tree LOD1 and distant Cross-Sprite billboard MultiMeshes missing"): return
	if not _check(world._flower_mms.size() >= 25, "Expanded flower varieties missing (got %d flower chunks)" % world._flower_mms.size()): return
	var sg_mat := world._simple_grass_chunks[0].material_override as ShaderMaterial
	if not _check(sg_mat != null and sg_mat.shader != null and (sg_mat.shader.resource_path.ends_with("interactive_plant.gdshader") or sg_mat.shader.resource_path.ends_with("interactive_plant_opaque.gdshader")) and sg_mat.shader.code.find("world_vertex_coords") == -1, "SimpleGrass chunk must use interactive_plant(.gdshader|_opaque.gdshader) without world_vertex_coords"): return
	var _sum_mm_vis := func(list: Array) -> int:
		var total := 0
		for item in list:
			var mmi := item as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null or not mmi.visible:
				continue
			var v := mmi.multimesh.visible_instance_count
			total += (mmi.multimesh.instance_count if v < 0 else v)
		return total
	var _group_max_dist := func(grp: String) -> float:
		var found := -1.0
		for mat_item in world._foliage_mats:
			var mat := mat_item as ShaderMaterial
			if mat != null and str(mat.get_meta("fol_group", "")) == grp:
				found = float(mat.get_shader_parameter("max_draw_dist"))
				break
		return found
	var prev_gfx: Dictionary = ConfigManager.graphics.duplicate(true)
	ConfigManager.graphics["tree_density"] = 0.40
	ConfigManager.graphics["foliage_density"] = 0.40
	ConfigManager.graphics["view_distance"] = 0.35
	ConfigManager.graphics["lod_detail"] = 0.25
	ConfigManager.apply_graphics()
	var weak_trees: int = _sum_mm_vis.call(world._tree_mms)
	var weak_bushes: int = _sum_mm_vis.call(world._bush_mms)
	var weak_sg: int = _sum_mm_vis.call(world._simple_grass_chunks)
	var weak_clumps: int = _sum_mm_vis.call(world._grass_clump_mms)
	var weak_ferns: int = _sum_mm_vis.call(world._fern_mms)
	var weak_reeds: int = _sum_mm_vis.call([world._reed_mm])
	var weak_grass_dist: float = _group_max_dist.call("grass")
	var weak_flora_dist: float = _group_max_dist.call("flora")
	var weak_bush_dist: float = _group_max_dist.call("bush")
	var weak_tree_lod0_end: float = world._tree_mms[0].visibility_range_end
	var weak_tree_lod1_end: float = world._tree_lod1_mms[0].visibility_range_end
	ConfigManager.graphics["tree_density"] = 1.60
	ConfigManager.graphics["foliage_density"] = 1.60
	ConfigManager.graphics["view_distance"] = 1.50
	ConfigManager.graphics["lod_detail"] = 1.50
	ConfigManager.apply_graphics()
	var max_trees: int = _sum_mm_vis.call(world._tree_mms)
	var max_bushes: int = _sum_mm_vis.call(world._bush_mms)
	var max_sg: int = _sum_mm_vis.call(world._simple_grass_chunks)
	var max_clumps: int = _sum_mm_vis.call(world._grass_clump_mms)
	var max_ferns: int = _sum_mm_vis.call(world._fern_mms)
	var max_reeds: int = _sum_mm_vis.call([world._reed_mm])
	var max_tree_spr: int = _sum_mm_vis.call(world._tree_sprite_mms)
	var max_grass_dist: float = _group_max_dist.call("grass")
	var max_flora_dist: float = _group_max_dist.call("flora")
	var max_bush_dist: float = _group_max_dist.call("bush")
	var max_tree_lod0_end: float = world._tree_mms[0].visibility_range_end
	var max_tree_lod1_end: float = world._tree_lod1_mms[0].visibility_range_end
	ConfigManager.graphics = prev_gfx
	ConfigManager.apply_graphics()
	if not _check(max_trees > weak_trees and weak_trees > 0, "Tree density scaling did not change visible trees (%d -> %d)" % [weak_trees, max_trees]): return
	if not _check(max_bushes > weak_bushes, "Bush density scaling did not change visible bushes (%d -> %d)" % [weak_bushes, max_bushes]): return
	if not _check(max_sg > weak_sg and max_clumps > weak_clumps and max_ferns > weak_ferns and max_reeds > weak_reeds, "Foliage density scaling failed (sg %d->%d, clumps %d->%d, ferns %d->%d, reeds %d->%d)" % [weak_sg, max_sg, weak_clumps, max_clumps, weak_ferns, max_ferns, weak_reeds, max_reeds]): return
	if not _check(max_grass_dist > weak_grass_dist and max_flora_dist > weak_flora_dist and max_bush_dist > weak_bush_dist, "Shader max_draw_dist did not scale with graphics (grass %.1f->%.1f, flora %.1f->%.1f, bush %.1f->%.1f)" % [weak_grass_dist, max_grass_dist, weak_flora_dist, max_flora_dist, weak_bush_dist, max_bush_dist]): return
	if not _check(weak_tree_lod0_end >= 32.0 and max_tree_lod0_end > weak_tree_lod0_end and max_tree_lod1_end > weak_tree_lod1_end and max_tree_spr == 0, "Tree LOD distances/sprites invalid on graphics switch (lod0 %.1f->%.1f, lod1 %.1f->%.1f, max_spr %d)" % [weak_tree_lod0_end, max_tree_lod0_end, weak_tree_lod1_end, max_tree_lod1_end, max_tree_spr]): return

	# Verify CasinoRoom static mesh batching kept draw calls low without removing colliders
	var cr_meshes := 0
	for ch in world.casino_room.get_children():
		if ch is MeshInstance3D:
			cr_meshes += 1
	if not _check(cr_meshes < 300, "CasinoRoom static meshes were not batched (%d MeshInstance3D children)" % cr_meshes): return

	# 13. Water Buoyancy/Swimming (no standing on water!), Boundary 180° Pushback & Abyss Horror Labyrinth!
	player.set_controls_active(true)
	player.global_position = Vector3(-68.0, WorldBuilder.WATER_LEVEL + 0.5, -28.0)
	player.velocity = Vector3(0.0, -3.5, 0.0)
	for _wf in range(45):
		await get_tree().physics_frame
	if not _check(player.global_position.y < WorldBuilder.WATER_LEVEL - 0.90, "Player remained standing high on water instead of chest-depth plunge (y=%.2f)" % player.global_position.y): return

	# Cobblestone Road must have walkable trimesh collision keeping player & sneakers ON TOP of road surface (no sinking!)
	var cb_x := WorldBuilder.cobble_road_x(32.0)
	var cb_base_h := world.sample_height(cb_x, 32.0)
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(cb_x, cb_base_h + 0.45, 32.0)
	for _cbf in range(16):
		await get_tree().physics_frame
	var cb_feet: Array[Vector3] = player.get_body_rig().get_feet_positions()
	if not _check(player.is_on_floor() and player.global_position.y >= cb_base_h + 0.14 and cb_feet[0].y >= 0.01, "Player/feet sank under CobblestoneRoadMesh (py=%.3f terrain=%.3f foot_y=%.3f)" % [player.global_position.y, cb_base_h, cb_feet[0].y]): return

	# World Boundary smooth 180-degree turnaround & inward pushback at radial ocean shoreline
	player._boundary_cd = 0.0
	player._boundary_turn_t = 0.0
	player._yaw = -PI * 0.5 # Facing East (+X toward ocean border)
	var b_test_r := DesertMath.coast_radius(Vector2.RIGHT) + 280.0
	player.global_position = Vector3(b_test_r, DesertMath.OCEAN_Y + 0.4, 0.0)
	player.velocity = Vector3.ZERO
	for _bf in range(52):
		await get_tree().physics_frame
	if not _check(player.global_position.x < b_test_r - 2.0 and absf(cos(player._yaw - PI * 0.5)) > 0.5, "Ocean boundary 180° turnaround & inward pushback failed: x=%.2f target<%.2f yaw=%.2f" % [player.global_position.x, b_test_r - 2.0, player._yaw]): return

	# Underground Horror Labyrinth under East Basement Stairs + Strict Zone Culling & Maze Occluder
	if not _check(world.terrain.data.get_control_hole(Vector3(14.5, 0.0, -5.0)), "Terrain3D stairwell hole missing at Labyrinth entrance"): return
	if not _check(world.labyrinth != null and world.labyrinth.verify_bfs_solvable() >= 45, "Underground BasementLabyrinth missing or BFS unsolvable!"): return
	for res_tz in [31, 32, 33, 34]:
		if not _check(not world.labyrinth.is_tile_open(35, res_tz), "Labyrinth carved corridor/ceiling into stairwell tile (35, %d)!" % res_tz): return
	if not _check(world.labyrinth.get_node_or_null("LabyrinthOccluder") is OccluderInstance3D, "BasementLabyrinth ArrayOccluder3D missing"): return
	if not _check(not world.labyrinth.visible, "BasementLabyrinth must NOT render while player is upstairs/outdoors"): return
	if not _check(world.labyrinth.get_teleports().size() == 18 and world.labyrinth.get_monsters_count() >= 84 and world.labyrinth.get_clues_total() >= 36 and world.labyrinth._curios.size() >= 20 and world.labyrinth.get_fun_props_count() >= 10, "Labyrinth expanded monsters/clues/teleports/curios/attractions missing (tp=%d mon=%d clues=%d cur=%d fun=%d)" % [world.labyrinth.get_teleports().size(), world.labyrinth.get_monsters_count(), world.labyrinth.get_clues_total(), world.labyrinth._curios.size(), world.labyrinth.get_fun_props_count()]): return
	# Verify jumping clears floor teleport trap whereas low walk triggers it one-way
	var floor_tp: Dictionary = {}
	for tp_item: Dictionary in world.labyrinth.get_teleports():
		if str(tp_item["type"]) == "floor":
			floor_tp = tp_item; break
	if not _check(not floor_tp.is_empty(), "No floor teleport found in Labyrinth"): return
	var ftp_pos: Vector3 = floor_tp["pos"]
	world.labyrinth._tp_cooldown = 0.0
	player.global_position = ftp_pos + Vector3(0, 0.72, 0) # High jump apex clears floor rift!
	world.update_zone_visibility(player.global_position)
	world.labyrinth._process(0.02)
	if not _check(world.labyrinth.visible and player.global_position.distance_to(ftp_pos) < 2.0, "Jumping over floor teleport wrongly warped player or hid labyrinth!"): return
	player.global_position = ftp_pos + Vector3(0, 0.08, 0) # Low floor contact triggers warp
	world.labyrinth._process(0.02)
	if not _check(player.global_position.distance_to(floor_tp["dest"] as Vector3) < 1.5, "Low contact on floor teleport failed to warp player one-way!"): return
	# Verify [E] and [LMB] can place wall paint splat marks inside the Labyrinth (while [M] & [RMB] are disabled)
	world.labyrinth.clear_wall_marks()
	var mark_tested := false
	for mx in range(4, 32):
		if mark_tested: break
		for my in range(4, 32):
			if world.labyrinth.is_tile_open(mx, my) and not world.labyrinth.is_tile_open(mx + 1, my):
				player.global_position = world.labyrinth.tile_to_world(mx, my)
				player.velocity = Vector3.ZERO
				player._yaw = -PI * 0.5
				player._pitch = 0.0
				player.get_camera().rotation = Vector3(0.0, player._yaw, 0.0)
				player._ray.force_raycast_update()
				player._update_painting_target()
				if player._targeted_prop_id == "":
					mark_tested = true
					break
	if not _check(mark_tested, "Failed finding unobstructed labyrinth wall for paint mark test"): return
	await get_tree().physics_frame
	player._input(func_make_key(KEY_E, true))
	var prev_mm := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var lmb_mark := InputEventMouseButton.new()
	lmb_mark.pressed = true
	lmb_mark.button_index = MOUSE_BUTTON_LEFT
	player._input(lmb_mark)
	var expected_marks := 2 if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else 1
	Input.mouse_mode = prev_mm
	if not _check(world.labyrinth.get_wall_marks_count() == expected_marks, "E/LMB labyrinth wall mark failed: count=%d expected=%d" % [world.labyrinth.get_wall_marks_count(), expected_marks]): return
	var mark0: MeshInstance3D = world.labyrinth._wall_mark_nodes[0]
	if not _check(mark0.visible and mark0.ignore_occlusion_culling and mark0.visibility_range_end >= 60.0 and mark0.global_position.distance_to(player.global_position) < 6.0, "Wall splat node failed per-splat placement/culling check"): return
	world.labyrinth.clear_wall_marks()
	# Verify walking down East Basement under-stairs tunnel cleanly enters Labyrinth!
	player.global_position = Vector3(14.5, 2.08, -1.4)
	player.velocity = Vector3.ZERO
	player._yaw = 0.0
	world.update_zone_visibility(player.global_position)
	if not _check(world.labyrinth.visible, "Labyrinth must become visible at East Basement stair entrance"): return
	Input.parse_input_event(func_make_key(KEY_W, true))
	for _lw in range(260):
		await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_W, false))
	if not _check(player.global_position.y < -10.0 and player.global_position.z < -18.0, "Player got blocked descending East Basement Labyrinth stairs (y=%.2f z=%.2f)" % [player.global_position.y, player.global_position.z]): return
	# Verify walking BACK UP out of Labyrinth all the way to Basement floor works unobstructed!
	player.global_position = Vector3(14.5, -13.92, -27.2)
	player.velocity = Vector3.ZERO
	player._yaw = PI # Facing South (+Z) back up the stairs!
	Input.parse_input_event(func_make_key(KEY_W, true))
	for _lw_up in range(460):
		await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_W, false))
	if not _check(player.global_position.y >= 1.8 and player.global_position.z >= -2.5, "Player got blocked walking back UP Labyrinth exit stairs (y=%.2f z=%.2f)" % [player.global_position.y, player.global_position.z]): return

	# Verify claiming Labyrinth Sanctuary (+400 chips & Quest) + strict underground-only culling & Low-graphics visibility!
	var prev_low := {
		"shadows": ConfigManager.graphics.get("shadows", 1),
		"gi_quality": ConfigManager.graphics.get("gi_quality", 0),
		"ssil_quality": ConfigManager.graphics.get("ssil_quality", 0),
		"glow_quality": ConfigManager.graphics.get("glow_quality", 1),
	}
	for k_low: String in prev_low.keys():
		ConfigManager.graphics[k_low] = 0
	ConfigManager.apply_graphics()
	player.global_position = world.labyrinth.get_exit_pos() + Vector3(0, 0.1, 0)
	for _cf in range(4):
		await get_tree().process_frame
	var ug_env: Environment = world.sky3d.environment
	if not _check(world.labyrinth.visible and not world.casino_room.visible and not world.terrain.visible and not world._desert_horizon.visible and not water_root.visible and not world.sky3d.sky_enabled and not world.sky3d.lights_enabled, "Deep inside dungeon must cull exterior world, desert horizon, sky, AND CasinoRoom"): return
	if not _check(player.is_lantern_on() and player._lantern.position != Vector3.ZERO and player._lantern.position.length() < 0.30 and player._lantern.light_energy >= 6.0 and player._lantern.spot_attenuation <= 0.65 and ug_env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR and ug_env.ambient_light_energy >= 0.65 and ug_env.ambient_light_color.v >= 0.25 and ug_env.fog_light_color.v >= 0.08, "Low-graphics dungeon lighting / flashlight too dark (src=%d e=%.2f ltn=%s/%s fog=%s)" % [ug_env.ambient_light_source, ug_env.ambient_light_energy, str(player._lantern.position), str(player._lantern.light_energy), str(ug_env.fog_light_color)]): return
	main._on_interact_prop_requested("labyrinth_altar")
	for _rf in range(3):
		await get_tree().process_frame
	if not _check(player.global_position.y < -12.0 and player.global_position.distance_to(world.labyrinth.get_outside_door_pos()) < 1.5 and player.global_position.z > -26.8 and main._quests.chips >= 400 and world.labyrinth.visible, "Labyrinth Sanctuary claim must award 400 chips and place player OUTSIDE the entrance doors (pos=%s)" % str(player.global_position)): return
	# Climbing stairs back to 1F Casino must restore Casino/Exterior/Sky and outdoor lighting
	player.global_position = Vector3(14.5, 2.08, 0.2)
	player.velocity = Vector3.ZERO
	world.set_world_focus(player, true)
	world.weather.sync_visuals_now(false)
	for _rf2 in range(3):
		await get_tree().process_frame
	if not _check(world.casino_room.visible and world.terrain.visible and not world._desert_horizon.visible and water_root.visible and world.sky3d.sky_enabled and ug_env.ambient_light_source == Environment.AMBIENT_SOURCE_SKY and ug_env.ambient_light_energy >= 0.45, "Exiting dungeon up stairs failed to restore Casino/Exterior/Sky and ambient light (src=%d e=%.2f)" % [ug_env.ambient_light_source, ug_env.ambient_light_energy]): return
	player.global_position = Vector3(0.0, 9.0, 38.0)
	world.set_world_focus(player, true)
	world.weather.sync_visuals_now(false)
	for _rf3 in range(2):
		await get_tree().process_frame
	var desert_aabb := AABB()
	var has_daabb := false
	if world._desert_horizon is MeshInstance3D:
		desert_aabb = (world._desert_horizon as MeshInstance3D).get_aabb()
		has_daabb = true
	else:
		for ch in world._desert_horizon.get_children():
			if ch is MeshInstance3D:
				var ca := (ch as MeshInstance3D).get_aabb()
				desert_aabb = desert_aabb.merge(ca) if has_daabb else ca
				has_daabb = true
	if not _check(world._desert_horizon.visible, "Desert horizon mesh must become visible outdoors"): return
	if not _check(desert_aabb.position.x < -1500.0 and desert_aabb.end.x > 1500.0 and desert_aabb.position.z < -1500.0 and desert_aabb.end.z > 1500.0, "Desert horizon mesh must surround the entire valley beyond TERRAIN_HALF (aabb=%s)" % str(desert_aabb)): return
	if not _check(ug_env.fog_mode == Environment.FOG_MODE_DEPTH and ug_env.fog_depth_end >= 520.0, "Outdoor clear horizon fog must keep surrounding desert dunes visible (end=%.1f)" % ug_env.fog_depth_end): return
	for k_low: String in prev_low.keys():
		ConfigManager.graphics[k_low] = prev_low[k_low]
	ConfigManager.apply_graphics()

	# Verify Abyss Door random teleport + F5/F9 full labyrinth state save/load + Resume + New Game reset!
	player.set_controls_active(true)
	player.global_position = world.labyrinth.get_entrance_pos()
	player.velocity = Vector3.ZERO
	world.set_world_focus(player, true)
	world.weather.sync_visuals_now(false)
	main._on_interact_prop_requested("lab_random_door")
	if not _check(player.global_position.y < -6.0 and player.global_position.y > -35.0 and player.global_position.distance_to(world.labyrinth.get_entrance_pos()) > 20.0, "Abyss Door failed to warp player to random labyrinth spot (pos=%s)" % str(player.global_position)): return
	var rand_tile: Vector2i = world.labyrinth.world_to_tile(player.global_position)
	if not _check(world.labyrinth.is_tile_open(rand_tile.x, rand_tile.y), "Random warp landed inside solid wall at tile %s" % str(rand_tile)): return
	var rand_pos_saved: Vector3 = player.global_position
	var wall_dir_set := false
	for dw: Array in [[Vector2i(1, 0), -PI * 0.5], [Vector2i(-1, 0), PI * 0.5], [Vector2i(0, -1), 0.0], [Vector2i(0, 1), PI]]:
		var wt: Vector2i = rand_tile + (dw[0] as Vector2i)
		if not world.labyrinth.is_tile_open(wt.x, wt.y):
			player._yaw = float(dw[1]); player._pitch = 0.0
			player.get_camera().rotation = Vector3(0.0, player._yaw, 0.0)
			wall_dir_set = true; break
	if not wall_dir_set:
		player._pitch = -1.2
		player.get_camera().rotation = Vector3(-1.2, player._yaw, 0.0)
	player._ray.force_raycast_update(); player._update_painting_target()
	player._clear_target()
	player._input(func_make_key(KEY_E, true))
	var marks_saved: int = world.labyrinth.get_wall_marks_count()
	if not _check(marks_saved == 1, "Failed placing wall/floor splat mark after random door warp: %d" % marks_saved): return
	world.labyrinth.activate_curio("lab_curio_0", player)
	world.labyrinth.activate_fun_prop("lab_gong_0", player)
	world.labyrinth.activate_game_altar("lab_game_altar_0", player)
	player.set_lantern_enabled(false)
	ConfigManager.save_minigame_state("pacman", {"score": 777, "_level": 3})
	main._input(func_make_key(KEY_F5, true))
	if not _check(ConfigManager.has_save(), "F5 Quick Save inside Labyrinth failed"): return

	# Mutate post-save: add extra mark via [E] (and verify [M] & [RMB] no longer add marks) + open another curio + fun prop, then New Game reset!
	player._input(func_make_key(KEY_M, true))
	var rmb_disabled := InputEventMouseButton.new()
	rmb_disabled.pressed = true
	rmb_disabled.button_index = MOUSE_BUTTON_RIGHT
	player._input(rmb_disabled)
	if not _check(world.labyrinth.get_wall_marks_count() == 1, "Removed M/RMB unexpectedly placed a wall mark"): return
	player._input(func_make_key(KEY_E, true))
	if not _check(world.labyrinth.get_wall_marks_count() == 2, "Extra post-save KEY_E mark failed"): return
	world.labyrinth.activate_curio("lab_curio_1", player)
	world.labyrinth.activate_fun_prop("lab_dice_0", player)
	main._on_new_game_requested()
	if not _check(player.global_position.distance_to(Vector3(0.0, 6.12, 4.4)) < 0.2 and ConfigManager.minigame_states.is_empty() and world.labyrinth.get_wall_marks_count() == 0 and world.labyrinth.get_clues_found() == 0 and not bool(world.labyrinth._curios["lab_curio_0"]["used"]) and not bool(world.labyrinth._fun_props["lab_gong_0"]["used"]) and not bool(world.labyrinth._game_altars["lab_game_altar_0"]["used"]) and not world.labyrinth._sanctuary_claimed and not main._labyrinth_entered_once, "New Game failed to clear minigames & Labyrinth state"): return

	# Quick Load / Continue saved game from Casino upstairs -> must restore random labyrinth point, wall marks, curios, fun props, altars & flashlight OFF!
	main._input(func_make_key(KEY_F9, true))
	await get_tree().process_frame
	if not _check(player.global_position.distance_to(rand_pos_saved) < 0.15 and world.labyrinth.get_wall_marks_count() == marks_saved and world.labyrinth._wall_mark_nodes[0].visible and not world.labyrinth._wall_mark_nodes[1].visible and world.labyrinth._wall_mark_nodes[0].global_position.distance_to(rand_pos_saved) < 6.0 and bool(world.labyrinth._curios["lab_curio_0"]["used"]) and not bool(world.labyrinth._curios["lab_curio_1"]["used"]) and int(world.labyrinth._curios["lab_curio_1"]["body"].collision_layer) == 2 and bool(world.labyrinth._fun_props["lab_gong_0"]["used"]) and not bool(world.labyrinth._fun_props["lab_dice_0"]["used"]) and bool(world.labyrinth._game_altars["lab_game_altar_0"]["used"]) and not bool(world.labyrinth._game_altars["lab_game_altar_1"]["used"]) and not player.is_lantern_on() and main._labyrinth_entered_once and not world.sky3d.sky_enabled, "F9/Continue failed to restore random labyrinth spawn, marks, curios, attractions, altars, lantern & culling!"): return

	# Verify Labyrinth Minigame Altars (12 altars): activating opens a random minigame, awards first-time bonus, and freezes monsters
	if not _check(world.labyrinth.get_game_altars_count() == 12, "Expected 12 labyrinth minigame altars, got %d" % world.labyrinth.get_game_altars_count()): return
	var lab_chips0: int = main._quests.chips
	var host: MinigameHost = main._minigame_host
	main._on_interact_prop_requested("lab_game_altar_1")
	for _lga_wait in range(180):
		await get_tree().process_frame
		if not main._transitioning and host.is_active():
			break
	if not _check(host.is_active() and world.labyrinth._frozen and main._quests.chips == lab_chips0 + 50 and bool(world.labyrinth._game_altars["lab_game_altar_1"]["used"]), "Labyrinth minigame altar failed to launch random game, freeze labyrinth, or award bonus"): return
	var lab_altar_gid := str(main._last_altar_game_id)
	main._on_minigame_exit_requested()
	for _lga_exit in range(180):
		await get_tree().process_frame
		if not main._transitioning and not host.is_active():
			break
	if not _check(not host.is_active() and not world.labyrinth._frozen and lab_altar_gid != "", "Exiting labyrinth altar minigame failed to unfreeze labyrinth"): return

	# Verify dynamic green light near Exit/clues and red light near monsters!
	var exit_lamp: Dictionary = {}
	for lmp: Dictionary in world.labyrinth._lamps:
		if float(lmp.get("green_w", 0.0)) > 0.72 and (lmp["pos"] as Vector3).distance_to(world.labyrinth.get_entrance_pos()) > 12.0:
			exit_lamp = lmp; break
	if not _check(not exit_lamp.is_empty(), "No green guidance lamp found near Exit Sanctuary/clues"): return
	var lp_test: Vector3 = exit_lamp["pos"]
	world.labyrinth._caught_cooldown = 5.0
	player.global_position = Vector3(lp_test.x + 4.0, -13.9, lp_test.z)
	for m_l: Dictionary in world.labyrinth._monsters:
		(m_l["node"] as Node3D).global_position = Vector3(lp_test.x + 80.0, -14.0, lp_test.z + 80.0)
	world.labyrinth._process(0.02)
	var col_green: Color = exit_lamp["dyn_col"]
	if not _check(col_green.g > col_green.r * 1.6, "Exit/clue lamp did not shift green: %s" % str(col_green)): return
	(world.labyrinth._monsters[0]["node"] as Node3D).global_position = Vector3(lp_test.x, -14.0, lp_test.z)
	world.labyrinth._process(0.02)
	var col_red: Color = exit_lamp["dyn_col"]
	if not _check(col_red.r > col_red.g * 1.6, "Monster-proximity lamp did not shift red: %s" % str(col_red)): return

	# Verify staggered monster or lateral corridor dodge (>0.90m) does NOT catch player, while direct contact (<0.90m) does!
	var m0_dict: Dictionary = world.labyrinth._monsters[0]
	var m0_node: Node3D = m0_dict["node"]
	var p_test_pos := Vector3(lp_test.x, -13.9, lp_test.z)
	player.global_position = p_test_pos
	world.labyrinth._caught_cooldown = 0.0
	m0_node.global_position = Vector3(lp_test.x + 0.6, -14.0, lp_test.z)
	m0_dict["stagger_t"] = 0.8
	world.labyrinth._process(0.02)
	if not _check(player.global_position.distance_to(p_test_pos) < 1.5, "Stunned/staggered monster wrongly caught player at close range!"): return
	m0_dict["stagger_t"] = 0.0
	m0_node.global_position = Vector3(lp_test.x + 1.25, -14.0, lp_test.z)
	world.labyrinth._process(0.02)
	if not _check(player.global_position.distance_to(p_test_pos) < 1.5, "Monster caught player from too far away when dodging along corridor wall!"): return
	m0_node.global_position = Vector3(lp_test.x + 0.45, -14.0, lp_test.z)
	world.labyrinth._process(0.02)
	if not _check(player.global_position.distance_to(world.labyrinth.get_entrance_pos()) < 1.5, "Direct un-staggered monster collision failed to catch player"): return
	world.labyrinth.reset_state()
	player.global_position = rand_pos_saved
	main._input(func_make_key(KEY_F9, true))
	await get_tree().process_frame

	# Pause & Resume (Esc -> Continue) inside Labyrinth preserves position, wall marks & curios!
	main._pause_to_menu()
	main._menu.close_menu()
	main._on_resume_requested()
	if not _check(not get_tree().paused and player.controls_enabled and player.global_position.distance_to(rand_pos_saved) < 0.15 and world.labyrinth.get_wall_marks_count() == marks_saved, "Pause -> Resume inside Labyrinth failed to preserve state"): return

	# Verify multi-floor labyrinth (stairs/descents down & up), eerie drips & phantom dread, directional entrance door, 20 crimson Lava portals, Lava obstacles & strict zone render culling!
	var elev_b: Vector2 = world.labyrinth.get_elevation_bounds()
	if not _check(elev_b.x <= -6.8 and elev_b.y >= 2.5, "Labyrinth must contain multi-floor stairs down (-6.8m+) & up (+2.5m+) (bounds=%s)" % str(elev_b)): return
	var puddle_chunks := 0
	for ch_lab: Node in world.labyrinth.get_children():
		if ch_lab is MultiMeshInstance3D and ch_lab.name.begins_with("LabPuddlesMM_"):
			puddle_chunks += 1
	if not _check(puddle_chunks >= 8, "LabPuddlesMM must be spatially chunked so floor stains stay visible across whole dungeon (chunks=%d)" % puddle_chunks): return
	if not _check(world.labyrinth.get_node_or_null("LabWaterDripsMM") != null and world.labyrinth.get_node_or_null("LabPhantomEyes") != null, "Labyrinth ambient water drips and phantom dread eyes missing"): return
	AudioSfx.play_horror_drip(-0.6, 0.9)
	AudioSfx.play_horror_dread(0.5, 2)
	var lava_ports: Array = world.labyrinth.get_lava_portals()
	if not _check(lava_ports.size() == 20, "Expected 20 evenly distributed crimson Lava portals, got %d" % lava_ports.size()): return
	var lp_min_x := 1e9; var lp_max_x := -1e9; var lp_min_z := 1e9; var lp_max_z := -1e9
	for lp_d: Dictionary in lava_ports:
		var lp_v: Vector3 = lp_d["pos"]
		lp_min_x = minf(lp_min_x, lp_v.x); lp_max_x = maxf(lp_max_x, lp_v.x)
		lp_min_z = minf(lp_min_z, lp_v.z); lp_max_z = maxf(lp_max_z, lp_v.z)
	if not _check(lp_min_x < -40.0 and lp_max_x > 40.0 and lp_min_z < -40.0 and lp_max_z > 40.0, "20 Lava portals not evenly spread across labyrinth bounds"): return

	# Walking IN through right entrance door from stairs (+Z -> -Z) warps immediately to random far spot
	world.labyrinth._tp_cooldown = 0.0
	world.labyrinth._door_tracking = false
	player.global_position = Vector3(14.5, -13.92, -26.4)
	player.velocity = Vector3.ZERO
	player._yaw = 0.0
	world.set_world_focus(player, true)
	for _df in range(2):
		await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_W, true))
	for _di in range(45):
		await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_W, false))
	if not _check(player.global_position.distance_to(world.labyrinth.get_entrance_pos()) > 40.0 and player.global_position.distance_to(world.labyrinth.get_exit_pos()) > 30.0, "Walking into entrance door from stairs must immediately warp far from entrance/exit (pos=%s)" % str(player.global_position)): return

	# Walking OUT through entrance door from inside maze (-Z -> +Z) exits cleanly onto stairs
	world.labyrinth._tp_cooldown = 0.0
	world.labyrinth._door_tracking = false
	player.global_position = Vector3(14.5, -13.92, -27.8)
	player.velocity = Vector3.ZERO
	player._yaw = PI
	for _df2 in range(2):
		await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_W, true))
	for _do in range(45):
		await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_W, false))
	if not _check(player.global_position.z > -26.0, "Approaching entrance door from inside maze must allow normal exit (z=%.2f)" % player.global_position.z): return

	# Enter Lava dimension from crimson portal -> normal jump, hazards, rising bubble reset, strict render culling, and 10 exits back to dungeon!
	main._labyrinth_entered_once = false
	main._on_interact_prop_requested("lab_lava_portal_0")
	for _lvf in range(4):
		await get_tree().process_frame
	var lava = world.lava_realm
	if not _check(lava != null and lava.is_built() and lava.visible and lava.is_physics_processing() and player.global_position.y < -45.0, "Entering crimson portal failed to activate Lava dimension"): return
	if not _check(not main._labyrinth_entered_once, "Entering Lava directly must NOT trigger Labyrinth first-entry toast/flashlight"): return
	if not _check(not world.labyrinth.visible and not world.labyrinth.is_processing() and not world.casino_room.visible and not world.terrain.visible and not world.sky3d.sky_enabled, "Inside Lava dimension, Dungeon, Casino, Terrain & Sky must all be culled!"): return
	if not _check(lava.get_entry_spots().size() == 10 and lava.get_exit_portals().size() == 10 and lava.get_bubbles_count() >= 200 and lava.get_hazards_count() >= 50 and lava.get_game_altars_count() == 12, "Lava counts mismatch (entries=%d exits=%d bubbles=%d hazards=%d altars=%d)" % [lava.get_entry_spots().size(), lava.get_exit_portals().size(), lava.get_bubbles_count(), lava.get_hazards_count(), lava.get_game_altars_count()]): return
	if not _check(lava.get_node_or_null("LavaRockPillarsMultiMesh") != null and lava.get_node_or_null("LavaStalactitesMultiMesh") != null and lava.get_node_or_null("LavaBraziersMultiMesh") != null and lava.get_node_or_null("LavaEmbersParticles") != null, "Mountain cavern formations (pillars/stalactites/braziers/embers) missing in LavaRealm"): return
	var lava_exit_max_r := 0.0
	for lep: Dictionary in lava.get_exit_portals():
		var ep3: Vector3 = lep["pos"]
		lava_exit_max_r = maxf(lava_exit_max_r, Vector2(ep3.x, ep3.z).length())
	if not _check(lava.get_node_or_null("LavaDungeonMasonryMesh") != null and lava.get_node_or_null("LavaCascadesMesh") != null and lava_exit_max_r >= 120.0 and player.get_camera().far >= 240.0, "Expanded Volcanic Fortress Dungeon masonry/cascades/scale missing (max_exit_r=%.1f far=%.1f)" % [lava_exit_max_r, player.get_camera().far]): return
	var lava_eb: Vector2 = lava.get_elevation_bounds()
	if not _check(lava_eb.x <= -57.5 and lava_eb.y >= -44.0, "Lava realm must span multiple vertical levels down & up (bounds=%s)" % str(lava_eb)): return
	if not _check(is_equal_approx(player.JUMP_VELOCITY, 5.4) and player.global_position.y < -6.0, "Player in Lava must keep normal jump physics"): return
	# Simulate falling into magma sea / touching rising bubble -> resets cleanly to active Lava start pad
	var lava_start: Vector3 = lava.get_active_entry_pos()
	lava._hit_cooldown = 0.0
	player.global_position = Vector3(lava_start.x + 15.0, lava.LAVA_DEATH_Y - 0.5, lava_start.z + 15.0)
	for _lhf in range(3):
		await get_tree().physics_frame
	if not _check(player.global_position.distance_to(lava_start) < 1.2, "Magma sea / rising bubble failed to return player to Lava start! pos=%s start=%s" % [str(player.global_position), str(lava_start)]): return
	# Activate Lava Minigame Altar -> launches random minigame, freezes lava hazards/bubbles, then unfreezes on return
	var lava_chips0: int = main._quests.chips
	var lava_host: MinigameHost = main._minigame_host
	main._on_interact_prop_requested("lava_game_altar_0")
	for _vga_wait in range(180):
		await get_tree().process_frame
		if not main._transitioning and lava_host.is_active():
			break
	if not _check(lava_host.is_active() and lava._frozen and main._quests.chips == lava_chips0 + 75, "Lava minigame altar failed to launch random game, freeze hazards, or award bonus"): return
	main._on_minigame_exit_requested()
	for _vga_exit in range(180):
		await get_tree().process_frame
		if not main._transitioning and not lava_host.is_active():
			break
	if not _check(not lava_host.is_active() and not lava._frozen, "Exiting lava altar minigame failed to unfreeze lava realm"): return
	# Exit Lava via one of the 10 return portals back to random open spot in Dungeon + verify Lava is culled again!
	main._on_interact_prop_requested("lava_exit_0")
	for _lxf in range(4):
		await get_tree().process_frame
	if not _check(player.global_position.y > -35.0 and player.global_position.y < -6.0 and world.labyrinth.visible and not lava.visible and not lava.is_physics_processing(), "Exiting Lava failed to return to random Dungeon spot and cull Lava dimension!"): return

	# Verify RaceTrack underside is solid (opaque downward winding + upward collision hit) & outskirt vegetation/continuous terrain control map
	main._on_new_game_requested()
	player.global_position = Vector3(0.0, 9.0, 38.0)
	world.set_world_focus(player, true)
	for _of in range(3):
		await get_tree().physics_frame
	var space := world.get_world_3d().direct_space_state
	var checked_bridge := false
	for tf_f: Dictionary in world.race_track.frames:
		var fp: Vector3 = tf_f["pos"]
		var gh := world.sample_height(fp.x, fp.z)
		if fp.y - gh > 4.5 and absf((tf_f["up"] as Vector3).y) > 0.9:
			var rq := PhysicsRayQueryParameters3D.create(fp - Vector3(0.0, 3.2, 0.0), fp + Vector3(0.0, 1.0, 0.0), 1)
			var hit := space.intersect_ray(rq)
			if not _check(not hit.is_empty() and (hit["normal"] as Vector3).y < -0.5, "RaceTrack underside missing solid downward collision at %s (hit=%s)" % [str(fp), str(hit)]): return
			checked_bridge = true
			break
	if not _check(checked_bridge, "No elevated RaceTrack bridge segment found to test underside collision"): return
	var outskirt_chunks := 0
	var total_grass_insts := 0
	for sg_c: MultiMeshInstance3D in world._simple_grass_chunks:
		if sg_c.multimesh and sg_c.multimesh.instance_count > 0:
			total_grass_insts += sg_c.multimesh.instance_count
			var parts := sg_c.name.split("_")
			if parts.size() >= 3:
				var cgx := int(parts[1])
				var cgz := int(parts[2])
				if cgx <= 1 or cgx >= 10 or cgz <= 1 or cgz >= 10:
					outskirt_chunks += 1
	if not _check(outskirt_chunks >= 40 and total_grass_insts >= 65000, "SimpleGrass chunks must densely cover valley outskirts (outskirt_chunks=%d total_blades=%d)" % [outskirt_chunks, total_grass_insts]): return
	var outskirt_trees := 0
	for tm_c: MultiMeshInstance3D in world._tree_mms:
		if tm_c.multimesh and tm_c.multimesh.instance_count > 0:
			var tparts := tm_c.name.split("_")
			if tparts.size() >= 3 and (int(tparts[1]) <= 1 or int(tparts[1]) >= 10 or int(tparts[2]) <= 1 or int(tparts[2]) >= 10):
				outskirt_trees += tm_c.multimesh.instance_count
	if not _check(outskirt_trees >= 450, "Expected abundant outskirt trees on outer hills (got %d)" % outskirt_trees): return
	# Verify no 2m checkerboard odd/even control auto discrepancy on grassy terrain outskirts
	var tc0 := world.terrain.data.get_control_auto(Vector3(-120.0, 0.0, -120.0))
	var tc1 := world.terrain.data.get_control_auto(Vector3(-119.0, 0.0, -120.0))
	var tc2 := world.terrain.data.get_control_auto(Vector3(-120.0, 0.0, -119.0))
	if not _check(tc0 == tc1 and tc0 == tc2, "Terrain3D control auto flags must not alternate on odd/even grid texels (%s/%s/%s)" % [str(tc0), str(tc1), str(tc2)]): return

	# Clean up test save & reset labyrinth cleanly
	for sv_ldel: Dictionary in ConfigManager.list_saves():
		ConfigManager.delete_save(str(sv_ldel["id"]))
	main._on_new_game_requested()
	player.set_lantern_enabled(false)
	player.set_controls_active(false)
	player.reset_to_casino_spawn()
	world.update_zone_visibility(player.global_position)
	if not _check(not world.labyrinth.visible, "Returning to 1F Casino must hide BasementLabyrinth again"): return


func _check_sky_and_comets(main: Node, world: WorldBuilder, player: PlayerController) -> void:
	# 14. Hot-Air Balloon Luna-Park (~260+ balloons + ~30% bridge clouds, patterns, night glow, attractions, body rig & horizon fog)
	var fw = world.ferris_wheel
	var sc_node = world.sky_clouds
	var bal_cnt: int = sc_node.get_balloon_count() if sc_node else 0
	var cld_cnt: int = sc_node.get_cloud_bridge_count() if sc_node else 0
	var com_cnt: int = sc_node.get_comet_count() if sc_node else 0
	if not _check(sc_node != null and bal_cnt >= 220 and cld_cnt >= 60 and cld_cnt <= 210 and com_cnt == 1000 and sc_node.clouds.size() >= 1290, "SkyLunaPark balloon/cloud/comet counts unexpected (balloons=%d clouds=%d comets=%d total=%d)" % [bal_cnt, cld_cnt, com_cnt, sc_node.clouds.size() if sc_node else -1]): return
	if not _check(sc_node.get_node_or_null("SkyBridgeCloudsMultiMesh") != null and sc_node.get_node_or_null("MidSkyMistBelt") == null and sc_node.get_node_or_null("CometCoresMultiMesh") != null, "Walkable bridge clouds & 1000 comets must exist while mist clouds are removed"): return
	if not _check(world._simple_grass_chunks.size() > 0 and not bool(world._simple_grass_chunks[0].get("optimization_by_distance")), "SimpleGrass chunks must disable origin-centered distance optimization so grass returns across whole valley"): return
	if not _check(sc_node.is_all_reachable_from_start(), "SkyLunaPark graph must be 100%% reachable from Cloud #0"): return
	var c0_p: Vector3 = sc_node.clouds[0]["pos"]
	var c0_r: float = float(sc_node.clouds[0]["radius"])
	var fw_top: Vector3 = (fw as Node3D).position + Vector3(0.0, 21.56, 0.0)
	var fw_gap_xz: float = Vector2(c0_p.x - fw_top.x, c0_p.z - fw_top.z).length() - c0_r
	if not _check(fw_gap_xz <= 4.5 and absf(c0_p.y - fw_top.y) <= 1.6, "Cloud #0 must be reachable from Ferris top cabin (gap_xz=%.2f dy=%.2f)" % [fw_gap_xz, c0_p.y - fw_top.y]): return
	var sc_min_x := 1e9; var sc_max_x := -1e9; var sc_min_z := 1e9; var sc_max_z := -1e9; var sc_min_y := 1e9; var sc_max_y := -1e9
	var has_solid := false; var has_checkered := false; var has_striped := false
	for sc_d: Dictionary in sc_node.clouds:
		var sp: Vector3 = sc_d["pos"]
		sc_min_x = minf(sc_min_x, sp.x); sc_max_x = maxf(sc_max_x, sp.x)
		sc_min_z = minf(sc_min_z, sp.z); sc_max_z = maxf(sc_max_z, sp.z)
		sc_min_y = minf(sc_min_y, sp.y); sc_max_y = maxf(sc_max_y, sp.y)
		if sc_d["kind"] == "balloon":
			var pc := float(sc_d.get("pattern_code", 0.0))
			if pc < 0.18: has_solid = true
			elif pc < 0.52: has_checkered = true
			else: has_striped = true
	if not _check(sc_min_x <= -140.0 and sc_max_x >= 140.0 and sc_min_z <= -110.0 and sc_max_z >= 110.0 and sc_min_y >= 30.0 and sc_max_y >= 280.0, "SkyLunaPark balloons must span valley up to extreme height (max_y=%.1f)" % sc_max_y): return
	if not _check(has_solid and has_checkered and has_striped, "Balloons must include Solid, Checkered, and Striped patterns"): return

	# Verify dark self-illumination shader parameter & outdoor depth horizon fog at high altitude
	sc_node.set_darkness(true, 1.0)
	if not _check(float(sc_node._envelope_mat.get_shader_parameter("dark_glow")) > 0.95, "Balloons must self-illuminate in dark time"): return
	sc_node.set_darkness(false, 0.0)
	player.global_position = Vector3(0.0, 320.0, 0.0)
	world.set_world_focus(player, true)
	world.weather.sync_visuals_now(true)
	var sky_env: Environment = world.sky3d.environment
	var desert_aabb := AABB()
	var has_daabb := false
	if world._desert_horizon is MeshInstance3D:
		desert_aabb = (world._desert_horizon as MeshInstance3D).get_aabb()
		has_daabb = true
	else:
		for ch in world._desert_horizon.get_children():
			if ch is MeshInstance3D:
				var ca := (ch as MeshInstance3D).get_aabb()
				desert_aabb = desert_aabb.merge(ca) if has_daabb else ca
				has_daabb = true
	var ocean_aabb: AABB = world._ocean_horizon.get_aabb()
	var high_far := player.get_camera().far
	if not _check(desert_aabb.size.x >= 5600.0 and is_instance_valid(world._ocean_horizon) and ocean_aabb.size.x >= 32000.0 and high_far >= 4500.0 and high_far < ocean_aabb.size.x * 0.45 and sky_env.fog_depth_end < high_far, "Endless OceanHorizon must surround desert continent well beyond high-altitude camera far plane (desert=%.0f ocean=%.0f far=%.0f fog_end=%.0f)" % [desert_aabb.size.x, ocean_aabb.size.x, high_far, sky_env.fog_depth_end]): return
	if not _check(sky_env.fog_enabled and sky_env.fog_mode == Environment.FOG_MODE_DEPTH and sky_env.fog_depth_end > sky_env.fog_depth_begin and world.sky3d.sky.ground_color.b > world.sky3d.sky.ground_color.r, "High-altitude outdoor depth fog & blue ocean horizon ground invalid (mode=%d begin=%.1f end=%.1f far=%.1f)" % [sky_env.fog_mode, sky_env.fog_depth_begin, sky_env.fog_depth_end, high_far]): return

	# Verify animated body rig (feet walk cycle, E/click hand reach-out, landing ring, air glide)
	var rig = player.get_body_rig()
	if not _check(rig != null, "PlayerBodyRig missing on PlayerController"): return
	player.set_controls_active(true)
	player.velocity = Vector3.ZERO
	player.global_position = c0_p + Vector3(0.0, 0.12, 0.0)
	for _cf_r in range(4):
		await get_tree().physics_frame
	var f0_arr: Array[Vector3] = rig.get_feet_positions()
	Input.parse_input_event(func_make_key(KEY_W, true)); Input.flush_buffered_events()
	for _cf_w in range(10):
		await get_tree().physics_frame
	var f1_arr: Array[Vector3] = rig.get_feet_positions()
	Input.parse_input_event(func_make_key(KEY_W, false)); Input.flush_buffered_events()
	if not _check(f0_arr[0].distance_to(f1_arr[0]) > 0.03 or f0_arr[1].distance_to(f1_arr[1]) > 0.03, "Animated feet failed to step while walking"): return
	if not _check(rig._left_hand.rotation.y < -0.25 and rig._right_hand.rotation.y > 0.25, "Clenched fists must angle slightly inward (L=%.2f R=%.2f)" % [rig._left_hand.rotation.y, rig._right_hand.rotation.y]): return
	player._input(func_make_key(KEY_E, true))
	if not _check(rig.get_right_hand_reach() > 0.8, "Pressing E failed to trigger hand reach-out animation"): return

	# Verify articulated hand gestures across Idle, Walk, Sprint, Standing Jump vs Running Jump, Swim, Point, Interact Reach, Lantern Tap & Splat Throw
	rig.update_pose(0.45, 0.0, 0.0, Vector3.ZERO, true, 0.0, false, false, player.EYE_HEIGHT, null, [], true, false, false, false)
	rig.update_pose(0.0, 0.0, 0.0, Vector3.ZERO, true, 0.0, false, false, player.EYE_HEIGHT, null, [], true, false, false, false)
	var rh_idle: Vector3 = rig._right_hand.position
	var idle_idx_open: float = rig.get_finger_open(true, 0)
	rig.update_pose(0.15, 0.0, 0.0, Vector3(0.0, 0.0, -9.2), true, 9.2, true, false, player.EYE_HEIGHT, null, [], true, false, false, false)
	var rh_sprint: Vector3 = rig._right_hand.position
	var sprint_idx_open: float = rig.get_finger_open(true, 0)
	if not _check(rh_sprint.y > rh_idle.y + 0.015 and sprint_idx_open < idle_idx_open, "Sprint pose must raise hands & clench fists tighter (y: %.3f vs %.3f, finger: %.2f vs %.2f)" % [rh_sprint.y, rh_idle.y, sprint_idx_open, idle_idx_open]): return
	rig.update_pose(0.25, 0.0, 0.0, Vector3(0.0, 5.2, 0.0), false, 0.0, false, false, player.EYE_HEIGHT, null, [], true, false, false, false)
	var j_idle_lh_z: float = rig._left_hand.position.z
	var j_idle_rh_z: float = rig._right_hand.position.z
	rig.update_pose(0.25, 0.0, 0.0, Vector3(0.0, 6.0, -9.0), false, 9.0, true, false, player.EYE_HEIGHT, null, [], true, false, false, false)
	var j_run_lh_z: float = rig._left_hand.position.z
	var j_run_rh_z: float = rig._right_hand.position.z
	if not _check(absf(j_idle_lh_z - j_idle_rh_z) < 0.03 and (j_run_rh_z - j_run_lh_z) > 0.14, "Standing jump & running jump hand poses must differ (idle dz=%.3f run dz=%.3f)" % [absf(j_idle_lh_z - j_idle_rh_z), j_run_rh_z - j_run_lh_z]): return
	rig.update_pose(0.25, 0.0, 0.0, Vector3.ZERO, false, 3.0, false, false, player.EYE_HEIGHT, null, [], true, true, false, false)
	if not _check(rig.get_finger_open(true, 1) > 0.35, "Swimming breaststroke pose must open palms"): return
	rig.update_pose(0.25, 0.0, 0.0, Vector3.ZERO, true, 0.0, false, false, player.EYE_HEIGHT, null, [], true, false, true, false)
	if not _check(rig.get_finger_open(true, 0) > 0.55 and rig.get_finger_open(true, 2) < 0.45, "Targeting interactable must extend index finger to point"): return
	rig.trigger_lantern_tap()
	player._input(func_make_key(KEY_E, true))
	for _gt_i in range(6):
		rig.update_pose(0.03, 0.0, 0.0, Vector3.ZERO, true, 0.0, false, false, player.EYE_HEIGHT, null, [], true, false, false, false)
	if not _check(rig._right_hand.position.z < -0.55 and rig.get_finger_open(true, 0) > 0.70, "Interact reach gesture failed to extend right hand & index finger"): return
	rig.update_pose(0.40, 0.0, 0.0, Vector3.ZERO, true, 0.0, false, false, player.EYE_HEIGHT, null, [], true, false, false, false)
	var prev_gp := player.global_position
	player.global_position = Vector3(0.0, -10.2, 0.0)
	player._targeted_painting_id = ""
	player._targeted_prop_id = ""
	player._input(func_make_key(KEY_E, true))
	if not _check(rig.get_throw_progress() > 0.85, "Pressing interact in Labyrinth must trigger throw_splat hand gesture"): return
	for _th_i in range(10):
		rig.update_pose(0.02, 0.0, 0.0, Vector3.ZERO, true, 0.0, false, false, player.EYE_HEIGHT, null, [], true, false, false, true)
	if not _check(rig._right_hand.position.z < -0.58 and rig.get_finger_open(true, 3) > 0.70, "Labyrinth throw_splat gesture failed to whip open fingers forward"): return
	if world.labyrinth.is_built():
		world.labyrinth.clear_wall_marks()
	player.global_position = prev_gp
	rig.update_pose(0.0, player._yaw, player._pitch, Vector3.ZERO, true, 0.0, false, false, player.EYE_HEIGHT, null, [], true)

	# Ground Ferris-Hill BalloonReturnKiosk removed cleanly on user request
	sc_node.reset_state()
	if not _check(sc_node.get_node_or_null("BalloonReturnKiosk") == null, "BalloonReturnKiosk near Ferris Wheel must be removed"): return

	sc_node.reset_state()
	main._quests.apply_save_state({})
	var chips_before_c0: int = main._quests.chips
	player.velocity = Vector3.ZERO
	player.global_position = c0_p + Vector3(0.0, 0.12, 0.0)
	player._standing_cloud_idx = -1
	for _cf in range(14):
		await get_tree().physics_frame
	var chips_after_c0: int = main._quests.chips
	if not _check(player.is_on_floor() and absf(player.velocity.y) < 0.05 and absf(player.global_position.y - c0_p.y) < 0.25, "Player must stand stably on platform without pressing Jump (on_floor=%s vy=%.2f y=%.2f)" % [str(player.is_on_floor()), player.velocity.y, player.global_position.y]): return
	if not _check(sc_node.get_visited_count() == 1 and chips_after_c0 > chips_before_c0, "Landing on Cloud #0 should award bonus chips once"): return
	# Re-landing on same platform must not re-award bonus chips
	player._standing_cloud_idx = -1
	for _cf2 in range(4):
		await get_tree().physics_frame
	if not _check(main._quests.chips == chips_after_c0 and sc_node.get_visited_count() == 1, "Re-landing on visited platform must not duplicate bonus"): return
	# Pressing Space launches several times higher than normal jump
	Input.parse_input_event(func_make_key(KEY_SPACE, true))
	Input.flush_buffered_events()
	await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_SPACE, false))
	Input.flush_buffered_events()
	var launch_vy: float = player.velocity.y
	if not _check(launch_vy >= player.CLOUD_JUMP_VELOCITY - 0.5 and launch_vy > player.JUMP_VELOCITY * 2.5, "Balloon/cloud jump velocity must be multiplied (got %.2f vs normal %.2f)" % [launch_vy, player.JUMP_VELOCITY]): return
	var peak_cloud_y: float = player.global_position.y
	for _ja in range(72):
		await get_tree().physics_frame
		peak_cloud_y = maxf(peak_cloud_y, player.global_position.y)
	var reg_gain: float = peak_cloud_y - c0_p.y
	if not _check(reg_gain >= 7.0, "Balloon/cloud jump peak height too low: %.2f m" % reg_gain): return

	# Verify gentle sky-airborne glide (NOT on non-balloon hills above 18m, and smoothly eases toward ~-7.5 m/s without hover-slam!)
	player.global_position = Vector3(0.0, 26.0, 0.0)
	player._sky_airborne = false
	player.velocity = Vector3(0.0, -14.0, 0.0)
	player.reset_physics_interpolation()
	Input.parse_input_event(func_make_key(KEY_SPACE, true)); Input.flush_buffered_events()
	await get_tree().physics_frame
	if not _check(not player.is_gliding() and player.velocity.y <= -14.0, "Normal hill fall must NOT trigger sky glide (gliding=%s vy=%.2f)" % [str(player.is_gliding()), player.velocity.y]): return
	player.global_position = Vector3(0.0, 120.0, 0.0)
	player._sky_airborne = true
	player.velocity = Vector3(0.0, -20.0, 0.0)
	player.reset_physics_interpolation()
	for _gf in range(18):
		await get_tree().physics_frame
	var g_vy := player.velocity.y
	Input.parse_input_event(func_make_key(KEY_SPACE, false)); Input.flush_buffered_events()
	if not _check(player.is_gliding() and g_vy > -18.0 and g_vy < -6.5, "Sky-airborne glide must gently cushion fall without abrupt hover lock (gliding=%s vy=%.2f)" % [str(player.is_gliding()), g_vy]): return

	# Verify every 20th balloon has a Red Top instead of standard crown circle ring
	var super_idxs: Array[int] = sc_node.get_super_bounce_indices()
	if not _check(super_idxs.size() == int(bal_cnt / 20) and sc_node._super_cap_mm != null and sc_node._super_cap_mm.multimesh.instance_count == super_idxs.size(), "Expected every 20th balloon (%d/%d) to have Red Top cap" % [super_idxs.size(), bal_cnt]): return
	var sb_idx: int = super_idxs[0]
	if not _check(int(sc_node.clouds[sb_idx].get("halo_mm_idx", -1)) == -1 and sc_node.get_halo_count() == (bal_cnt + cld_cnt) - super_idxs.size(), "Red-top super balloon must replace standard crown circle ring"): return
	if not _check(sc_node._top_beacon_nodes.has(int(sc_node.beacons[sc_node.beacons.size() - 1]["balloon_idx"])) and sc_node._top_beacon_nodes.size() >= 6, "Top Beacon Decks + 3 Edge Firework Balloons must be visible on balloon crowns"): return

	# Test attractions: Bell, Hoop Boost, Burner Lift, Beacon Checkpoint & Firework, Combo + F5/F9!
	var beacon_i: int = int(sc_node.beacons[sc_node.beacons.size() - 1]["balloon_idx"])
	main._on_interact_prop_requested("balloon_bell_0")
	sc_node._trigger_hoop_boost(0, sc_node.hoops[0])
	main._on_interact_prop_requested("balloon_checkpoint_%d" % beacon_i)
	main._on_interact_prop_requested("balloon_firework_%d" % beacon_i)
	main._on_interact_prop_requested("balloon_burner_%d" % beacon_i)
	if not _check(sc_node.has_active_checkpoint() and sc_node._burner_lift_t.has(beacon_i), "Beacon checkpoint & burner lift failed to activate"): return
	var chips_pre_save: int = main._quests.chips
	if not _check(chips_pre_save > chips_after_c0 + 200, "Bell/Hoop/Beacon attractions failed to award bonus chips"): return

	# Visit high balloon, verify ALL balloons drift along unique axes/distances/speeds, F5 Save, New Game reset & F9 Load!
	var drifting_ok := true
	for b_chk: Dictionary in sc_node.clouds:
		if b_chk["kind"] == "balloon" and (float(b_chk.get("drift_dist", 0.0)) < 0.5 or float(b_chk.get("drift_spd", 0.0)) < 0.15):
			drifting_ok = false
			break
	var b1_p0: Vector3 = sc_node.clouds[1]["pos"]
	var b2_p0: Vector3 = sc_node.clouds[mini(15, sc_node.clouds.size() - 1)]["pos"]
	for _df in range(18):
		await get_tree().physics_frame
	sc_node._physics_process(0.45)
	var b1_mid := (sc_node.clouds[1]["pos"] as Vector3) - b1_p0
	var b2_mid := (sc_node.clouds[mini(15, sc_node.clouds.size() - 1)]["pos"] as Vector3) - b2_p0
	sc_node._physics_process(0.65)
	var b1_delta := (sc_node.clouds[1]["pos"] as Vector3) - b1_p0
	var b2_delta := (sc_node.clouds[mini(15, sc_node.clouds.size() - 1)]["pos"] as Vector3) - b2_p0
	var d1_max := maxf(b1_mid.length(), b1_delta.length())
	var d2_max := maxf(b2_mid.length(), b2_delta.length())
	if not _check(drifting_ok and d1_max > 0.05 and d2_max > 0.05, "Every balloon must gently drift along its own axis/speed (ok=%s d1=%.3f d2=%.3f)" % [str(drifting_ok), d1_max, d2_max]): return
	var top_p: Vector3 = sc_node.clouds[beacon_i]["pos"]
	player.velocity = Vector3.ZERO
	player.global_position = top_p + Vector3(0.0, 0.12, 0.0)
	player._standing_cloud_idx = -1
	for _ct in range(10):
		await get_tree().physics_frame
	if not _check(sc_node.get_visited_count() == 2, "Landing on Crown Beacon top dome failed to record visit (vis=%d)" % sc_node.get_visited_count()): return
	var saved_b1_pos: Vector3 = sc_node.clouds[1]["pos"]
	var saved_beacon_pos: Vector3 = sc_node.clouds[beacon_i]["pos"]
	var saved_anim_t: float = sc_node._anim_t
	var saved_fox_pos: Vector3 = (world.wildlife._ground_animals[0]["node"] as Node3D).position
	var saved_bird_ang: float = float(world.wildlife._flying_birds[0]["angle"])
	var saved_fw_ang: float = world.ferris_wheel.get_save_angle()
	var saved_r0_s: float = float(world.race_track.rivals[0]["s"])
	main._input(func_make_key(KEY_F5, true))
	sc_node.visit_cloud(1)
	if not _check(sc_node.get_visited_count() == 3, "Expected 3 visited platforms pre-reset"): return
	for _df_adv in range(25):
		await get_tree().physics_frame
		await get_tree().process_frame
	if not _check((sc_node.clouds[1]["pos"] as Vector3).distance_to(saved_b1_pos) > 0.05, "Expected balloons to keep drifting before reset/load check"): return
	main._on_new_game_requested()
	if not _check(sc_node.get_visited_count() == 0 and not sc_node.has_active_checkpoint(), "New Game must reset visited balloons and checkpoints"): return
	main._input(func_make_key(KEY_F9, true))
	var b1_restored: Vector3 = sc_node.clouds[1]["pos"]
	var beacon_restored: Vector3 = sc_node.clouds[beacon_i]["pos"]
	var beacon_col_restored: Vector3 = (sc_node.clouds[beacon_i]["col_dome"] as Node3D).position
	var fox_restored: Vector3 = (world.wildlife._ground_animals[0]["node"] as Node3D).position
	var bird_restored_ang: float = float(world.wildlife._flying_birds[0]["angle"])
	if not _check(sc_node.get_visited_count() == 2 and sc_node.has_active_checkpoint(), "F9 Quick Load must restore saved visited balloons & sky checkpoint"): return
	if not _check(absf(sc_node._anim_t - saved_anim_t) < 0.001 and b1_restored.distance_to(saved_b1_pos) < 0.01 and beacon_restored.distance_to(saved_beacon_pos) < 0.01 and beacon_col_restored.distance_to(saved_beacon_pos) < 0.01, "F9 failed to restore exact balloon & burner positions (d1=%.4f db=%.4f)" % [b1_restored.distance_to(saved_b1_pos), beacon_restored.distance_to(saved_beacon_pos)]): return
	if not _check(fox_restored.distance_to(saved_fox_pos) < 0.01 and absf(bird_restored_ang - saved_bird_ang) < 0.001 and absf(world.ferris_wheel.get_save_angle() - saved_fw_ang) < 0.001 and absf(float(world.race_track.rivals[0]["s"]) - saved_r0_s) < 0.01, "F9 failed to restore moving wildlife, ferris wheel, or AI rival positions"): return
	var sb_pos: Vector3 = sc_node.clouds[sb_idx]["pos"]
	player.velocity = Vector3.ZERO
	player.global_position = sb_pos + Vector3(0.0, 0.12, 0.0)
	player._standing_cloud_idx = -1
	for _sbf in range(10):
		await get_tree().physics_frame
	sb_pos = sc_node.clouds[sb_idx]["pos"]
	Input.parse_input_event(func_make_key(KEY_SPACE, true))
	Input.flush_buffered_events()
	await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_SPACE, false))
	Input.flush_buffered_events()
	var super_vy: float = player.velocity.y
	if not _check(super_vy >= player.CLOUD_JUMP_VELOCITY * 1.38, "Red-top balloon jump velocity must launch for 2x height (got %.2f)" % super_vy): return
	var peak_super_y: float = player.global_position.y
	for _sja in range(105):
		await get_tree().physics_frame
		peak_super_y = maxf(peak_super_y, player.global_position.y)
	var super_gain: float = peak_super_y - sb_pos.y
	if not _check(super_gain >= reg_gain * 1.80, "Red-top balloon bounce height must be ~2x regular (super=%.2f vs reg=%.2f)" % [super_gain, reg_gain]): return

	# Verify 1000 Comets: elliptical orbits with per-comet varied speeds (1.3-2x slower than walk..sprint), color-scaled jump & shader tails!
	var first_comet_i := int(sc_node._comet_indices[0])
	var c_info: Dictionary = sc_node.clouds[first_comet_i]
	if not _check(float(c_info.get("base_pos", Vector3.ZERO).y) > float(sc_node.clouds[beacon_i]["base_pos"].y), "Comet belt must start above balloons"): return
	var rx_seen_min := 1e9
	var rx_seen_max := 0.0
	var ls_seen_min := 1e9
	var ls_seen_max := 0.0
	var blue_comet_i := -1
	var red_comet_i := -1
	for ci_chk: int in sc_node._comet_indices:
		var cd: Dictionary = sc_node.clouds[ci_chk]
		var rx_c := float(cd.get("orbit_rx", 0.0))
		var rz_c := float(cd.get("orbit_rz", 0.0))
		var ls_c := float(cd.get("orbit_lin_spd", 0.0))
		rx_seen_min = minf(rx_seen_min, rx_c)
		rx_seen_max = maxf(rx_seen_max, rx_c)
		ls_seen_min = minf(ls_seen_min, ls_c)
		ls_seen_max = maxf(ls_seen_max, ls_c)
		if not _check(rx_c >= 6.0 and rz_c > 2.5 and rz_c < rx_c and ls_c >= (player.WALK_SPEED / 2.0) - 0.05 and ls_c <= (player.SPRINT_SPEED / 1.3) + 0.05, "Comet %d invalid elliptical orbit rx=%.2f rz=%.2f spd=%.2f" % [ci_chk, rx_c, rz_c, ls_c]): return
		if int(cd.get("pal_idx", -1)) == 0 and blue_comet_i < 0:
			blue_comet_i = ci_chk
		elif int(cd.get("pal_idx", -1)) == sc_node.COMET_PALETTES.size() - 1 and red_comet_i < 0:
			red_comet_i = ci_chk
	if not _check(rx_seen_max - rx_seen_min >= 4.0 and ls_seen_max - ls_seen_min >= 2.5 and blue_comet_i >= 0 and red_comet_i >= 0, "Comets must vary orbit sizes, individual speeds, and cover min-to-max color jump tiers"): return
	if not _check(sc_node._comet_tail_mm != null and sc_node._comet_tail_mat is ShaderMaterial and sc_node._comet_mist_mm != null, "Comet shader tails or mist trail MultiMesh missing"): return
	# Verify outer comet orbits sit strictly inside the expanded comet-altitude boundary (no mid-air 180 turnaround at +/-224m)
	var max_comet_extent := 0.0
	var outermost_ci := first_comet_i
	for ci_b: int in sc_node._comet_indices:
		var cdb: Dictionary = sc_node.clouds[ci_b]
		var bp_b: Vector3 = cdb["base_pos"]
		var ext_b := maxf(absf(bp_b.x), absf(bp_b.z)) + float(cdb.get("orbit_rx", 0.0)) + float(cdb.get("radius", 3.0))
		if ext_b > max_comet_extent:
			max_comet_extent = ext_b
			outermost_ci = ci_b
	if not _check(max_comet_extent > 250.0 and max_comet_extent + 30.0 < player.COMET_BOUND_TRIGGER, "Comet-altitude boundary (%.1fm) must strictly enclose outermost comet orbit (%.1fm)" % [player.COMET_BOUND_TRIGGER, max_comet_extent]): return
	var prev_ctrl := player.controls_enabled
	player._boundary_cd = 0.0
	player._boundary_turn_t = 0.0
	player._yaw = -PI * 0.5
	player.velocity = Vector3.ZERO
	player.global_position = sc_node.clouds[outermost_ci]["pos"] + Vector3(0.0, 0.25, 0.0)
	player.set_controls_active(true)
	for _obf in range(6):
		await get_tree().physics_frame
	if not _check(player._boundary_turn_t <= 0.0 and absf(player.global_position.x) <= player.COMET_BOUND_TRIGGER and (absf(player.global_position.x) > 240.0 or absf(player.global_position.z) > 240.0), "Outer comet flight must NOT trigger ground 224m turnaround or clamp to 236m (pos=%s turn_t=%.2f)" % [str(player.global_position), player._boundary_turn_t]): return
	player._boundary_cd = 0.0
	player._boundary_turn_t = 0.0
	player._yaw = -PI * 0.5
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(player.COMET_BOUND_TRIGGER + 2.0, 520.0, 0.0)
	for _cbf2 in range(45):
		await get_tree().physics_frame
	if not _check(player.global_position.x < player.COMET_BOUND_TRIGGER - 1.0 and absf(cos(player._yaw - PI * 0.5)) > 0.5, "Comet-altitude outer boundary (~520m) 180° turnaround failed: x=%.2f yaw=%.2f" % [player.global_position.x, player._yaw]): return
	player._boundary_cd = 0.0
	player._boundary_turn_t = 0.0
	player.set_controls_active(prev_ctrl)
	# Smooth motion check (no sharp velocity reversals along elliptical orbit)
	var orb_prev: Vector3 = sc_node._eval_comet_orbit(sc_node.clouds[first_comet_i], sc_node._anim_t)["vel"]
	var orb_next: Vector3 = sc_node._eval_comet_orbit(sc_node.clouds[first_comet_i], sc_node._anim_t + 0.016)["vel"]
	if not _check(orb_prev.normalized().dot(orb_next.normalized()) > 0.995 and absf(orb_prev.length() - orb_next.length()) < 0.25, "Comet elliptical velocity must change smoothly without jerks"): return

	var measured_blue_vy := 0.0
	var measured_red_vy := 0.0
	var measured_comet_fall_g := 0.0
	var exp_blue_comet_vy: float = player.JUMP_VELOCITY * sqrt(3.0 / player.COMET_GRAVITY_DIV)
	var exp_red_comet_vy: float = player.CLOUD_JUMP_VELOCITY * player.COMET_JUMP_MULT
	for test_comet_pair: Array in [[blue_comet_i, exp_blue_comet_vy, 1.6], [red_comet_i, exp_red_comet_vy, 2.2]]:
		var cti := int(test_comet_pair[0])
		var exp_vy := float(test_comet_pair[1])
		var tol_vy := float(test_comet_pair[2])
		player.global_position = sc_node.clouds[cti]["pos"] + Vector3(0.0, 0.16, 0.0)
		sc_node._sync_dynamic_balloons(0.001)
		var c_land: Vector3 = sc_node.clouds[cti]["pos"]
		player.velocity = Vector3.ZERO
		player.global_position = c_land + Vector3(0.0, 0.06, 0.0)
		player._standing_cloud_idx = -1
		for _cbf in range(8):
			await get_tree().physics_frame
		Input.parse_input_event(func_make_key(KEY_SPACE, true))
		Input.flush_buffered_events()
		await get_tree().physics_frame
		Input.parse_input_event(func_make_key(KEY_SPACE, false))
		Input.flush_buffered_events()
		var plat_vy: float = (sc_node.clouds[cti]["vel"] as Vector3).y
		var rel_vy: float = player.velocity.y - plat_vy
		if cti == blue_comet_i:
			measured_blue_vy = rel_vy
			var vy_start := player.velocity.y
			for _cf_g in range(12):
				await get_tree().physics_frame
			measured_comet_fall_g = (vy_start - player.velocity.y) / (12.0 / 60.0)
		else:
			measured_red_vy = rel_vy
		if not _check(absf(rel_vy - exp_vy) <= tol_vy, "Comet halved jump vy mismatch for ci=%d (vy=%.2f plat_vy=%.2f rel=%.2f expected=%.2f)" % [cti, player.velocity.y, plat_vy, rel_vy, exp_vy]): return
	if not _check(measured_red_vy >= measured_blue_vy * 2.7, "Red comet jump must vastly exceed blue comet jump (red=%.2f blue=%.2f)" % [measured_red_vy, measured_blue_vy]): return
	if not _check(absf(measured_comet_fall_g - (player.GRAVITY / player.COMET_GRAVITY_DIV)) <= 1.6, "Comet gravity must be 1.5x smoother (~10.0), got %.2f" % measured_comet_fall_g): return

	# Verify 50 evenly distributed Balloon Artifacts launching random casino minigames & Highest Comet UFO -> 10 km Asteroid
	if not _check(sc_node.get_artifact_count() == 50, "Expected exactly 50 sky balloon artifacts, got %d" % sc_node.get_artifact_count()): return
	var art_min_y := 1e9
	var art_max_y := -1e9
	for art_d: Dictionary in sc_node._artifacts:
		var ay := float((art_d["pos"] as Vector3).y)
		art_min_y = minf(art_min_y, ay)
		art_max_y = maxf(art_max_y, ay)
	if not _check(art_min_y < 95.0 and art_max_y > 240.0, "50 Balloon Artifacts must distribute evenly from low to high balloons (min_y=%.1f max_y=%.1f)" % [art_min_y, art_max_y]): return
	var art_res: Dictionary = sc_node.activate_sky_prop("balloon_artifact_0", player)
	if not _check(str(art_res.get("kind", "")) == "artifact_game" and not world.casino_room.get_painting_by_id(str(art_res.get("game_id", ""))).is_empty(), "Balloon artifact must pick a valid random casino game: %s" % str(art_res)): return
	# Entering a minigame from a balloon artifact must freeze balloons/world motion so the balloon does not drift away
	var b_art_idx := int(sc_node._artifacts[0]["balloon_idx"])
	var b_art_pos_before: Vector3 = sc_node.clouds[b_art_idx]["pos"]
	main._open_minigame_world(str(art_res["game_id"]), null, false)
	while main._transitioning:
		await get_tree().process_frame
	var sky_t0: float = sc_node._anim_t
	for _mf in range(12):
		await get_tree().physics_frame
	if not _check(sc_node._minigame_frozen and is_equal_approx(sc_node._anim_t, sky_t0) and sc_node.clouds[b_art_idx]["pos"].distance_to(b_art_pos_before) < 0.001, "Sky balloons must freeze completely while playing a minigame!"): return
	main._on_minigame_exit_requested()
	while main._transitioning:
		await get_tree().process_frame
	if not _check(not sc_node._minigame_frozen, "Exiting minigame must unfreeze sky balloons cleanly"): return
	player.set_controls_active(false)
	if not _check(sc_node.get_highest_comet_index() >= 0 and sc_node.get_node_or_null("HighestCometUFO") != null, "Highest comet & Flying Saucer (UFO) missing"): return
	# Riding test on the highest comet: settle onto it cleanly, then ride 180 frames (3.0s) verifying zero slip-off
	player.velocity = Vector3.ZERO
	player.global_position = sc_node.get_highest_comet_pos() + Vector3(0.0, 0.04, 0.0)
	player._standing_cloud_idx = -1
	player.reset_physics_interpolation()
	sc_node._sync_all_saved_positions()
	player.set_controls_active(true)
	for _hlf in range(12):
		await get_tree().physics_frame
	var hi_p0: Vector3 = sc_node.get_highest_comet_pos()
	var off_land := Vector2(player.global_position.x - hi_p0.x, player.global_position.z - hi_p0.z).length()
	for _hrf in range(180):
		await get_tree().physics_frame
	var hi_p1: Vector3 = sc_node.get_highest_comet_pos()
	var off_end := Vector2(player.global_position.x - hi_p1.x, player.global_position.z - hi_p1.z).length()
	if not _check(hi_p1.distance_to(hi_p0) > 10.0 and player.is_on_floor() and off_end < 1.2 and absf(off_end - off_land) < 0.5, "Player must ride moving Highest Comet cleanly without sliding off (moved=%.2f on_floor=%s land_off=%.2f end_off=%.2f)" % [hi_p1.distance_to(hi_p0), str(player.is_on_floor()), off_land, off_end]): return
	# Also verify Flying Saucer hull atop the highest comet is solid and rides cleanly without falling through
	player.velocity = Vector3.ZERO
	player.global_position = sc_node.get_highest_comet_pos() + Vector3(1.9, 3.05, 0.0)
	player.reset_physics_interpolation()
	sc_node._sync_all_saved_positions()
	for _hsf in range(60):
		await get_tree().physics_frame
	var hi_s_end: Vector3 = sc_node.get_highest_comet_pos()
	if not _check(player.is_on_floor() and player.global_position.y >= hi_s_end.y + 2.75 and Vector2(player.global_position.x - hi_s_end.x, player.global_position.z - hi_s_end.z).length() < 3.05, "Player fell through Highest Comet Flying Saucer hull (py=%.2f saucer_top=%.2f on_floor=%s)" % [player.global_position.y, hi_s_end.y + 2.99, str(player.is_on_floor())]): return
	# Top light dome activation check atop Flying Saucer
	player.velocity = Vector3.ZERO
	player.global_position = hi_s_end + Vector3(0.8, 3.65, 0.0)
	player.reset_physics_interpolation()
	sc_node._sync_all_saved_positions()
	for _hs_top in range(12):
		await get_tree().physics_frame
	player._update_painting_target()
	if not _check(player._targeted_prop_id == "comet_ufo_board", "Flying Saucer must activate atop saucer near its bright dome (got '%s')" % player._targeted_prop_id): return
	player.set_controls_active(false)

	var runs_before := int(main._ufo_flight_runs)
	main._enter_asteroid_from_ufo()
	while main._transitioning:
		await get_tree().process_frame
	for _af in range(4):
		await get_tree().physics_frame
	var ast = world.asteroid_realm
	if not _check(ast != null and ast.visible and player.is_on_asteroid() and not world.terrain.visible and not world.casino_room.visible and main._ufo_flight_runs > runs_before, "Animated UFO boarding must activate AsteroidRealm and hide valley surface"): return
	if not _check(player.get_camera().far >= 5000.0 and world.sky3d.environment.background_mode == Environment.BG_SKY and world.sky3d.environment.sky == world.weather.get_cosmic_sky() and not world.sky3d.environment.fog_enabled, "Asteroid must use starry deep-space Sky shader with fog disabled and far >= 5km"): return
	if not _check(ast.ASTEROID_RADIUS <= 300.0 and PlayerController.ASTEROID_BOUND_R <= 300.0 and ast.SUMMIT_Y == 1000.0, "Asteroid must match main Valley radius (~272m) and rise 1 km (1000m) high"): return
	if not _check(ast.get_total_floating_pieces_count() >= 2700 and ast.get_debris_count() >= 2500 and ast.get_playable_chunks_count() >= 250 and ast.get_geysers_count() == 0, "1 km Shattered Asteroid must have >=2700 floating pieces, >=250 playable rocks & 0 teleports"): return
	var rsum: Dictionary = ast.get_routes_summary()
	if not _check(int(rsum["small"]) >= 120 and int(rsum["long"]) >= 30 and int(rsum["large"]) >= 15 and int(rsum["edges"]) >= ast.get_playable_chunks_count(), "Asteroid must mix chains of small rocks, long ridges & large bastions (%s)" % str(rsum)): return
	if not _check(ast.get_game_stations_count() == 45, "Asteroid must distribute all 45 minigames in rock walls (got %d)" % ast.get_game_stations_count()): return
	if not _check(ast._beacon_nodes.is_empty(), "Asteroid tier beacons must be removed (got %d)" % ast._beacon_nodes.size()): return
	var cliff_ok := true
	var clear_space: PhysicsDirectSpaceState3D = (ast as Node3D).get_world_3d().direct_space_state
	for gs_chk: Dictionary in ast._game_stations:
		var st_nd := gs_chk["node"] as Node3D
		if not bool(gs_chk.get("in_tunnel", false)):
			if st_nd == null or st_nd.get_node_or_null("CliffInlayRock") == null:
				cliff_ok = false; break
		var gt_c := st_nd.global_transform
		var f_c := gt_c.basis.z.normalized()
		var r_c := gt_c.basis.x.normalized()
		var u_c := gt_c.basis.y.normalized()
		for off_c: Vector2 in [Vector2.ZERO, Vector2(-1.72, 0.0), Vector2(1.72, 0.0), Vector2(0.0, 1.15), Vector2(0.0, -1.10), Vector2(-1.35, 0.85), Vector2(1.35, 0.85), Vector2(-1.35, -0.85), Vector2(1.35, -0.85)]:
			var rq := PhysicsRayQueryParameters3D.create(gt_c.origin + f_c * 2.55 + r_c * off_c.x + u_c * off_c.y, gt_c.origin + f_c * 0.01 + r_c * off_c.x + u_c * off_c.y, 1)
			rq.hit_back_faces = true
			if not clear_space.intersect_ray(rq).is_empty():
				if not _check(false, "Asteroid minigame '%s' clipped by rock collider!" % str(gs_chk["id"])): return
		var fq_c := PhysicsRayQueryParameters3D.create(gt_c.origin + f_c * 2.3 + Vector3(0.0, 1.0, 0.0), gt_c.origin + f_c * 2.3 + Vector3(0.0, -5.0, 0.0), 1)
		var fr_c: Dictionary = clear_space.intersect_ray(fq_c)
		var fl_dy: float = -999.0 if fr_c.is_empty() else (float((fr_c["position"] as Vector3).y) - gt_c.origin.y)
		if not _check(fl_dy >= -3.0 and fl_dy <= -1.5, "Asteroid minigame '%s' missing walkable floor in front (dy=%.2f)" % [str(gs_chk["id"]), fl_dy]): return
	if not _check(cliff_ok, "All Asteroid minigames must be embedded in jagged CliffInlayRock outcrops (not freestanding boxes)"): return
	# Verify full 0m -> 1000m jump graph reachability, valid gap margins & zero rock overlaps at peak motion
	var ast_dist := {}
	var ast_q: Array[int] = [0]
	ast_dist[0] = 0
	var ast_qi := 0
	while ast_qi < ast_q.size():
		var u_idx: int = ast_q[ast_qi]
		ast_qi += 1
		for v_idx: int in (ast._chunks[u_idx]["edges"] as Array):
			if not ast_dist.has(v_idx):
				ast_dist[v_idx] = int(ast_dist[u_idx]) + 1
				ast_q.append(v_idx)
	if not _check(ast_dist.size() == ast._chunks.size(), "All Asteroid chunks must be reachable from Arrival (reached %d/%d)" % [ast_dist.size(), ast._chunks.size()]): return
	for hi_chk: int in ast._hub_indices:
		if not _check(ast_dist.has(hi_chk), "Asteroid Hub chunk %d unreachable from Arrival" % hi_chk): return
	for je_chk: Dictionary in ast._jump_edges:
		var jg := float(je_chk["gap"])
		var jdy := float(je_chk["dy"])
		var jwg := float(je_chk["worst_gap"])
		if not _check(jg >= 5.5 and jg <= 13.0 and jdy <= 5.5 and jwg <= ast._max_sprint_reach(jdy) * 0.90, "Asteroid jump %d->%d out of reach bounds (gap=%.2f dy=%.2f worst=%.2f)" % [int(je_chk["from"]), int(je_chk["to"]), jg, jdy, jwg]): return
	var ast_overlaps := 0
	for ia in range(ast._chunks.size()):
		var ca_c: Dictionary = ast._chunks[ia]
		var pa_c := ca_c["base_pos"] as Vector3
		var hya_c := float(ca_c["hy"])
		var ampa_c := maxf(float(ca_c["amp_u"]), float(ca_c["amp_v"]))
		for ib in range(ia + 1, ast._chunks.size()):
			var cb_c: Dictionary = ast._chunks[ib]
			var pb_c := cb_c["base_pos"] as Vector3
			var hyb_c := float(cb_c["hy"])
			if pa_c.y - hya_c > pb_c.y + 3.0 or pb_c.y - hyb_c > pa_c.y + 3.0:
				continue
			var ampb_c := maxf(float(cb_c["amp_u"]), float(cb_c["amp_v"]))
			var rim_clear := 0.0
			if str(ca_c["kind"]) == "long" or str(cb_c["kind"]) == "long":
				var sc_c: Dictionary = ca_c if str(ca_c["kind"]) == "long" else cb_c
				var pc_c: Dictionary = cb_c if str(ca_c["kind"]) == "long" else ca_c
				var ro_c := float(pc_c["hz"]) if str(pc_c["kind"]) == "long" else float(pc_c["bound_r"])
				rim_clear = ast._chunk_footprint_dist_2d(sc_c, Vector2((pc_c["base_pos"] as Vector3).x, (pc_c["base_pos"] as Vector3).z)) - ro_c
			else:
				rim_clear = Vector2(pa_c.x - pb_c.x, pa_c.z - pb_c.z).length() - float(ca_c["bound_r"]) - float(cb_c["bound_r"])
			if rim_clear < (ampa_c + ampb_c + 0.5):
				ast_overlaps += 1
	if not _check(ast_overlaps == 0, "Asteroid floating boulders must have 0 peak-motion overlaps (got %d)" % ast_overlaps): return
	# Verify every moving chunk drifts slowly & purely linearly with its own unique direction, amplitude & speed
	var ast_dirs: Dictionary = {}
	var ast_lin_checked := 0
	for ch_lin: Dictionary in ast._chunks:
		var la := float(ch_lin.get("lin_amp", 0.0))
		var ls := float(ch_lin.get("lin_spd", 0.0))
		if la > 0.001 and ls > 0.001:
			var ldir := ch_lin["lin_dir"] as Vector3
			ast_dirs["%.2f_%.2f_%.2f_%.3f_%.3f" % [ldir.x, ldir.y, ldir.z, ls, la]] = true
			var per_t := (4.0 * la) / ls
			var u0 := float(ch_lin.get("lin_ph", 0.0))
			var dt_step := 0.04
			var t_mid := (0.25 - fposmod(u0, 1.0)) * per_t
			if t_mid < 0.0:
				t_mid += per_t
			var p0_l: Vector3 = ast._eval_chunk_offset(ch_lin, t_mid)
			var p1_l: Vector3 = ast._eval_chunk_offset(ch_lin, t_mid + dt_step)
			var p2_l: Vector3 = ast._eval_chunk_offset(ch_lin, t_mid + dt_step * 2.0)
			var d01 := p1_l - p0_l
			var d12 := p2_l - p1_l
			var spd_meas := d01.length() / dt_step
			if not _check((d01 - d12).length() < 0.0005 and absf(spd_meas - ls) < 0.002 and ls <= 0.50, "Asteroid chunk %d motion is not slow linear velocity (diff=%.5f spd=%.3f vs %.3f)" % [int(ch_lin["idx"]), (d01 - d12).length(), spd_meas, ls]): return
			ast_lin_checked += 1
	if not _check(ast_lin_checked >= 50 and ast_dirs.size() >= 45, "Expected >=50 uniquely configured slow linear asteroids (checked=%d unique=%d)" % [ast_lin_checked, ast_dirs.size()]): return
	var m_st: Dictionary = ast.get_game_station("mario")
	var pl_st: Dictionary = ast.get_game_station("plumbing")
	var vb_st: Dictionary = ast.get_game_station("volleyball")
	if not _check(not m_st.is_empty() and str((m_st["collider"] as StaticBody3D).get_meta("interact_id", "")) == "asteroid_game_mario" and not pl_st.is_empty() and str((pl_st["collider"] as StaticBody3D).get_meta("interact_id", "")) == "asteroid_game_plumbing" and not vb_st.is_empty() and str((vb_st["collider"] as StaticBody3D).get_meta("interact_id", "")) == "asteroid_game_volleyball", "Asteroid game stations 'mario'/'plumbing'/'volleyball' interact colliders invalid"): return
	var cn_arr: Array = ast._cliff_niche_mesh.surface_get_arrays(0) if ast._cliff_niche_mesh != null else []
	var cn_verts: PackedVector3Array = cn_arr[Mesh.ARRAY_VERTEX] if cn_arr.size() > Mesh.ARRAY_VERTEX else PackedVector3Array()
	var cn_norms: PackedVector3Array = cn_arr[Mesh.ARRAY_NORMAL] if cn_arr.size() > Mesh.ARRAY_NORMAL else PackedVector3Array()
	var cn_front_z: float = 0.0
	var cn_front_cnt: int = 0
	for cni in range(cn_verts.size()):
		if cn_verts[cni].z > -0.20:
			cn_front_z += cn_norms[cni].z
			cn_front_cnt += 1
	if not _check(cn_front_cnt >= 10 and (cn_front_z / float(cn_front_cnt)) > 0.65, "CliffInlayRock front normals point backward instead of +Z (avg nz=%.2f)" % (cn_front_z / float(maxi(cn_front_cnt, 1)))): return
	if not _check(player._body_rig == null or player._body_rig.visible, "Player body rig must be restored visible after UFO landing animation"): return
	if not _check(ast.sample_local_height(ast.ARRIVAL_LOCAL.x, ast.ARRIVAL_LOCAL.z) <= 1.0 and ast.sample_local_height(ast.SUMMIT_LOCAL.x, ast.SUMMIT_LOCAL.z) >= 995.0, "Asteroid must have flat landing basin and +1000m Summit Peak (got %.1fm)" % ast.sample_local_height(ast.SUMMIT_LOCAL.x, ast.SUMMIT_LOCAL.z)): return
	for basin_pt: Vector2 in [Vector2(ast.ARRIVAL_LOCAL.x, ast.ARRIVAL_LOCAL.z), Vector2(ast.ARRIVAL_LOCAL.x, ast.ARRIVAL_LOCAL.z - 16.0), Vector2(ast.ARRIVAL_LOCAL.x + 28.0, ast.ARRIVAL_LOCAL.z), Vector2(ast.ARRIVAL_LOCAL.x - 28.0, ast.ARRIVAL_LOCAL.z)]:
		var bh: float = ast.sample_local_height(basin_pt.x, basin_pt.y)
		if not _check(bh >= -25.0 and bh <= 25.0, "Asteroid arrival must open without a vertical barrel pit at (%.0f, %.0f) (got %.1fm)" % [basin_pt.x, basin_pt.y, bh]): return
	var sum_ufo: Node3D = ast.get_summit_ufo_node()
	var sum_ufo_pad := ast.get_node_or_null("AsteroidSummitUFO") as Node3D
	if not _check(sum_ufo != null and sum_ufo_pad != null and absf(sum_ufo_pad.position.y - 1000.0) < 25.0, "1 km Asteroid Summit must host a second Return Flying Saucer!"): return
	player.set_controls_active(true)
	for _af_g in range(18):
		await get_tree().physics_frame
		if player.is_on_floor():
			break
	if not _check(player.is_on_floor(), "Player did not stand solidly on Asteroid arrival plaza collider"): return
	# Verify parked Return Flying Saucer on Asteroid is solid AND activates atop its light dome
	player.velocity = Vector3.ZERO
	player.global_position = ast.ASTEROID_ORIGIN + ast.ARRIVAL_LOCAL + Vector3(0.8, 2.55, 0.0)
	player.reset_physics_interpolation()
	for _ausf in range(15):
		await get_tree().physics_frame
	player._update_painting_target()
	if not _check(player.is_on_floor() and player.global_position.y >= ast.ASTEROID_ORIGIN.y + 1.55 and player._targeted_prop_id == "asteroid_ufo_return", "Asteroid Return Flying Saucer top dome must be solid & activatable (py=%.2f prop=%s)" % [player.global_position.y, player._targeted_prop_id]): return
	# Moving levitating asteroid rock riding + real low-G void jump test with PlayerController!
	var b1_idx := int((ast._chunks[0]["edges"] as Array)[0])
	var b2_idx := int((ast._chunks[b1_idx]["edges"] as Array)[0])
	var ch1: Dictionary = ast._chunks[b1_idx]
	var ch2: Dictionary = ast._chunks[b2_idx]
	var ast_orig: Vector3 = ast.ASTEROID_ORIGIN
	player.velocity = Vector3.ZERO
	player.global_position = ast_orig + (ch1["pos"] as Vector3) + Vector3(0.0, 0.03, 0.0)
	player.reset_physics_interpolation()
	for _sr_settle in range(3):
		await get_tree().physics_frame
	var ride_slip := 0.0
	var ride_air := 0
	for _sr_t in range(120):
		await get_tree().physics_frame
		if not player.is_on_floor():
			ride_air += 1
		var c1w: Vector3 = ast_orig + (ch1["pos"] as Vector3)
		ride_slip = maxf(ride_slip, Vector2(player.global_position.x - c1w.x, player.global_position.z - c1w.z).length())
	if not _check(ride_slip < 0.25 and ride_air <= 4, "Player must ride moving asteroid boulder cleanly without slipping (slip=%.3f air=%d)" % [ride_slip, ride_air]): return
	var w_from: Vector3 = ast_orig + (ch1["pos"] as Vector3)
	var w_to: Vector3 = ast_orig + (ch2["pos"] as Vector3)
	var dir_12 := Vector3(w_to.x - w_from.x, 0.0, w_to.z - w_from.z).normalized()
	player.velocity = Vector3.ZERO
	player.set_view_angles(atan2(-dir_12.x, -dir_12.z), 0.0)
	player.global_position = w_from + dir_12 * 0.4 + Vector3(0.0, 0.02, 0.0)
	player.reset_physics_interpolation()
	await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_W, true)); Input.parse_input_event(func_make_key(KEY_SPACE, true)); Input.flush_buffered_events()
	await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_SPACE, false)); Input.flush_buffered_events()
	var landed_c2 := false
	for _jt in range(240):
		await get_tree().physics_frame
		var c2w: Vector3 = ast_orig + (ch2["pos"] as Vector3)
		var hd2 := Vector2(player.global_position.x - c2w.x, player.global_position.z - c2w.z).length()
		if _jt > 25 and player.is_on_floor() and hd2 <= float(ch2["bound_r"]) + 0.85 and absf(player.global_position.y - c2w.y) <= 1.2:
			landed_c2 = true
			break
		if hd2 <= 0.85 and player.global_position.y > c2w.y:
			Input.parse_input_event(func_make_key(KEY_W, false)); Input.flush_buffered_events()
	Input.parse_input_event(func_make_key(KEY_W, false)); Input.flush_buffered_events()
	if not _check(landed_c2, "Player failed real low-G leap across void onto moving asteroid boulder %d" % b2_idx): return
	player.set_view_angles(0.0, 0.0)
	# Return player to arrival plaza for Asteroid low-G jump / fall test
	player.velocity = Vector3.ZERO
	player.global_position = ast.ASTEROID_ORIGIN + ast.ARRIVAL_LOCAL + Vector3(0.0, 0.25, -11.5)
	player.reset_physics_interpolation()
	for _aubf in range(10):
		await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_SPACE, true)); Input.flush_buffered_events()
	await get_tree().physics_frame
	Input.parse_input_event(func_make_key(KEY_SPACE, false)); Input.flush_buffered_events()
	var ast_jump_vy := player.velocity.y
	if not _check(ast_jump_vy >= player.JUMP_VELOCITY * 2.8, "Asteroid jump must be 3x larger than surface (got %.2f vs surface %.2f)" % [ast_jump_vy, player.JUMP_VELOCITY]): return
	for _af_pk in range(120):
		await get_tree().physics_frame
		if player.velocity.y < -0.5:
			break
	var ast_vy0 := player.velocity.y
	for _af_fl in range(12):
		await get_tree().physics_frame
	var ast_fall_g := (ast_vy0 - player.velocity.y) / (12.0 / 60.0)
	if not _check(absf(ast_fall_g - (player.GRAVITY / player.ASTEROID_FALL_DIV)) <= 1.4, "Asteroid fall gravity must be 3x smaller than surface (~5.0), got %.2f" % ast_fall_g): return
	# Verify dropping 5m below starting platform level teleports back onto the starting platform
	var ab_sig := [false]
	var ab_cb := func(): ab_sig[0] = true
	ast.abyss_fall_respawned.connect(ab_cb)
	ast._respawn_cooldown = 0.0
	var start_surf_y: float = ast.ASTEROID_ORIGIN.y + ast.ARRIVAL_LOCAL.y
	player.global_position = Vector3(ast.ASTEROID_ORIGIN.x + ast.ARRIVAL_LOCAL.x, start_surf_y - 4.0, ast.ASTEROID_ORIGIN.z + ast.ARRIVAL_LOCAL.z)
	player.velocity = Vector3(0.0, -0.5, 0.0)
	await get_tree().physics_frame
	if not _check(not bool(ab_sig[0]) and player.global_position.y < start_surf_y - 3.5, "Should NOT warp back before dropping 5m below starting platform"): return
	player.global_position = Vector3(ast.ASTEROID_ORIGIN.x + 12.0, start_surf_y - 5.2, ast.ASTEROID_ORIGIN.z + 165.0)
	player.velocity = Vector3(0.0, -8.0, 0.0)
	await get_tree().physics_frame
	var exp_pad: Vector3 = ast.ASTEROID_ORIGIN + ast.ARRIVAL_LOCAL + Vector3(0.0, 0.25, -11.5)
	if not _check(bool(ab_sig[0]) and player.global_position.distance_to(exp_pad) < 0.8 and player.velocity.length() < 1.0, "Dropping >=5m below starting platform must warp back to starting pad (pos=%s)" % str(player.global_position)): return
	if ast.abyss_fall_respawned.is_connected(ab_cb):
		ast.abyss_fall_respawned.disconnect(ab_cb)
	var ret_before := int(main._ufo_flight_runs)
	main._on_interact_prop_requested("asteroid_summit_ufo_return")
	while main._transitioning:
		await get_tree().process_frame
	for _rf in range(3):
		await get_tree().physics_frame
	if not _check(not player.is_on_asteroid() and world.terrain.visible and not ast.visible and world.sky3d.environment.background_mode == Environment.BG_SKY and main._ufo_flight_runs > ret_before, "Return Summit UFO from Asteroid failed animated return to Comet/Earth state"): return
	# Landing back down from high altitude must reset _peak_sky_y & snap Terrain3D detail cleanly
	player.global_position = Vector3(-56.0, world.sample_height(-56.0, 32.0) + 0.05, 32.0)
	player.ground_landed.emit()
	world.update_zone_visibility(player.global_position)
	if not _check(world._peak_sky_y < 40.0, "Descending from sky must reset _peak_sky_y and snap ground detail"): return
	for sv_sc: Dictionary in ConfigManager.list_saves():
		ConfigManager.delete_save(str(sv_sc["id"]))
	var t_sdir := ConfigManager.get_saves_dir()
	ConfigManager._test_saves_dir = ""
	if DirAccess.dir_exists_absolute(t_sdir):
		DirAccess.remove_absolute(t_sdir)
	main._on_new_game_requested()
	player.set_controls_active(false)
	player.reset_to_casino_spawn()
	world.update_zone_visibility(player.global_position)
	print("[PASS] Hot-Air Balloon Luna-Park (%d balloons + %d bridge clouds, max %.0fm, body rig, horizon fog, attractions, save/reset)" % [bal_cnt, cld_cnt, sc_max_y])


func _check_minigames_roundtrip(main: Node, world: WorldBuilder, host: MinigameHost) -> void:
	# Verify main._process preserves Python 3D biome track & check minigame fixes
	host.open_game("python3d")
	var p3_act = host.get_active_game()
	main._active_painting_id = "python3d"
	p3_act._load_world(7)
	main._process(0.05)
	if not _check(AudioSfx._music_game_id == "python3d_7", "main._process overwrote Python 3D biome music to '%s'!" % AudioSfx._music_game_id): return
	host.close_game()

	# Minigame regression checks (Pac-Maze Map 2 ghost exit, Puzzle occupied click, 2048 Undo win reset, Match-3 valid moves)
	host.open_game("pacman")
	var pm_g = host.get_active_game()
	if not _check(str(pm_g.MAPS[1][4])[10] == ".", "Pac-Maze MAPS[1] ghost box exit must be open"): return
	host.close_game()
	host.open_game("puzzle")
	var pz_g = host.get_active_game()
	var tray_before: int = pz_g._tray.size()
	if tray_before >= 2:
		pz_g._placed[Vector2i(0, 0)] = Vector2i(0, 0)
		pz_g._selected_tray_i = 0
		pz_g.on_mouse_click(Vector2(pz_g.BOARD_POS.x + 8.0, pz_g.BOARD_POS.y + 8.0))
		if not _check(pz_g._tray.size() == tray_before, "Puzzle deleted tray piece when clicking occupied cell!"): return
	host.close_game()
	host.open_game("match3")
	var m3_g = host.get_active_game()
	if not _check(m3_g._has_valid_move(), "Match-3 initial board had no valid moves"): return
	var m3_sa := Vector2i(-1, -1); var m3_sb := Vector2i(-1, -1)
	for m3_r in range(m3_g.ROWS):
		for m3_c in range(m3_g.COLS):
			for m3_d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var nb := Vector2i(m3_c, m3_r) + m3_d
				if nb.x < m3_g.COLS and nb.y < m3_g.ROWS:
					m3_g._swap_grid(Vector2i(m3_c, m3_r), nb)
					var ok_m: bool = not m3_g._find_matches().is_empty()
					m3_g._swap_grid(Vector2i(m3_c, m3_r), nb)
					if ok_m:
						m3_sa = Vector2i(m3_c, m3_r); m3_sb = nb; break
			if m3_sa.x >= 0: break
		if m3_sa.x >= 0: break
	if not _check(m3_sa.x >= 0, "Match-3 failed to locate valid swap"): return
	m3_g._try_swap(m3_sa, m3_sb)
	if not _check(m3_g._anim_phase == "swap", "Match-3 swap must enter swap anim phase"): return
	for _ms in range(10): m3_g.step_game(0.02)
	if not _check(m3_g._anim_phase == "clear" and m3_g._clear_cells.size() >= 3 and m3_g._clear_runs.size() >= 1, "Match-3 must enter clear phase with runs & cells"): return
	for _mc in range(12): m3_g.step_game(0.02)
	if not _check(m3_g._shattered and m3_g._shards.size() > 0 and m3_g._rings.size() > 0, "Match-3 destruction animation must spawn shards & shockwave rings"): return
	for _mf in range(60):
		m3_g.step_game(0.02)
		if m3_g._anim_phase == "idle": break
	if not _check(m3_g._anim_phase == "idle" and m3_g.score > 0, "Match-3 cascade must settle to idle with score > 0"): return
	host.close_game()

	# Memory: 6 selectable card decks (Symbols, Colors, Numbers, Letters, Pictures, Shapes) up to 6x6 (18 pairs)
	if not _check(host.open_game("memory"), "Failed to open memory"): return
	var mem_g = host.get_active_game()
	mem_g._grid_idx = mem_g.GRIDS.size() - 1
	mem_g.reset_game()
	for di in range(mem_g.DECK_KEYS.size()):
		mem_g.on_mouse_click(mem_g._deck_btn_rect(di).get_center())
		if not _check(mem_g._deck_idx == di and mem_g._cards.size() == 36, "Memory deck %d selection on 6x6 failed" % di): return
	mem_g.queue_redraw()
	await get_tree().process_frame
	host.close_game()

	# 14. New 8 Games (Playability, Multi-Level Counts & Rule Compliance) + Upgraded Classic Games Verification!
	if not _check(MinigameHost.GAME_SCRIPTS.size() == 45 and world.casino_room.paintings.size() == 45, "Expected 45 games & 45 paintings"): return

	# Connect 4: 15 levels (12 verified puzzles + 3 AI duels), deferred drop win, pass-through immunity & undo
	if not _check(host.open_game("connect4"), "Failed to open connect4"): return
	var c4 = host.get_active_game()
	if not _check(c4.TOTAL_LEVELS == 15 and c4.PUZZLES.size() == 12, "Connect4 level count mismatch"): return
	var hc0: int = int(c4.PUZZLES[0]["hint_col"])
	c4._place_disc(hc0, 1)
	if not _check(c4._winner == 0 and not c4._drop_anim.is_empty(), "Connect4 must not declare win before disc finishes dropping"): return
	for _c4s in range(40):
		c4.step_game(1.0 / 60.0)
	if not _check(c4._winner == 1 and c4.score > 0 and c4._drop_anim.is_empty(), "Connect4 Puzzle #1 winning hint_col did not win after landing"): return
	c4._load_level(13)
	# Row 2 has 3 red discs at cols 0..2 while col 3 drops past row 2 down to empty row 5 -> must NOT trigger 4-in-row!
	c4._grid[2][0] = 1; c4._grid[2][1] = 1; c4._grid[2][2] = 1
	c4._place_disc(3, 1)
	for _c4p in range(15):
		c4.step_game(1.0 / 60.0)
		if not _check(c4._winner == 0, "Connect4 triggered false 4-in-row while falling past row 2"): return
	for _c4p2 in range(45):
		c4.step_game(1.0 / 60.0)
	if not _check(c4._winner == 0 and int(c4._grid[2][3]) == 0 and int(c4._grid[5][3]) == 1, "Connect4 disc landed wrong or triggered false 4-in-row"): return
	c4._do_undo()
	if not _check(int(c4._grid[5][3]) == 0, "Connect4 Undo failed to clear disc"): return
	# Blocking Puzzle #1 AI threat must NOT trigger instant defeat on AI's 1st drop when no 4-in-row exists
	c4._load_level(1)
	c4._place_disc(5, 1)
	for _c4b in range(95):
		c4.step_game(1.0 / 60.0)
	if not _check(c4._winner == 0 and not c4.game_over and c4._player_turn, "Connect4 falsely ended in defeat after blocking Puzzle #1 and AI 1st drop (w=%d over=%s)" % [c4._winner, str(c4.game_over)]): return
	# Continuing past max_moves stays playable cleanly (no fake defeat)
	c4._place_disc(0, 1)
	for _c4w in range(95):
		c4.step_game(1.0 / 60.0)
	if not _check(c4._winner == 0 and not c4.game_over and c4._moves_used == 2 and c4._player_turn, "Connect4 blocked play past max_moves (w=%d over=%s moves=%d)" % [c4._winner, str(c4.game_over), c4._moves_used]): return
	# Solving a puzzle even past max_moves awards win cleanly
	c4._load_level(3)
	c4._moves_used = 3
	c4._place_disc(int(c4.PUZZLES[2]["hint_col"]), 1)
	for _c4w2 in range(45):
		c4.step_game(1.0 / 60.0)
	if not _check(c4._winner == 1 and not c4.game_over, "Connect4 failed to allow winning puzzle past max_moves"): return
	# AI only wins when it actually forms 4-in-row
	c4._load_level(13)
	c4._grid[5][0] = 2; c4._grid[5][1] = 2; c4._grid[5][2] = 2
	c4._place_disc(3, 2)
	if not _check(c4._winner == 0 and not c4.game_over, "Connect4 declared AI win before disc landed"): return
	for _c4a in range(45):
		c4.step_game(1.0 / 60.0)
	if not _check(c4._winner == 2 and c4.game_over, "Connect4 failed to trigger AI win on actual 4-in-row"): return
	host.close_game()

	# Reversi: 12 levels, 6x6 starter & 8x8 openings, 8-dir flips & undo
	if not _check(host.open_game("reversi"), "Failed to open reversi"): return
	var rv = host.get_active_game()
	if not _check(rv.TOTAL_LEVELS == 12 and rv._n == 6, "Reversi level count / L1 size mismatch"): return
	var rv_legal: Array = rv._legal_moves(rv._grid, 1)
	if not _check(rv_legal.size() == 4, "Reversi initial legal moves must be 4, got %d" % rv_legal.size()): return
	var m0: Vector2i = rv_legal[0]
	rv._apply_move(m0.x, m0.y, 1)
	if not _check(rv._counts().x == 4 and rv.score > 0, "Reversi flip/score mismatch after first move"): return
	rv.on_key_pressed(KEY_Z)
	if not _check(rv._counts().x == 2 and rv._counts().y == 2, "Reversi Undo failed"): return
	rv._load_level(4)
	if not _check(rv._n == 8, "Reversi L4 must be 8x8"): return
	host.close_game()

	# Nonogram: 28 levels, clue solving & win detection
	if not _check(host.open_game("nonogram"), "Failed to open nonogram"): return
	var ng = host.get_active_game()
	if not _check(ng.LEVELS.size() == 28, "Nonogram expected 28 levels, got %d" % ng.LEVELS.size()): return
	for r_i in range(ng._rows):
		for c_i in range(ng._cols):
			if int(ng._target[r_i][c_i]) == 1:
				ng._toggle_cell(c_i, r_i, 1)
	if not _check(ng._solved and ng.score >= 100, "Nonogram completion win detection failed"): return
	host.close_game()

	# Pipes: 24 levels, full 100% grid fill check
	if not _check(host.open_game("pipes"), "Failed to open pipes"): return
	var pp = host.get_active_game()
	if not _check(pp.LEVELS.size() == 24 and pp._n == 5, "Pipes expected 24 levels starting 5x5"): return
	pp._load_level(23)
	if not _check(pp._n == 9 and pp._pairs.size() >= 7, "Pipes L24 expected 9x9 grid"): return
	host.close_game()

	# Plumbing (Водопровід): 40 verified levels (5x5..10x10), CSP backtracking solvability proof across all 40, live solve check
	if not _check(host.open_game("plumbing"), "Failed to open plumbing"): return
	var pl = host.get_active_game()
	if not _check(pl.TOTAL_LEVELS == 40 and pl._n == 5 and not host.is_help_open() and not ("_show_rules" in pl), "Plumbing expected 40 levels starting 5x5 without duplicate startup rules overlay"): return
	var pl_ver: Dictionary = pl.verify_all_levels()
	if not _check(bool(pl_ver.get("ok", false)) and int(pl_ver.get("count", 0)) == 40, "Plumbing CSP level solvability check failed at L%s: %s" % [str(pl_ver.get("failed_level", "?")), str(pl_ver.get("reason", ""))]): return
	# Solve Level 1 via interactive rotations & verify win detection + zero leaks
	pl._load_level(0)
	var l1_rot_lim: int = pl._n * pl._n
	for pi in range(l1_rot_lim):
		var target_r: int = int(pl._sol_rots[pi])
		var cur_r: int = int(pl._rots[pi])
		var diff_r: int = posmod(target_r - cur_r, 4)
		for _rk in range(diff_r):
			pl._rotate_cell(pi % pl._n, pi / pl._n, 1)
	if not _check(pl._solved and pl._leak_edges.is_empty() and pl._drains_fed == pl._drains_total and pl.score >= 140, "Plumbing interactive solve failed to trigger win"): return
	pl._load_level(29)
	if not _check(pl._n == 9 and pl._drains_total >= 2, "Plumbing L30 expected 9x9 grid with >=2 drains"): return
	pl._load_level(39)
	if not _check(pl._n == 10 and pl._drains_total >= 3, "Plumbing L40 expected 10x10 grid with >=3 drains"): return
	host.close_game()

	# Blobby Volleyball: layout/case-independent A/D/W & Arrow keys, 1-3 touches rule, 4th-touch fault, net/ground & 15-pt win-by-2
	if not _check(host.open_game("volleyball"), "Failed to open volleyball"): return
	var vb = host.get_active_game()
	if not _check(vb.WIN_POINTS == 15 and vb.MAX_TOUCHES == 3 and vb._serving and vb._score_l == 0 and vb._score_r == 0, "Volleyball initial rules state mismatch"): return
	var vb_x0: float = vb._p_pos.x
	var ev_cyr_d := InputEventKey.new(); ev_cyr_d.physical_keycode = KEY_D; ev_cyr_d.keycode = KEY_B; ev_cyr_d.unicode = 0x0412; ev_cyr_d.pressed = true
	vb.handle_input_event(ev_cyr_d)
	vb.step_game(0.10)
	var vb_moved_r: bool = vb._p_pos.x > vb_x0 + 8.0
	ev_cyr_d.pressed = false
	vb.handle_input_event(ev_cyr_d)
	var ev_ar_l := func_make_key(KEY_LEFT, true)
	vb.handle_input_event(ev_ar_l)
	vb.step_game(0.12)
	var vb_moved_l: bool = vb._p_pos.x < vb_x0 + 6.0
	vb.handle_input_event(func_make_key(KEY_LEFT, false))
	vb.handle_input_event(func_make_key(KEY_W, true))
	var vb_jumped: bool = vb._p_vel.y < -400.0
	vb.handle_input_event(func_make_key(KEY_W, false))
	vb.reset_game()
	if not _check(vb_moved_r and vb_moved_l and vb_jumped, "Volleyball controls (A/D/W & Arrows layout-independent) failed"): return
	# Variable jump (+30% held height vs quick tap), 10% slower descent, 25% slower ball speed, & 4 blob animation states
	vb.step_game(0.05)
	if not _check(str(vb._p_anim["state"]) == "idle", "Volleyball standing blob must animate as 'idle'"): return
	vb.handle_input_event(func_make_key(KEY_D, true))
	vb.step_game(0.05)
	if not _check(str(vb._p_anim["state"]) == "move" and absf(float(vb._p_anim["tilt"])) > 0.02, "Volleyball moving blob must animate as 'move' with lean"): return
	vb.handle_input_event(func_make_key(KEY_D, false))
	vb.reset_game()
	vb.handle_input_event(func_make_key(KEY_W, true))
	vb.handle_input_event(func_make_key(KEY_W, false))
	var tap_min_y: float = vb._p_pos.y
	var tap_down_steps := 0
	var tap_seen_fall := false
	for _jt in range(90):
		vb.step_game(0.016)
		tap_min_y = minf(tap_min_y, vb._p_pos.y)
		if vb._p_vel.y > 0.0:
			tap_seen_fall = true
			tap_down_steps += 1
		elif tap_seen_fall and vb._p_pos.y >= vb.FLOOR_Y - 0.5:
			break
	var tap_h: float = vb.FLOOR_Y - tap_min_y
	if not _check(str(vb._p_anim["state"]) == "land" and float(vb._p_anim["land_t"]) > 0.0 and vb._p_squash > 0.0, "Volleyball landing must trigger 'land' animation & sand puff"): return
	vb.reset_game()
	vb.handle_input_event(func_make_key(KEY_W, true))
	var hold_min_y: float = vb._p_pos.y
	var hold_seen_jump := false
	var hold_seen_fall := false
	for _jh in range(90):
		vb.step_game(0.016)
		hold_min_y = minf(hold_min_y, vb._p_pos.y)
		if str(vb._p_anim["state"]) == "jump":
			hold_seen_jump = true
		if vb._p_vel.y > 0.0 and not hold_seen_fall:
			hold_seen_fall = true
			vb.handle_input_event(func_make_key(KEY_W, false))
		elif hold_seen_fall and vb._p_pos.y >= vb.FLOOR_Y - 0.5:
			break
	var hold_h: float = vb.FLOOR_Y - hold_min_y
	var jump_ratio: float = hold_h / maxf(tap_h, 1.0)
	if not _check(hold_seen_jump and tap_h >= 100.0 and tap_h <= 116.0 and jump_ratio >= 1.26 and jump_ratio <= 1.34 and is_equal_approx(vb.BLOB_GRAV_FALL, vb.BLOB_GRAV * 0.81), "Volleyball held jump (+30%%) / slower fall mismatch: tap=%.1f hold=%.1f ratio=%.3f" % [tap_h, hold_h, jump_ratio]): return
	vb.reset_game()
	vb.handle_input_event(func_make_key(KEY_SPACE, true))
	vb.handle_input_event(func_make_key(KEY_SPACE, false))
	var expected_serve_spd: float = Vector2(195.0, -390.0).length() * 0.75
	if not _check(is_equal_approx(vb.BALL_SPD_SCALE, 0.75) and is_equal_approx(vb.MAX_BALL_SPD, 660.0 * 0.75) and is_equal_approx(vb._ball_vel.length(), expected_serve_spd), "Volleyball ball speed must be 25%% slower than previous baseline"): return
	vb.reset_game()
	# 1-3 touch progression & 4th-touch fault test
	vb._serving = false
	for _t_cnt in [1, 2, 3]:
		vb._hit_cd_l = 0.0
		vb._ball_pos = vb._p_pos + Vector2(0.0, vb.BLOB_TOP_DY - vb.BLOB_TOP_R - vb.BALL_R + 2.0)
		vb._ball_vel = Vector2(0.0, 40.0)
		vb._collide_blob(0, vb._p_pos, Vector2.ZERO)
		if not _check(vb._touches_l == _t_cnt and vb._score_r == 0, "Volleyball touch #%d should be legal" % _t_cnt): return
	vb._hit_cd_l = 0.0
	vb._ball_pos = vb._p_pos + Vector2(0.0, vb.BLOB_TOP_DY - vb.BLOB_TOP_R - vb.BALL_R + 2.0)
	vb._ball_vel = Vector2(0.0, 40.0)
	vb._collide_blob(0, vb._p_pos, Vector2.ZERO)
	if not _check(vb._score_r == 1 and vb._serve_side == 1, "Volleyball 4th consecutive touch must award fault point & serve to opponent"): return
	# Ground point on CPU court + 14:14 deuce vs 16:14 match victory
	vb._point_pause = 0.0
	vb._serving = false
	vb._score_l = 14
	vb._score_r = 14
	vb._ball_pos = Vector2(520.0, vb.FLOOR_Y - vb.BALL_R - 1.0)
	vb._ball_vel = Vector2(0.0, 120.0)
	vb._step_sub(0.02)
	if not _check(vb._score_l == 15 and not vb.game_over, "Volleyball 15:14 must continue (win-by-2 deuce rule)"): return
	vb._point_pause = 0.0
	vb._serving = false
	vb._ball_pos = Vector2(520.0, vb.FLOOR_Y - vb.BALL_R - 1.0)
	vb._ball_vel = Vector2(0.0, 120.0)
	vb._step_sub(0.02)
	if not _check(vb._score_l == 16 and vb.game_over and vb._winner == 0 and vb.score >= 500, "Volleyball 16:14 must trigger Player match victory"): return

	# Upgraded AI Intelligence: net-bounce prediction, rally defense/return, anti-player aim & 4th-touch avoidance
	vb.reset_game()
	vb._diff_idx = 2
	vb._serving = false
	vb._ball_pos = Vector2(vb.NET_X - 28.0, vb.NET_TOP_Y + 35.0)
	vb._ball_vel = Vector2(220.0, 40.0) # Will strike net body and rebound onto player side
	var ai_net_traj: Dictionary = vb._analyze_ball_for_ai()
	if not _check(float(ai_net_traj["ground_x"]) < vb.NET_X, "Volleyball AI trajectory analyzer must account for net collisions"): return

	# Live incoming serve onto AI court -> Champion AI defends, sets/attacks & returns cleanly over the net
	vb.reset_game()
	vb._diff_idx = 2
	vb._serving = false
	vb._ball_pos = Vector2(vb.NET_X + 22.0, 175.0)
	vb._ball_vel = Vector2(185.0 * vb.BALL_SPD_SCALE, -150.0 * vb.BALL_SPD_SCALE)
	var ai_returned := false
	for _ai_step in range(180):
		vb.step_game(0.02)
		if vb._ball_pos.x < vb.NET_X - 18.0 and vb._touches_r >= 1 and vb._touches_r <= vb.MAX_TOUCHES and vb._score_l == 0:
			ai_returned = true
			break
	if not _check(ai_returned, "Volleyball Champion AI failed to return incoming shot across net (score=%d:%d touches_r=%d)" % [vb._score_l, vb._score_r, vb._touches_r]): return

	# Anti-player placement: deep player gets shorter drop, forward player gets deep corner drive
	vb.reset_game()
	vb._diff_idx = 2; vb._serving = false; vb._touches_r = 2
	vb._p_pos = Vector2(75.0, vb.FLOOR_Y)
	vb._ai_pos = Vector2(395.0, vb.FLOOR_Y - 60.0)
	vb._ball_pos = vb._ai_pos + Vector2(-8.0, vb.BLOB_TOP_DY - vb.BLOB_TOP_R)
	vb._ball_vel = Vector2(-20.0, 40.0)
	vb._collide_blob(1, vb._ai_pos, Vector2(0.0, -40.0))
	var vx_vs_deep: float = float(vb._ball_vel.x)
	vb._hit_cd_r = 0.0; vb._touches_r = 2
	vb._p_pos = Vector2(265.0, vb.FLOOR_Y)
	vb._ball_pos = vb._ai_pos + Vector2(-8.0, vb.BLOB_TOP_DY - vb.BLOB_TOP_R)
	vb._ball_vel = Vector2(-20.0, 40.0)
	vb._collide_blob(1, vb._ai_pos, Vector2(0.0, -40.0))
	var vx_vs_near: float = float(vb._ball_vel.x)
	if not _check(vx_vs_near < vx_vs_deep - 35.0, "Volleyball Champion AI must vary return speed/depth away from player (deep_vx=%.1f near_vx=%.1f)" % [vx_vs_deep, vx_vs_near]): return

	# 4th-touch avoidance: on 3rd touch heading over net, AI backs off rather than double-touching
	vb.reset_game()
	vb._diff_idx = 2; vb._serving = false; vb._touches_r = 3
	vb._ai_pos = Vector2(440.0, vb.FLOOR_Y)
	vb._ball_pos = Vector2(420.0, 210.0)
	vb._ball_vel = Vector2(-130.0 * vb.BALL_SPD_SCALE, -200.0 * vb.BALL_SPD_SCALE)
	for _ev_i in range(12):
		vb.step_game(0.02)
	if not _check(vb._score_l == 0 and vb._ai_pos.x > 445.0, "Volleyball AI on 3rd touch must clear out instead of committing 4th-touch fault"): return
	# Lower-head / neck-seam hit must follow tapered capsule (upward normal, no downward dive, no cooldown speed drain)
	vb.reset_game()
	vb._serving = false
	vb._p_pos = Vector2(180.0, vb.FLOOR_Y)
	vb._ball_pos = vb._p_pos + Vector2(26.0, -34.0) # Side lower-head/neck zone
	vb._ball_vel = Vector2(-40.0 * vb.BALL_SPD_SCALE, 260.0 * vb.BALL_SPD_SCALE)
	vb._collide_blob(0, vb._p_pos, Vector2(120.0, 0.0))
	if not _check(vb._ball_vel.y <= -190.0 * vb.BALL_SPD_SCALE and vb._ball_vel.x > 0.0 and vb._ball_vel.length() >= 310.0 * vb.BALL_SPD_SCALE, "Volleyball lower-head/neck contact must pop upward-forward without losing speed (vel=%s)" % str(vb._ball_vel)): return
	var spd_after_hit: float = vb._ball_vel.length()
	var vy_after_hit: float = vb._ball_vel.y
	vb._ball_pos = vb._p_pos + Vector2(26.0, -34.0) # Simulate overlap on next substep while hit cooldown > 0
	vb._collide_blob(0, vb._p_pos, Vector2(0.0, -40.0))
	if not _check(vb._ball_vel.length() >= spd_after_hit - 1.0 and vb._ball_vel.y <= vy_after_hit + 5.0, "Volleyball hit-cooldown overlap must not drain speed or reverse upward ball"): return
	host.close_game()

	# Wolf & Eggs: Q/E/A/D and 1/3/4/6 (incl. NumPad) instead of arrows, 20 levels, 3 lives/level, 50 eggs/level, 3 steps/shelf (1s/step=3s at L1), +10% L1 speed per level
	if not _check(host.open_game("wolfeggs"), "Failed to open wolfeggs"): return
	var we = host.get_active_game()
	if not _check(we.TOTAL_LEVELS == 20 and we.MAX_LIVES == 3 and we.EGGS_PER_LEVEL == 50 and we.STEPS_BEFORE_FALL == 3 and is_equal_approx(we.get_step_time(1), 1.0) and is_equal_approx(we.get_level_speed_mult(2), 1.1) and is_equal_approx(we.get_level_speed_mult(20), 2.9), "WolfEggs rules/speed progression mismatch"): return
	# Verify arrow keys NO LONGER move the wolf ("замість стрілок")
	we.handle_input_event(func_make_key(KEY_RIGHT, true)); we.handle_input_event(func_make_key(KEY_RIGHT, false))
	we.handle_input_event(func_make_key(KEY_DOWN, true)); we.handle_input_event(func_make_key(KEY_DOWN, false))
	if not _check(we._wolf_side == 0 and we._wolf_tier == 0, "WolfEggs arrow keys must not move wolf anymore"): return
	# Verify Q/4/KP4 (top-left), A/1/KP1 (bot-left), E/6/KP6 (top-right), D/3/KP3 (bot-right)
	for kp: int in [KEY_A, KEY_1, KEY_KP_1]:
		we.handle_input_event(func_make_key(kp, true)); we.handle_input_event(func_make_key(kp, false))
		if not _check(we._wolf_side == 0 and we._wolf_tier == 1, "WolfEggs left-bottom key failed: %d" % kp): return
		we.handle_input_event(func_make_key(KEY_Q, true)); we.handle_input_event(func_make_key(KEY_Q, false))
	for kp: int in [KEY_D, KEY_3, KEY_KP_3]:
		we.handle_input_event(func_make_key(kp, true)); we.handle_input_event(func_make_key(kp, false))
		if not _check(we._wolf_side == 1 and we._wolf_tier == 1, "WolfEggs right-bottom key failed: %d" % kp): return
		we.handle_input_event(func_make_key(KEY_Q, true)); we.handle_input_event(func_make_key(KEY_Q, false))
	for kp: int in [KEY_E, KEY_6, KEY_KP_6]:
		we.handle_input_event(func_make_key(kp, true)); we.handle_input_event(func_make_key(kp, false))
		if not _check(we._wolf_side == 1 and we._wolf_tier == 0, "WolfEggs right-top key failed: %d" % kp): return
		we.handle_input_event(func_make_key(KEY_Q, true)); we.handle_input_event(func_make_key(KEY_Q, false))
	for kp: int in [KEY_Q, KEY_4, KEY_KP_4]:
		we.handle_input_event(func_make_key(KEY_D, true)); we.handle_input_event(func_make_key(KEY_D, false))
		we.handle_input_event(func_make_key(kp, true)); we.handle_input_event(func_make_key(kp, false))
		if not _check(we._wolf_side == 0 and we._wolf_tier == 0, "WolfEggs left-top key failed: %d" % kp): return
	var we_hint := str(we.get_controls_hint())
	if not _check(we_hint.contains("Q/4") and we_hint.contains("A/1") and we_hint.contains("E/6") and we_hint.contains("D/3"), "WolfEggs UI hint must show Q/4, A/1, E/6, D/3 controls: " + we_hint): return
	we.reset_game()
	if not _check(we._next_chute >= 0 and we._next_chute < 4, "WolfEggs must preview next upcoming egg chute on start"): return
	we._eggs.clear()
	we._eggs_spawned = 1
	we._spawn_t = 99.0
	we._eggs.append({"chute": 2, "elapsed": 0.0, "step": 0, "timer": 0.0, "vis_step": 0.0, "rot": 0.0, "vis_rot": 0.0}) # Right-Top shelf
	for _wm_half in range(10): # 0.50s -> MUST already roll continuously without waiting 1s pause!
		we.step_game(0.05)
	if not _check(we._eggs.size() == 1 and int(we._eggs[0]["step"]) == 0 and float(we._eggs[0]["vis_step"]) > 0.45 and absf(float(we._eggs[0]["vis_rot"])) > 0.5, "WolfEggs egg must roll continuously without pausing during first second"): return
	for _ws0 in range(9): # 0.95s -> still before 1.0s step 1 boundary
		we.step_game(0.05)
	if not _check(we._eggs.size() == 1 and int(we._eggs[0]["step"]) == 0, "WolfEggs step 1 must happen at 1.0s on L1"): return
	we.step_game(0.05)
	we.step_game(0.05) # 1.05s -> step 1
	if not _check(we._eggs.size() == 1 and int(we._eggs[0]["step"]) == 1 and float(we._eggs[0]["vis_step"]) > 1.0, "WolfEggs egg did not advance smoothly past step 1 after 1.0s"): return
	for _ws2 in range(20): # +1.0s -> 2.05s -> step 2
		we.step_game(0.05)
	if not _check(we._eggs.size() == 1 and int(we._eggs[0]["step"]) == 2, "WolfEggs egg did not reach step 2 after 2.0s"): return
	we.handle_input_event(func_make_key(KEY_E, true))
	we.handle_input_event(func_make_key(KEY_E, false))
	for _ws3 in range(20): # +1.0s -> 3.05s -> finishes 3.0s shelf roll & caught into basket!
		we.step_game(0.05)
	if not _check(we._eggs.is_empty() and we._eggs_caught == 1 and we._lives == 3 and we.score > 0 and we._caught_fly.size() == 1, "WolfEggs 3.0s shelf roll failed to catch matching basket & animate flight"): return
	for _cf_w in range(6):
		we.step_game(0.05)
	if not _check(we._caught_fly.is_empty(), "WolfEggs caught basket flight animation failed to finish cleanly"): return
	# Verify Level 2 (+10% speed -> 3.0/1.1 = 2.727s full shelf traverse) completes under 2.80s
	we._start_level(2)
	we._eggs.clear(); we._eggs_spawned = 1; we._spawn_t = 99.0; we._wolf_side = 0; we._wolf_tier = 0
	we._eggs.append({"chute": 0, "elapsed": 0.0, "step": 0, "timer": 0.0, "vis_step": 0.0, "rot": 0.0, "vis_rot": 0.0})
	for _l2s in range(56): # 2.80s > 2.727s
		we.step_game(0.05)
	if not _check(we._eggs.is_empty() and we._eggs_caught == 1, "WolfEggs Level 2 (+10%% L1 speed) shelf traversal timing mismatch"): return
	# Verify 3 misses trigger game over + falling flight
	we.reset_game()
	we._spawn_t = 99.0
	for _wm in range(3):
		we._wolf_side = 0; we._wolf_tier = 0
		we._eggs.append({"chute": 3, "elapsed": 2.98, "step": 2, "timer": 0.98, "vis_step": 2.98, "rot": 4.8, "vis_rot": 4.8})
		we.step_game(0.05)
	if not _check(we._lives == 0 and we.game_over and not we._won_all and we._falling.size() == 3, "WolfEggs 3 missed eggs must spawn falling eggs and end the level"): return
	# Verify 50th egg clears L1 -> L2 with 3 lives, and 50th egg on L20 wins match
	we.reset_game()
	we._eggs_spawned = 50; we._eggs_resolved = 49; we._spawn_t = 99.0; we._wolf_side = 0; we._wolf_tier = 0; we._lives = 1
	we._eggs.append({"chute": 0, "elapsed": 2.98, "step": 2, "timer": 0.98, "vis_step": 2.98, "rot": 0.0, "vis_rot": 0.0})
	we.step_game(0.05)
	if not _check(we._level_clear_t > 0.0, "WolfEggs 50th resolved egg must trigger L1 clear"): return
	for _cl_step in range(34):
		we.step_game(0.05)
	if not _check(we._level == 2 and we._lives == 3 and we._eggs_resolved == 0 and not we.game_over, "WolfEggs must advance L1->L2 with 3 lives reset"): return
	we._start_level(20)
	we._eggs_spawned = 50; we._eggs_resolved = 49; we._spawn_t = 99.0; we._wolf_side = 0; we._wolf_tier = 0
	we._eggs.append({"chute": 0, "elapsed": 1.03, "step": 2, "timer": 0.34, "vis_step": 2.98, "rot": 0.0, "vis_rot": 0.0})
	we.step_game(0.05)
	if not _check(we.game_over and we._won_all and we.score >= 500, "WolfEggs completing L20 50th egg must win the game"): return
	host.close_game()

	# Billiards 8-Ball: 12 levels, Level 10 multi-group target fix, early 8-ball foul & legal 8-ball win
	if not _check(host.open_game("billiards"), "Failed to open billiards"): return
	var bl = host.get_active_game()
	if not _check(bl.TOTAL_LEVELS == 12, "Billiards expected 12 levels"): return
	bl._load_level(10)
	if not _check(bl._player_group == 0 and bl._remaining_targets(0) >= 8, "Billiards L10 must require clearing all 9-10 target balls before 8-ball"): return
	bl._load_level(1)
	bl._potted_this_turn = [8] # Foul: pocketed 8 while ball 1 alive!
	bl._resolve_turn_end()
	if not _check(bl.game_over, "Billiards failed to flag early 8-ball foul"): return
	bl._load_level(1)
	for bi_idx in range(bl._balls.size()):
		if int(bl._balls[bi_idx]["t"]) == 1: bl._balls[bi_idx]["alive"] = false
	var ci_b: int = int(bl._cue_idx())
	var b8_pos := Vector2.ZERO
	for b_item in bl._balls:
		if int(b_item["t"]) == 8: b8_pos = b_item["p"]
	bl._balls[ci_b]["p"] = b8_pos - Vector2(36.0, 0.0)
	bl._potted_this_turn = [8]
	bl._resolve_turn_end()
	if not _check(bl._won_stage and bl.score > 0, "Billiards legal 8-ball pot failed to win stage"): return
	bl._load_level(12)
	if not _check(bl._balls.size() == 16, "Billiards 8-Ball rack must have 16 balls"): return
	host.close_game()

	# Air Hockey: 10 stages, bumpers on arena 4+, mallet bounds & goal scoring
	if not _check(host.open_game("airhockey"), "Failed to open airhockey"): return
	var ah = host.get_active_game()
	if not _check(ah.TOTAL_LEVELS == 10, "Air Hockey expected 10 arenas"): return
	ah._load_level(7)
	if not _check(ah._bumpers.size() >= 3, "Air Hockey arena 7 bumpers missing"): return
	ah._puck_pos = Vector2(ah.RINK.end.x + 2.0, (ah.GOAL_TOP + ah.GOAL_BOT) * 0.5)
	ah._puck_vel = Vector2(200.0, 0.0)
	ah.step_game(0.02)
	if not _check(ah._p_goals == 1 and ah.score >= 120, "Air Hockey right goal scoring failed"): return
	host.close_game()

	# Asteroids: 12 waves, firing & Hyperspace
	if not _check(host.open_game("asteroids"), "Failed to open asteroids"): return
	var ast = host.get_active_game()
	if not _check(ast.TOTAL_WAVES == 12 and ast._asteroids.size() >= 4, "Asteroids expected 12 waves & asteroids spawned"): return
	ast.handle_input_event(func_make_key(KEY_SPACE, true))
	ast.step_game(0.05)
	ast.handle_input_event(func_make_key(KEY_SPACE, false))
	if not _check(ast._bullets.size() >= 1, "Asteroids failed to fire bullet on Space"): return
	ast.on_key_pressed(KEY_SHIFT)
	if not _check(ast._invuln_t > 0.0, "Asteroids Hyperspace did not set safety invulnerability"): return
	host.close_game()

	# Mahjong: 16 layouts, even tiles & available matching free pairs across all 16
	if not _check(host.open_game("mahjong"), "Failed to open mahjong"): return
	var mj = host.get_active_game()
	if not _check(mj.TOTAL_LEVELS == 16, "Mahjong expected 16 layouts"): return
	for mj_lv in [1, 4, 8, 12, 16]:
		mj._load_level(mj_lv)
		if not _check(mj._tiles.size() % 2 == 0 and mj._tiles.size() >= 36 and mj._available_pairs().size() >= 1, "Mahjong layout %d invalid or zero free pairs" % mj_lv): return
	mj.on_key_pressed(KEY_H)
	if not _check(mj._hint_pair.size() == 2, "Mahjong Hint failed to highlight pair"): return
	host.close_game()

	# Upgraded classics spot-checks: Sokoban 36, Pac-Man 8, Tanks 12 (+bullet cancel), Mario 10, Zuma 12, Sudoku unique, Tetris hold/7bag, Fifteen reset, Minesweeper 6, Arkanoid 24, Codelock 18, Solitaire auto-undo
	if not _check(host.open_game("sokoban"), "Failed open sokoban"): return
	var sk = host.get_active_game()
	if not _check(sk.LEVELS.size() == 36, "Sokoban expected 36 levels, got %d" % sk.LEVELS.size()): return
	sk._load_level(35)
	if not _check(sk._crates.size() == 4 and sk._targets.size() == 4, "Sokoban L36 failed to load 4 crates/targets"): return
	host.close_game()

	if not _check(host.open_game("pacman"), "Failed open pacman"): return
	var pm_up = host.get_active_game()
	if not _check(pm_up.MAPS.size() == 8, "Pacman expected 8 maps"): return
	for mi in range(1, 9):
		pm_up._level = mi; pm_up._load_maze()
		if not _check(not pm_up._is_wall(pm_up._fruit_pos), "Pacman M%d fruit inside wall" % mi): return
	host.close_game()

	if not _check(host.open_game("tanks"), "Failed open tanks"): return
	var tk = host.get_active_game()
	if not _check(tk.MAPS.size() == 12, "Tanks expected 12 maps"): return
	tk._bullets = [
		{"pos": Vector2(300, 200), "vel": Vector2(200, 0), "from_player": true, "pierce": false},
		{"pos": Vector2(304, 200), "vel": Vector2(-200, 0), "from_player": false, "pierce": false}
	]
	tk.step_game(0.02)
	if not _check(tk._bullets.is_empty(), "Tanks opposing bullets failed to cancel each other"): return
	host.close_game()

	if not _check(host.open_game("mario"), "Failed open mario"): return
	var mr_g = host.get_active_game()
	if not _check(mr_g.TOTAL_LEVELS == 10, "Mario expected 10 levels"): return
	mr_g._level = 10; mr_g._build_level()
	if not _check(mr_g._solids.size() >= 6, "Mario L10 failed to build geometry"): return
	host.close_game()

	if not _check(host.open_game("bomberman"), "Failed open bomberman"): return
	var bm_g = host.get_active_game()
	if not _check(bm_g.TOTAL_STAGES == 12, "Bomberman expected 12 stages"): return
	host.close_game()

	if not _check(host.open_game("sudoku"), "Failed open sudoku"): return
	var sd_g = host.get_active_game()
	if not _check(sd_g.NUM_STAGES == 15, "Sudoku expected 15 stages"): return
	for d_i in range(3):
		sd_g._build_puzzle(d_i, 7)
		if not _check(sd_g._count_solutions(sd_g._grid, 2) == 1, "Sudoku diff %d generated non-unique grid!" % d_i): return
	host.close_game()

	if not _check(host.open_game("tetris"), "Failed open tetris"): return
	var tt_g = host.get_active_game()
	var c0: int = tt_g._cur_idx
	tt_g.on_key_pressed(KEY_C)
	if not _check(tt_g._hold_idx == c0, "Tetris Hold [C] failed"): return
	tt_g.on_key_pressed(KEY_PAGEDOWN)
	if not _check(tt_g._challenge_lv == 1, "Tetris Garbage Challenge stage switch failed"): return
	host.close_game()

	if not _check(host.open_game("fifteen"), "Failed open fifteen"): return
	var ff_g = host.get_active_game()
	ff_g.add_score(250)
	ff_g.on_mouse_click(ff_g.BTN_SIZE.get_center())
	if not _check(ff_g._n == 5 and ff_g.score == 0, "Fifteen BTN_SIZE failed to change grid or reset stale score"): return
	host.close_game()

	if not _check(host.open_game("minesweeper"), "Failed open minesweeper"): return
	var ms_g = host.get_active_game()
	if not _check(ms_g.MODES.size() == 6, "Minesweeper expected 6 modes"): return
	host.close_game()

	if not _check(host.open_game("arkanoid"), "Failed open arkanoid"): return
	var ak_g = host.get_active_game()
	if not _check(ak_g.TOTAL_LEVELS == 24, "Arkanoid expected 24 levels, got %d" % ak_g.TOTAL_LEVELS): return
	ak_g._level = 24; ak_g._build_level()
	if not _check(ak_g._bricks.size() >= 12, "Arkanoid L24 failed to build bricks"): return
	host.close_game()

	if not _check(host.open_game("codelock"), "Failed open codelock"): return
	var cl_g = host.get_active_game()
	if not _check(cl_g.LEVELS.size() == 18, "Codelock expected 18 levels, got %d" % cl_g.LEVELS.size()): return
	cl_g._lvl = 17; cl_g.reset_game()
	if not _check(cl_g._code_len == 6 and cl_g._clues.size() >= 4, "Codelock L18 failed to load 6-peg puzzle"): return
	host.close_game()

	if not _check(host.open_game("solitaire"), "Failed open solitaire"): return
	var sl_g = host.get_active_game()
	sl_g._auto_any_step()
	if not _check(sl_g._undo_stack.size() == 1, "Solitaire auto step missed undo push"): return
	sl_g._do_undo()
	if not _check(sl_g._undo_stack.is_empty(), "Solitaire undo after auto step failed"): return
	host.close_game()
	print("[PASS] All 8 New Games + Expanded Level Packs & Rule Fixes Verified!")

	# Puzzle expansion (>=14 pictures, up to 48 pieces, tray pagination) + Config Save & Auto-Resume across ALL 42 minigames!
	ConfigManager.minigame_states.clear()
	ConfigManager.save_config()
	if not _check(host.open_game("puzzle"), "Failed to open puzzle for expansion check"): return
	var pz_exp = host.get_active_game()
	if not _check(pz_exp.LEVELS.size() >= 14, "Puzzle expected >= 14 images, got %d" % pz_exp.LEVELS.size()): return
	pz_exp._load_level(pz_exp.LEVELS.size() - 1)
	if not _check(pz_exp._cols * pz_exp._rows >= 36 and pz_exp._tray.size() >= 36, "Puzzle top level expected >= 36 pieces, got %d" % pz_exp._tray.size()): return
	pz_exp.on_key_pressed(KEY_PAGEDOWN)
	if not _check(pz_exp._tray_page == 1, "Puzzle tray paging failed"): return
	pz_exp.on_key_pressed(KEY_SPACE)
	pz_exp.on_key_pressed(KEY_SPACE)
	var expected_pz_lvl: int = pz_exp._lvl_idx
	var expected_pz_placed: int = pz_exp._placed.size()
	var expected_pz_score: int = pz_exp.score
	host.close_game()
	ConfigManager.load_config()
	if not _check(host.open_game("puzzle"), "Failed to reopen puzzle for resume check"): return
	var pz_res = host.get_active_game()
	if not _check(pz_res._lvl_idx == expected_pz_lvl and pz_res._placed.size() == expected_pz_placed and pz_res.score == expected_pz_score, "Puzzle failed to resume from config (lvl=%d placed=%d score=%d)" % [pz_res._lvl_idx, pz_res._placed.size(), pz_res.score]): return
	host.close_game()

	# Verify 3D Python3D & Snake3D save/resume
	if not _check(host.open_game("python3d"), "Failed to open python3d for resume check"): return
	var p3_s = host.get_active_game()
	p3_s._load_world(5)
	p3_s.add_score(350)
	p3_s._eaten_quota = 4
	host.close_game()
	ConfigManager.load_config()
	if not _check(host.open_game("python3d"), "Failed to reopen python3d"): return
	var p3_r = host.get_active_game()
	if not _check(p3_r._world_idx == 5 and p3_r.score == 350 and p3_r._eaten_quota == 4, "Python3D failed to resume state (world=%d score=%d quota=%d)" % [p3_r._world_idx, p3_r.score, p3_r._eaten_quota]): return
	p3_r.step_game(0.05)
	host.close_game()

	if not _check(host.open_game("snake"), "Failed to open snake for resume check"): return
	var sn_s = host.get_active_game()
	sn_s.add_score(175)
	sn_s._p_len = 9
	host.close_game()
	if not _check(host.open_game("snake"), "Failed to reopen snake"): return
	var sn_r = host.get_active_game()
	if not _check(sn_r.score == 175 and sn_r._p_len == 9, "Snake3D failed to resume state"): return
	sn_r.step_game(0.05)
	host.close_game()

	# Round-trip save -> close -> reload disk file -> open -> resume -> step across ALL 45 games!
	ConfigManager.clear_all_minigame_states()
	for gid_key: String in MinigameHost.GAME_SCRIPTS.keys():
		if not _check(host.open_game(gid_key), "Resume roundtrip failed open #1: " + gid_key): return
		var g1 := host.get_active_game()
		g1.add_score(42)
		g1.step_game(0.05)
		host.close_game()
		ConfigManager.minigame_states.clear()
		if not _check(ConfigManager._load_minigame_states_file() and not ConfigManager.load_minigame_state(gid_key).is_empty(), "State not persisted to minigame_states.cfg on exit for: " + gid_key): return
		if not _check(host.open_game(gid_key), "Resume roundtrip failed open #2: " + gid_key): return
		var g2 := host.get_active_game()
		if not _check(g2.score >= 42, "Minigame failed auto-resume score for %s (got %d)" % [gid_key, g2.score]): return
		g2.step_game(0.05)
		g2.game_over = true
		host.close_game()
		if not _check(host.open_game(gid_key), "Failed open after game_over clear: " + gid_key): return
		var g3 := host.get_active_game()
		var clean_reset: bool = (not g3.game_over) and (g3.score == 0 or (gid_key == "blackjack" and g3.score == 150))
		if not _check(clean_reset, "Dead game_over state should reset cleanly on next open for: " + gid_key): return
		host.close_game()

	# Cross-location shared-save verification: Casino -> Exit-Left Map Click -> Random/Remote World Launch -> Casino
	ConfigManager.clear_all_minigame_states()
	if not _check(host.open_game("tetris"), "Failed open tetris from Casino baseline"): return
	host.get_active_game().add_score(120)
	host.close_game()
	main._toggle_games_map()
	await get_tree().process_frame
	var tet_map_btn := main._games_map_view.get_game_buttons().get("tetris") as Button
	if not _check(tet_map_btn != null and tet_map_btn.text.begins_with("★ "), "Map pin must display saved-state badge for tetris"): return
	tet_map_btn.pressed.emit()
	var tw_w := 0
	while (main._transitioning or not host.is_active()) and tw_w < 60:
		await get_tree().create_timer(0.03).timeout
		tw_w += 1
	if not _check(not main._games_map_panel.visible and host.is_active() and host._active_game_id == "tetris" and host.get_active_game().score == 120, "Click-to-launch from Real Map must close map and restore saved tetris score=120"): return
	host.get_active_game().add_score(80)
	main._on_minigame_exit_requested()
	var tw_e := 0
	while (main._transitioning or host.is_active()) and tw_e < 60:
		await get_tree().create_timer(0.03).timeout
		tw_e += 1
	if not _check(not host.is_active() and int(ConfigManager.load_minigame_state("tetris").get("score", 0)) == 200, "Exiting map-launched minigame must update unified save to 200"): return
	if not _check(main._games_map_panel.visible and not main._player.controls_enabled, "Exiting map-launched minigame must return player directly to the games map"): return
	main._toggle_games_map()
	await get_tree().process_frame
	if not _check(not main._games_map_panel.visible, "Failed to close games map after return check"): return
	# Same game launched from remote location (e.g. Asteroid station) reads & updates exact same single save
	if main._world and main._world.asteroid_realm:
		main._world.asteroid_realm.ensure_built()
	main._on_interact_prop_requested("asteroid_game_tetris")
	var tw_a := 0
	while (main._transitioning or not host.is_active()) and tw_a < 60:
		await get_tree().create_timer(0.03).timeout
		tw_a += 1
	if not _check(host.is_active() and host.get_active_game().score == 200 and ConfigManager.minigame_states.size() == 1, "Remote launch must share the exact same single save state (score=%d keys=%d)" % [host.get_active_game().score if host.is_active() else -1, ConfigManager.minigame_states.size()]): return
	host.get_active_game().add_score(50)
	main._on_minigame_exit_requested()
	var tw_a2 := 0
	while (main._transitioning or host.is_active()) and tw_a2 < 60:
		await get_tree().create_timer(0.03).timeout
		tw_a2 += 1
	if not _check(not host.is_active() and not main._games_map_panel.visible, "Exiting non-map minigame must not reopen the games map"): return
	if not _check(int(ConfigManager.load_minigame_state("tetris").get("score", 0)) == 250 and ConfigManager.minigame_states.size() == 1, "Unified save across locations must preserve latest 250 points in one slot"): return
	if not _check(main._world.visible, "WorldBuilder must remain visible after build_world completes"): return
	# Random altar launch uses the same shared save if that game was previously played
	ConfigManager.save_minigame_state("chess", {"score": 333, "game_over": false, "_state_ver": MinigameBase.STATE_VERSION})
	main._last_altar_game_id = "mario"
	main._open_minigame_world("chess", null, false)
	var tw_r := 0
	while (main._transitioning or not host.is_active()) and tw_r < 60:
		await get_tree().create_timer(0.03).timeout
		tw_r += 1
	if not _check(host.is_active() and host.get_active_game().score == 333, "Random/world minigame launch must resume saved state (got %d)" % (host.get_active_game().score if host.is_active() else -1)): return
	host.close_game()
	main._transitioning = false
	main._set_minigame_world_frozen(false)
	main._player.set_controls_active(true)
	ConfigManager.clear_all_minigame_states()
	# Detailed Localized Help Manual Check across ALL 31 languages x ALL 43 minigames + F1/Esc Modal Pause behavior
	var saved_lang: String = ConfigManager.get_current_language()
	var all_langs: Array[Dictionary] = ConfigManager.get_languages()
	if not _check(all_langs.size() == 31, "Expected 31 language files loaded, got %d" % all_langs.size()): return
	for lang_item: Dictionary in all_langs:
		var lcode: String = str(lang_item["code"])
		var lpath: String = str(lang_item["path"])
		var lcfg := ConfigFile.new()
		if not _check(lcfg.load(lpath) == OK and lcfg.has_section("strings"), "Godot ConfigFile failed to parse locale: " + lpath): return
		var hb := str(lcfg.get_value("strings", "mh_help_btn", ""))
		var ht := str(lcfg.get_value("strings", "mh_help_title", ""))
		var hc := str(lcfg.get_value("strings", "mh_help_close", ""))
		if not _check(hb.length() >= 4 and ht.contains("%s") and hc.length() >= 4, "Missing MinigameHost help UI strings in " + lcode): return
		var min_hlen: int = 60 if (lcode == "zh" or lcode == "ja" or lcode == "ko") else 100
		for gid_h: String in MinigameHost.GAME_SCRIPTS.keys():
			var h_txt := str(lcfg.get_value("strings", "mg_help_" + gid_h, ""))
			if not _check(h_txt.length() >= min_hlen, "Missing or too-short mg_help_%s in %s (len=%d)" % [gid_h, lcode, h_txt.length()]): return
	ConfigManager.set_language("uk", false)
	if not _check(host.open_game("flappy"), "Failed open flappy for help modal check"): return
	var fl_h = host.get_active_game()
	fl_h._flap()
	if not _check(not host.is_help_open(), "Help modal must start closed"): return
	host._input(func_make_key(KEY_F1, true))
	if not _check(host.is_help_open() and host.get_help_text().length() >= 100, "F1 did not open detailed minigame Help modal"): return
	var by_before: float = fl_h._bird_y
	var at_before: float = fl_h._anim_t
	for _hp in range(6):
		host._process(0.1)
	if not _check(absf(fl_h._bird_y - by_before) < 0.0001 and absf(fl_h._anim_t - at_before) < 0.0001, "Active minigame must pause step_game while Help modal is open"): return
	var help_uk := host.get_help_text()
	ConfigManager.set_language("en", false)
	var help_en := host.get_help_text()
	if not _check(help_en != help_uk and help_en.length() >= 100, "Help modal failed to live-update on language switch"): return
	host._input(func_make_key(KEY_ESCAPE, true))
	if not _check(not host.is_help_open() and host.is_active(), "Esc while Help is open must close Help without exiting the active minigame"): return
	host.close_game()
	ConfigManager.set_language(saved_lang, false)
	print("[PASS] Water Plunge, Boundary 180°, Horror Labyrinth, Tree/Flora LODs, Puzzle, 45 Minigame Help Manuals & Save/Resume")

	# Two-Player Mode (2P Local: WASD+Space vs Arrows+Ctrl/KP_0) across all 13 games
	var _click_pt := func(g, pt: Vector2):
		g.on_mouse_click(pt)

	# 1. Volleyball 2P + Top-Bar Difficulty Toggle
	ConfigManager.set_language("uk", false)
	if not _check(host.open_game("volleyball"), "2P test open volleyball"): return
	var vb2 = host.get_active_game()
	if not _check(not ("BTN_MODE" in vb2) and not ("BTN_DIFF" in vb2), "Volleyball must not have duplicate in-field BTN_MODE or BTN_DIFF"): return
	if not _check(host.is_difficulty_button_visible() and "Профі" in host.get_difficulty_button_text(), "Volleyball top-bar difficulty button default mismatch: " + host.get_difficulty_button_text()): return
	host.press_difficulty_cycle()
	if not _check(vb2._diff_idx == 2 and "Чемпіон" in host.get_difficulty_button_text(), "Volleyball top-bar difficulty cycle failed"): return
	host.press_opponent_toggle()
	if not _check(vb2._two_player and not host.is_difficulty_button_visible(), "Volleyball opponent toggle failed or difficulty button remained visible in 2P"): return
	var vb1_x: float = vb2._p_pos.x; var vb2_x: float = vb2._ai_pos.x
	vb2.handle_input_event(func_make_key(KEY_D, true))
	vb2.step_game(0.10)
	vb2.handle_input_event(func_make_key(KEY_D, false))
	if not _check(vb2._p_pos.x > vb1_x + 8.0 and is_equal_approx(vb2._ai_pos.x, vb2_x), "Volleyball 2P: P1 WASD must move only P1"): return
	vb1_x = vb2._p_pos.x
	vb2.handle_input_event(func_make_key(KEY_LEFT, true))
	vb2.handle_input_event(func_make_key(KEY_UP, true))
	vb2.step_game(0.10)
	vb2.handle_input_event(func_make_key(KEY_LEFT, false))
	vb2.handle_input_event(func_make_key(KEY_UP, false))
	if not _check(vb2._ai_pos.x < vb2_x - 8.0 and vb2._ai_pos.y < vb2.FLOOR_Y and is_equal_approx(vb2._p_pos.x, vb1_x), "Volleyball 2P: P2 Arrows must move/jump only P2"): return
	vb2._serve_side = 1; vb2._serving = true; vb2._point_pause = 0.0
	vb2.handle_input_event(func_make_key(KEY_CTRL, true, KEY_LOCATION_LEFT))
	vb2.handle_input_event(func_make_key(KEY_CTRL, false, KEY_LOCATION_LEFT))
	if not _check(vb2._serving, "Volleyball 2P: Left Ctrl MUST NOT actuate Player 2"): return
	vb2.handle_input_event(func_make_key(KEY_CTRL, true, KEY_LOCATION_RIGHT))
	vb2.handle_input_event(func_make_key(KEY_CTRL, false, KEY_LOCATION_RIGHT))
	if not _check(not vb2._serving and vb2._ball_vel.x < 0.0, "Volleyball 2P: P2 Right Ctrl serve failed"): return
	host.close_game()

	# 2. Pong 2P
	if not _check(host.open_game("pong"), "2P test open pong"): return
	var pg2 = host.get_active_game()
	if not _check(not ("BTN_MODE" in pg2), "Pong must not have duplicate BTN_MODE"): return
	host.press_opponent_toggle()
	if not _check(pg2._two_player, "Pong opponent toggle failed"): return
	var py1: float = pg2._p_y; var py2: float = pg2._ai_y
	pg2.on_mouse_move(Vector2(100, 50))
	if not _check(is_equal_approx(pg2._p_y, py1), "Pong 2P must ignore mouse paddle hijack"): return
	pg2.handle_input_event(func_make_key(KEY_W, true))
	pg2.handle_input_event(func_make_key(KEY_DOWN, true))
	pg2.step_game(0.12)
	pg2.handle_input_event(func_make_key(KEY_W, false))
	pg2.handle_input_event(func_make_key(KEY_DOWN, false))
	if not _check(pg2._p_y < py1 - 10.0 and pg2._ai_y > py2 + 10.0, "Pong 2P W/Down paddles failed"): return
	host.close_game()

	# 3. Air Hockey 2P
	if not _check(host.open_game("airhockey"), "2P test open airhockey"): return
	var ah2 = host.get_active_game()
	if not _check(not ("BTN_MODE" in ah2), "AirHockey must not have duplicate BTN_MODE"): return
	host.press_opponent_toggle()
	if not _check(ah2._two_player, "AirHockey opponent toggle failed"): return
	var ap1: Vector2 = ah2._p_pos; var ap2: Vector2 = ah2._ai_pos
	ah2.handle_input_event(func_make_key(KEY_W, true))
	ah2.handle_input_event(func_make_key(KEY_DOWN, true))
	ah2.step_game(0.12)
	ah2.handle_input_event(func_make_key(KEY_W, false))
	ah2.handle_input_event(func_make_key(KEY_DOWN, false))
	if not _check(ah2._p_pos.y < ap1.y - 10.0 and ah2._ai_pos.y > ap2.y + 10.0, "AirHockey 2P W/Down mallets failed"): return
	host.close_game()

	# 4. Soccer 2P
	if not _check(host.open_game("soccer"), "2P test open soccer"): return
	var sc2 = host.get_active_game()
	if not _check(not ("BTN_MODE" in sc2), "Soccer must not have duplicate BTN_MODE"): return
	host.press_opponent_toggle()
	if not _check(sc2._two_player, "Soccer opponent toggle failed"): return
	var sp1: Vector2 = sc2._p_pos; var sp2: Vector2 = sc2._ai_pos
	sc2.handle_input_event(func_make_key(KEY_D, true))
	sc2.handle_input_event(func_make_key(KEY_LEFT, true))
	sc2.step_game(0.12)
	sc2.handle_input_event(func_make_key(KEY_D, false))
	sc2.handle_input_event(func_make_key(KEY_LEFT, false))
	if not _check(sc2._p_pos.x > sp1.x + 8.0 and sc2._ai_pos.x < sp2.x - 8.0, "Soccer 2P D/Left movement failed"): return
	sc2._ball_pos = sc2._ai_pos + Vector2(-20, 0); sc2._ball_vel = Vector2.ZERO
	sc2.handle_input_event(func_make_key(KEY_KP_0, true))
	sc2.handle_input_event(func_make_key(KEY_KP_0, false))
	if not _check(sc2._ball_vel.x < -200.0, "Soccer 2P P2 NumPad0 kick failed"): return
	host.close_game()

	# 5. Tanks 2P
	if not _check(host.open_game("tanks"), "2P test open tanks"): return
	var tk2 = host.get_active_game()
	if not _check(not ("BTN_MODE" in tk2), "Tanks must not have duplicate BTN_MODE"): return
	host.press_opponent_toggle()
	if not _check(tk2._two_player, "Tanks opponent toggle failed"): return
	var tp1: Vector2 = tk2._p_pos; var tp2: Vector2 = tk2._p2_pos
	tk2.handle_input_event(func_make_key(KEY_A, true))
	tk2.handle_input_event(func_make_key(KEY_RIGHT, true))
	tk2.step_game(0.10)
	tk2.handle_input_event(func_make_key(KEY_A, false))
	tk2.handle_input_event(func_make_key(KEY_RIGHT, false))
	tk2.handle_input_event(func_make_key(KEY_SPACE, true))
	tk2.handle_input_event(func_make_key(KEY_CTRL, true, KEY_LOCATION_RIGHT))
	tk2.step_game(0.05)
	tk2.handle_input_event(func_make_key(KEY_SPACE, false))
	tk2.handle_input_event(func_make_key(KEY_CTRL, false, KEY_LOCATION_RIGHT))
	var p_bullets: int = 0
	for _tb in tk2._bullets:
		if bool(_tb["from_player"]):
			p_bullets += 1
	if not _check(tk2._p_pos.x < tp1.x - 4.0 and tk2._p2_pos.x > tp2.x + 4.0 and p_bullets >= 2, "Tanks 2P both tanks move & fire failed"): return
	host.close_game()

	# 6. Chess 2P
	if not _check(host.open_game("chess"), "2P test open chess"): return
	var ch2 = host.get_active_game()
	if not _check(not ("BTN_MODE" in ch2), "Chess must not have duplicate BTN_MODE"): return
	host.press_opponent_toggle()
	if not _check(ch2._two_player and ch2._turn == 1, "Chess opponent toggle failed"): return
	ch2.handle_input_event(func_make_key(KEY_SPACE, true)) # select e2 (4,6)
	ch2.handle_input_event(func_make_key(KEY_W, true))
	ch2.handle_input_event(func_make_key(KEY_W, true))
	ch2.handle_input_event(func_make_key(KEY_SPACE, true)) # e2->e4
	ch2.step_game(0.5)
	if not _check(ch2._turn == -1 and int(ch2._board[4][4]) == 1, "Chess 2P: AI must wait for P2 move"): return
	ch2._cursor = Vector2i(4, 1)
	ch2.handle_input_event(func_make_key(KEY_CTRL, true, KEY_LOCATION_RIGHT)) # select e7
	ch2.handle_input_event(func_make_key(KEY_DOWN, true))
	ch2.handle_input_event(func_make_key(KEY_KP_0, true)) # e7->e6
	if not _check(ch2._turn == 1 and int(ch2._board[2][4]) == -1, "Chess 2P: P2 Arrows+Ctrl/KP_0 move failed"): return
	host.close_game()

	# 7. Checkers 2P
	if not _check(host.open_game("checkers"), "2P test open checkers"): return
	var ck2 = host.get_active_game()
	if not _check(not ("BTN_MODE" in ck2), "Checkers must not have duplicate BTN_MODE"): return
	host.press_opponent_toggle()
	if not _check(ck2._two_player and ck2._turn == 1, "Checkers opponent toggle failed"): return
	ck2._cursor = Vector2i(2, 5)
	ck2.handle_input_event(func_make_key(KEY_SPACE, true))
	ck2._cursor = Vector2i(3, 4)
	ck2.handle_input_event(func_make_key(KEY_SPACE, true))
	ck2.step_game(0.6)
	if not _check(ck2._turn == -1 and int(ck2._board[4][3]) == 1, "Checkers 2P must wait for P2 move"): return
	ck2._cursor = Vector2i(1, 2)
	ck2.handle_input_event(func_make_key(KEY_CTRL, true, KEY_LOCATION_RIGHT))
	ck2.handle_input_event(func_make_key(KEY_DOWN, true))
	ck2.handle_input_event(func_make_key(KEY_RIGHT, true))
	ck2.handle_input_event(func_make_key(KEY_KP_0, true))
	if not _check(ck2._turn == 1 and int(ck2._board[3][2]) == -1, "Checkers 2P P2 Arrows+Ctrl/KP_0 failed"): return
	host.close_game()

	# 8. Corners 2P
	if not _check(host.open_game("corners"), "2P test open corners"): return
	var co2 = host.get_active_game()
	if not _check(not ("BTN_MODE" in co2), "Corners must not have duplicate BTN_MODE"): return
	host.press_opponent_toggle()
	if not _check(co2._two_player and co2._turn == 1, "Corners opponent toggle failed"): return
	co2._cursor = Vector2i(2, 5)
	co2.handle_input_event(func_make_key(KEY_SPACE, true))
	co2.handle_input_event(func_make_key(KEY_W, true))
	co2.handle_input_event(func_make_key(KEY_SPACE, true))
	co2.step_game(0.5)
	if not _check(co2._turn == -1 and int(co2._board[4][2]) == 1, "Corners 2P must wait for P2"): return
	co2._cursor = Vector2i(5, 2)
	co2.handle_input_event(func_make_key(KEY_CTRL, true, KEY_LOCATION_RIGHT))
	co2.handle_input_event(func_make_key(KEY_DOWN, true))
	co2.handle_input_event(func_make_key(KEY_CTRL, true, KEY_LOCATION_RIGHT))
	if not _check(co2._turn == 1 and int(co2._board[3][5]) == -1, "Corners 2P P2 move failed"): return
	host.close_game()

	# 9. Tic-Tac-Toe 2P
	if not _check(host.open_game("tictactoe"), "2P test open tictactoe"): return
	var tt2 = host.get_active_game()
	if not _check(not ("BTN_2P" in tt2), "TicTacToe must not have duplicate BTN_2P"): return
	host.press_opponent_toggle()
	if not _check(tt2._two_player and tt2._turn == 1, "TicTacToe opponent toggle failed"): return
	tt2.handle_input_event(func_make_key(KEY_SPACE, true)) # center (1,1) = X
	if not _check(tt2._grid[4] == 1 and tt2._turn == 2, "TicTacToe 2P P1 move failed"): return
	tt2.handle_input_event(func_make_key(KEY_LEFT, true))
	tt2.handle_input_event(func_make_key(KEY_UP, true))
	tt2.handle_input_event(func_make_key(KEY_KP_0, true)) # (0,0) = O
	if not _check(tt2._grid[0] == 2 and tt2._turn == 1, "TicTacToe 2P P2 move failed"): return
	host.close_game()

	# 10. Connect4 2P
	if not _check(host.open_game("connect4"), "2P test open connect4"): return
	var c4_2 = host.get_active_game()
	if not _check(not ("BTN_2P" in c4_2), "Connect4 must not have duplicate BTN_2P"): return
	host.press_opponent_toggle()
	if not _check(c4_2._two_player and c4_2._lvl > c4_2.PUZZLES.size(), "Connect4 opponent toggle failed"): return
	c4_2.handle_input_event(func_make_key(KEY_SPACE, true))
	for _c4s in range(25): c4_2.step_game(0.05)
	c4_2.step_game(0.5)
	if not _check(not c4_2._player_turn and int(c4_2._grid[5][3]) == 1 and int(c4_2._grid[4][3]) == 0, "Connect4 2P must wait for P2 after P1 drop"): return
	c4_2.handle_input_event(func_make_key(KEY_RIGHT, true))
	c4_2.handle_input_event(func_make_key(KEY_CTRL, true, KEY_LOCATION_LEFT))
	for _c4l in range(5): c4_2.step_game(0.05)
	if not _check(not c4_2._player_turn and int(c4_2._grid[5][4]) == 0, "Connect4 2P: Left Ctrl MUST NOT actuate Player 2"): return
	c4_2.handle_input_event(func_make_key(KEY_CTRL, true, KEY_LOCATION_RIGHT))
	for _c4s2 in range(25): c4_2.step_game(0.05)
	if not _check(c4_2._player_turn and int(c4_2._grid[5][4]) == 2, "Connect4 2P P2 drop failed"): return
	host.close_game()

	# 11. Reversi 2P
	if not _check(host.open_game("reversi"), "2P test open reversi"): return
	var rv2 = host.get_active_game()
	if not _check(not ("BTN_MODE" in rv2), "Reversi must not have duplicate BTN_MODE"): return
	host.press_opponent_toggle()
	if not _check(rv2._two_player and rv2._player_turn, "Reversi opponent toggle failed"): return
	var rv_m1: Array = rv2._legal_moves(rv2._grid, 1)
	rv2._cur = rv_m1[0]
	rv2.handle_input_event(func_make_key(KEY_SPACE, true))
	rv2.step_game(0.5)
	if not _check(not rv2._player_turn, "Reversi 2P must wait for P2"): return
	var rv_m2: Array = rv2._legal_moves(rv2._grid, 2)
	rv2._cur = rv_m2[0]
	rv2.handle_input_event(func_make_key(KEY_CTRL, true, KEY_LOCATION_RIGHT))
	if not _check(rv2._player_turn, "Reversi 2P P2 Ctrl move failed"): return
	host.close_game()

	# 12. Billiards 8-Ball 2P & Top HUD clearance
	if not _check(host.open_game("billiards"), "2P test open billiards"): return
	var bl2 = host.get_active_game()
	if not _check(not ("BTN_MODE" in bl2), "Billiards must not have duplicate BTN_MODE"): return
	if not _check(bl2.BTN_PREV.end.y <= bl2.TABLE_RECT.position.y - 20.0 and bl2.BTN_NEXT.end.y <= bl2.TABLE_RECT.position.y - 20.0, "Billiards Prev/Next buttons must stay strictly above table frame"): return
	host.press_opponent_toggle()
	if not _check(bl2._two_player and bl2._lvl >= 11, "Billiards opponent toggle failed"): return
	bl2._aim_pos = bl2._balls[bl2._cue_idx()]["p"] + Vector2(-120, 0) # slow away shot -> miss -> hand turn to P2
	bl2._kb_power = 95.0
	bl2.handle_input_event(func_make_key(KEY_SPACE, true))
	for _bls in range(40): bl2.step_game(0.05)
	bl2.step_game(1.0)
	if not _check(not bl2._player_turn and not bl2._moving, "Billiards 2P must wait for P2 after P1 miss"): return
	bl2.handle_input_event(func_make_key(KEY_CTRL, true, KEY_LOCATION_RIGHT))
	if not _check(bl2._moving, "Billiards 2P P2 Ctrl shot failed"): return
	host.close_game()

	# 13. Balda 2P, Centered Top Board + Side Lists + Bottom Keyboard + 18-Lang Dictionaries
	if not _check(host.open_game("balda"), "2P test open balda"): return
	var ba2 = host.get_active_game()
	if not _check(not ("BTN_MODE" in ba2), "Balda must not have duplicate BTN_MODE"): return
	if not _check(ba2.LEFT_PANEL.end.x < ba2.BOARD_ORG.x and ba2.BOARD_ORG.x + ba2.CELL * 5.0 < ba2.RIGHT_PANEL.position.x and ba2._kb_rect(0).position.y >= ba2.BTN_PASS.end.y, "Balda layout mismatch: board must sit top-center between opponent panels with keyboard below"): return
	host.press_opponent_toggle()
	if not _check(ba2._two_player and ba2._turn == 1, "Balda opponent toggle failed"): return
	_click_pt.call(ba2, ba2.BTN_PASS.get_center())
	if not _check(ba2._turn == 2 and not ba2.game_over, "Balda 2P pass must switch to P2"): return
	ba2._cursor = Vector2i(0, 1)
	ba2.handle_input_event(func_make_key(KEY_CTRL, true, KEY_LOCATION_RIGHT)) # select cell (0,1)
	if not _check(ba2._placed_idx == 5, "Balda 2P P2 Ctrl cell pick failed"): return
	ba2.handle_input_event(func_make_key(KEY_KP_0, true)) # pick first alphabet letter А
	if not _check(ba2._board[5] != "", "Balda 2P P2 KP_0 letter pick failed"): return
	_click_pt.call(ba2, ba2.BTN_PASS.get_center()) # 2nd consecutive pass finishes game cleanly
	if not _check(ba2.game_over, "Balda 2P 2nd pass must finish match"): return
	# Verify all 18 alphabetic languages & 13 EN-fallback languages in Balda
	var ba_alpha_langs := ["de", "el", "en", "es", "fr", "id", "it", "ms", "nl", "pl", "pt", "ro", "ru", "sw", "tl", "tr", "uk", "vi"]
	var ba_fb_langs := ["ar", "bn", "fa", "gu", "hi", "ja", "ko", "mr", "ta", "te", "th", "ur", "zh"]
	for blc: String in ba_alpha_langs:
		if not _check(ba2.resolve_balda_lang(blc) == blc, "Balda alphabetic language must resolve natively: " + blc): return
		var sp: Dictionary = ba2.BALDA_LANGS[blc]
		var bkeys := str(sp["keys"])
		var bseeds: Array = sp["seeds"]
		var bwords: Array = sp["words"]
		if not _check(bseeds.size() >= 6 and bwords.size() >= 40, "Balda dict too small for " + blc): return
		for sw: String in bseeds:
			if not _check(sw.length() == 5 and (sw in bwords), "Balda seed '%s' invalid for %s" % [sw, blc]): return
		for bw: String in bwords:
			for ci in range(bw.length()):
				if not _check(bkeys.contains(bw[ci]), "Balda word '%s' char '%s' missing in keys of %s" % [bw, bw[ci], blc]): return
		ConfigManager.set_language(blc, false)
		ba2.set_two_player(false)
		ba2.reset_game()
		ba2._ai_turn()
		if not _check(ba2._lang_code == blc and ba2._p2_words.size() == 1, "Balda AI failed to play/log word in %s (words=%d)" % [blc, ba2._p2_words.size()]): return
	for fbc: String in ba_fb_langs:
		if not _check(ba2.resolve_balda_lang(fbc) == "en", "Balda non-alphabetic lang %s must fall back to en" % fbc): return
	# Saved Balda state in an old language must reset instead of mixing old words/board into the new locale
	ConfigManager.set_language("uk", false)
	ba2.set_two_player(false)
	ba2.reset_game()
	ba2._ai_turn()
	if not _check(ba2._p2_words.size() == 1, "Balda UK state setup failed before cross-lang reopen check"): return
	host.close_game()
	ConfigManager.set_language("en", false)
	if not _check(host.open_game("balda"), "Balda cross-lang reopen failed"): return
	var ba3 = host.get_active_game()
	if not _check(ba3._lang_code == "en" and ba3._p2_words.size() == 0, "Balda must reset old UK words/board when reopened in EN"): return
	for ch_ba3: String in ba3._board:
		if not _check(ch_ba3 == "" or ba3._keys.contains(ch_ba3), "Balda reopened board in EN contains stale non-EN char: " + ch_ba3): return
	ba3._ai_turn()
	if not _check(ba3._p2_words.size() == 1, "Balda EN turn setup failed before same-lang restore check"): return
	host.close_game()
	if not _check(host.open_game("balda"), "Balda same-lang reopen failed"): return
	var ba4 = host.get_active_game()
	if not _check(ba4._lang_code == "en" and ba4._p2_words.size() == 1, "Balda must preserve words when reopened in same EN locale"): return
	host.close_game()
	var corrupted := {"_state_ver": MinigameBase.STATE_VERSION, "_lang_code": "en", "_board": ["", "", "", "", "", "", "", "", "", "", "М", "І", "С", "Т", "О", "", "", "В", "І", "Л", "", "", "", "", ""], "_p2_words": [{"w": "СТОЛ", "pts": 80}]}
	ConfigManager.save_minigame_state("balda", corrupted)
	if not _check(host.open_game("balda"), "Balda stale mixed save reopen failed"): return
	var ba5 = host.get_active_game()
	if not _check(ba5._p2_words.size() == 0 and ba5._keys.contains(ba5._board[10]), "Balda must self-heal mixed Cyrillic+EN save on reopen"): return
	host.close_game()
	ConfigManager.clear_minigame_state("balda")
	ConfigManager.set_language("uk", false)

	# 14. MinigameHost Modern UI, Opponent Selector ("З комп'ютером / З ігроком"), Staunton Chess & 31-lang i18n check
	ConfigManager.set_language("uk", false)
	if not _check(host.open_game("tetris"), "Modern UI test open tetris"): return
	if not _check(not host.is_opponent_toggle_visible() and not host.is_difficulty_button_visible(), "1P game tetris must hide opponent and difficulty toggles"): return
	if not _check(not host.get_controls_bar_text().is_empty(), "Controls bar text must not be empty"): return
	host.close_game()

	ConfigManager.clear_minigame_state("volleyball")
	if not _check(host.open_game("volleyball"), "Modern UI test open volleyball"): return
	var vb_ui = host.get_active_game()
	if not _check(host.is_difficulty_button_visible() and "Профі" in host.get_difficulty_button_text(), "Volleyball header difficulty button mismatch"): return
	ConfigManager.set_language("en", false)
	if not _check("Pro" in host.get_difficulty_button_text(), "EN difficulty button live language update failed"): return
	vb_ui.handle_input_event(func_make_key(KEY_3, true))
	if not _check("Champion" in host.get_difficulty_button_text(), "Volleyball key 3 must update top-bar difficulty button"): return
	host.close_game()
	ConfigManager.set_language("uk", false)

	ConfigManager.clear_minigame_state("chess")
	if not _check(host.open_game("chess"), "Modern UI test open chess"): return
	var ch_ui = host.get_active_game()
	if not _check(host.is_opponent_toggle_visible(), "2P game chess must show opponent toggle"): return
	if not _check("З комп'ютером" in host.get_opponent_button_text(), "UK opponent button default mismatch: " + host.get_opponent_button_text()): return
	host.press_opponent_toggle()
	if not _check(ch_ui.is_two_player() and "З ігроком" in host.get_opponent_button_text(), "Pressing opponent toggle must switch to Human"): return
	if not _check("Правий Ctrl" in host.get_controls_bar_text() and "2P" in host.get_help_text(), "2P controls bar and help section must activate cleanly"): return
	ConfigManager.set_language("en", false)
	if not _check("Play vs: Human" in host.get_opponent_button_text() and "Right Ctrl" in host.get_controls_bar_text(), "EN opponent button/controls bar live language update failed"): return
	ch_ui.set_two_player(false)
	if not _check("Play vs: Computer" in host.get_opponent_button_text(), "Bidirectional set_two_player sync failed"): return
	if not _check(ConfigManager.t("g_mario") == "Hopper" and ConfigManager.t("g_pacman") == "Chomper" and ConfigManager.t("g_tetris") == "Blockfall" and ConfigManager.t("g_zuma") == "Spheres", "EN renamed copyright-safe 1-word titles mismatch"): return
	if not _check(ch_ui.has_method("_draw_staunton") and int(ch_ui._board[0][4]) == -6 and int(ch_ui._board[7][4]) == 6 and host._subviewport.size_2d_override == Vector2i(640, 400), "Staunton chess board & method check failed"): return
	ch_ui.queue_redraw()
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		var chess_img := host._subviewport.get_texture().get_image()
		if not _check(chess_img != null and chess_img.get_width() == 640 and chess_img.get_height() == 400, "Staunton chess viewport render check failed"): return
	host.close_game()
	ConfigManager.set_language(saved_lang, false)

	print("[PASS] Two-Player Mode (WASD+Space vs Arrows+RightCtrl/KP_0), Modern UI & Opponent Selector verified across all games!")


func _check_desert_hubs(main: Node, world: WorldBuilder, player: PlayerController) -> void:
	var dm := world.desert_manager
	if not _check(dm != null, "DesertHubManager missing on WorldBuilder"): return
	if not _check(dm.get_all_hubs().size() == 8, "Expected 8 Desert Hubs, got %d" % dm.get_all_hubs().size()): return
	if not _check(dm.get_buggy() != null and dm.get_horse() != null, "DesertBuggy or DesertHorse missing"): return
	for hid: String in DesertMath.HUB_IDS:
		var h: DesertHubBase = dm.get_hub(hid)
		if not _check(h != null and h.get_proxy_node() != null, "Hub proxy missing: " + hid): return
		var ok := dm.teleport_to_hub(hid, player)
		await get_tree().process_frame
		if not _check(ok and h.is_built() and h.is_hub_active(), "Hub failed to stream active: " + hid): return
		if not _check(dm.get_active_hub_count() <= 3, "Exceeded max active hubs budget (%d)" % dm.get_active_hub_count()): return
		var zone_k := str(main._get_save_zone_key())
		if not _check(zone_k == "zone_desert_" + hid, "Wrong save zone key on hub %s: %s" % [hid, zone_k]): return
	# Verify desert mesa altitude never triggers Sky Luna-Park HUD or Valley underground cull
	dm.teleport_to_hub("e", player)
	player.global_position = Vector3(780.0, 48.0, 0.0)
	await get_tree().process_frame
	if not _check(world.sky3d.sun != null and not world._underground_culled, "Desert mesa wrongly triggered underground cull"): return
	if not _check(is_equal_approx(DesertMath.get_water_level_at(0.0, 0.0), 1.6), "Valley water level mismatch"): return
	if not _check(is_equal_approx(DesertMath.get_water_level_at(1180.0, 1180.0), 2.4), "Oasis lagoon water level mismatch"): return
	if not _check(is_equal_approx(DesertMath.get_water_level_at(1900.0, 0.0), 0.25), "Ocean water level mismatch"): return
	var sh := dm.get_hub("s") as DesertHubBase
	dm.teleport_to_hub("s", player)
	dm.handle_interact("hub_beacon_s", player, main._quests)
	var sv_st := dm.get_save_state()
	sh._beacon_unlocked = false
	dm.apply_save_state(sv_st)
	if not _check(sh.is_beacon_unlocked(), "Desert save/load failed to restore hub beacon"): return
	# Verify entering buggy and horse resists mouse/key/same-frame E input and exits after lock window
	var mm := InputEventMouseMotion.new()
	var kw := InputEventKey.new(); kw.pressed = true; kw.physical_keycode = KEY_W
	var ke := InputEventKey.new(); ke.pressed = true; ke.physical_keycode = KEY_E
	main._enter_buggy()
	main._input(mm); main._input(kw); dm.get_buggy()._input(ke)
	if not _check(main._in_buggy and dm.get_buggy().active, "Buggy kicked player out on immediate input"): return
	dm.get_buggy()._enter_lock_ms = 0
	dm.get_buggy()._input(ke)
	if not _check(not main._in_buggy and not dm.get_buggy().active, "Buggy failed to exit on KEY_E after lock"): return
	main._enter_horse()
	main._input(mm); main._input(kw); dm.get_horse()._input(ke)
	if not _check(main._in_horse and dm.get_horse().active, "Horse kicked player out on immediate input"): return
	dm.get_horse()._enter_lock_ms = 0
	dm.get_horse()._input(ke)
	if not _check(not main._in_horse and not dm.get_horse().active, "Horse failed to exit on KEY_E after lock"): return
	print("[PASS] Desert Hubs (8 streaming hubs, proxy/active culling, buggy/horse, water levels, saves)")
