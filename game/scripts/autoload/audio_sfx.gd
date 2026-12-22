extends Node

# Procedural stereo audio engine:
# - SFX channel: retro arcade SFX, 3D-panned wildlife/world events, footsteps, thunder
# - Ambient channel: wind gusts, rain drops, lakeside waves, indoor acoustic hush
# - Music channel: warm casino lounge chords indoors, distinct retro motifs per mini-game

const SAMPLE_RATE := 22050.0

var _sfx_player: AudioStreamPlayer
var _sfx_playback: AudioStreamGeneratorPlayback
var _ambient_player: AudioStreamPlayer
var _ambient_playback: AudioStreamGeneratorPlayback
var _music_player: AudioStreamPlayer
var _music_playback: AudioStreamGeneratorPlayback
var _race_player: AudioStreamPlayer
var _race_playback: AudioStreamGeneratorPlayback

var _active_tones: Array[Dictionary] = []
var _noise_seed: int = 12345
var _lp_wind: float = 0.0
var _lp_water: float = 0.0
var _lp_rain: float = 0.0
var _wave_lfo: float = 0.0
var _drop_env: float = 0.0
var _drop_phase: float = 0.0
var _drop_freq: float = 900.0

var _ambient_rain: float = 0.0
var _ambient_wind: float = 0.2
var _ambient_indoors: float = 1.0
var _ambient_water: float = 0.0
var _ambient_roulette: float = 0.0
var _roulette_tick_t: float = 0.0

var _race_active: bool = false
var _race_in_car: bool = false
var _race_speed: float = 0.0
var _race_throttle: float = 0.0
var _race_boost: bool = false
var _race_airborne: bool = false
var _race_rivals_audio: Array[Dictionary] = []
var _eng_p1: float = 0.0
var _eng_p2: float = 0.0
var _eng_sub: float = 0.0
var _turbo_p: float = 0.0
var _eng_lp: float = 0.0
var _race_wind_lp: float = 0.0
var _rival_phases: Array[float] = [0.0, 0.0, 0.0, 0.0]

var _music_mode: String = "menu" # "menu", "casino", "forest", "minigame"
var _music_game_id: String = ""
var _music_step: int = 0
var _music_timer: float = 0.0
var _music_notes: Array[Dictionary] = []
var _waka_toggle: bool = false
var _boot_muted: bool = false

# Pre-allocated audio buffers & scratch arrays for batch push_buffer() (zero per-frame allocations)
var _buf_sfx: PackedVector2Array = PackedVector2Array()
var _buf_ambient: PackedVector2Array = PackedVector2Array()
var _buf_music: PackedVector2Array = PackedVector2Array()
var _buf_race: PackedVector2Array = PackedVector2Array()
var _buf_silence: PackedVector2Array = PackedVector2Array()
var _r_freqs: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _r_gains: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _r_pans: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])


func set_boot_muted(muted: bool) -> void:
	_boot_muted = muted


func _exit_tree() -> void:
	for p: AudioStreamPlayer in [_sfx_player, _ambient_player, _music_player, _race_player]:
		if is_instance_valid(p):
			p.stop()
	_sfx_playback = null
	_ambient_playback = null
	_music_playback = null
	_race_playback = null
	_active_tones.clear()
	_music_notes.clear()
	_race_rivals_audio.clear()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless":
		return
	_sfx_playback = _make_stream(-3.0, 0.16, true)
	_ambient_playback = _make_stream(-9.0, 0.25, false)
	_music_playback = _make_stream(-16.0, 0.25, false, true)
	var r_gen := AudioStreamGenerator.new()
	r_gen.mix_rate = SAMPLE_RATE
	r_gen.buffer_length = 0.12
	_race_player = AudioStreamPlayer.new()
	_race_player.stream = r_gen
	_race_player.volume_db = -7.0
	_race_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_race_player)
	_race_player.play()
	_race_playback = _race_player.get_stream_playback() as AudioStreamGeneratorPlayback


func _make_stream(vol_db: float, buf_len: float, is_sfx: bool, is_music: bool = false) -> AudioStreamGeneratorPlayback:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = SAMPLE_RATE
	gen.buffer_length = buf_len
	var player := AudioStreamPlayer.new()
	player.stream = gen
	player.volume_db = vol_db
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	player.play()
	if is_sfx:
		_sfx_player = player
	elif is_music:
		_music_player = player
	else:
		_ambient_player = player
	return player.get_stream_playback() as AudioStreamGeneratorPlayback


func set_ambient_state(rain: float, wind: float, indoors: float, water_prox: float = 0.0, roulette_prox: float = 0.0) -> void:
	_ambient_rain = clampf(rain, 0.0, 1.0)
	_ambient_wind = clampf(wind, 0.0, 1.0)
	_ambient_indoors = clampf(indoors, 0.0, 1.0)
	_ambient_water = clampf(water_prox, 0.0, 1.0)
	_ambient_roulette = clampf(roulette_prox, 0.0, 1.0)


func set_race_audio_state(active: bool, in_car: bool = false, speed: float = 0.0, throttle: float = 0.0, boosting: bool = false, airborne: bool = false, rivals_info: Array = []) -> void:
	_race_active = active
	_race_in_car = in_car
	_race_speed = speed
	_race_throttle = clampf(throttle, 0.0, 1.0)
	_race_boost = boosting
	_race_airborne = airborne
	_race_rivals_audio.clear()
	for item in rivals_info:
		if item is Dictionary:
			_race_rivals_audio.append(item)


func play_car_bump(intensity: float = 0.6, pan: float = 0.0) -> void:
	var v := clampf(intensity, 0.2, 1.0)
	play_tone(125.0, 0.13, "noise", 48.0, 0.28 * v, pan)
	play_tone(92.0, 0.10, "triangle", 42.0, 0.22 * v, pan, 0.01)


func set_music_mode(mode: String, game_id: String = "") -> void:
	if _music_mode == mode and _music_game_id == game_id:
		return
	_music_mode = mode
	_music_game_id = game_id
	_music_step = 0
	_music_timer = 0.0
	_music_notes.clear()


func play_tone(freq: float, duration: float = 0.12, wave: String = "square", slide_to: float = -1.0, vol: float = 0.25, pan: float = 0.0, delay: float = 0.0) -> void:
	if _sfx_playback == null:
		return
	if _active_tones.size() > 40:
		_active_tones.remove_at(0)
	_active_tones.append({
		"freq": maxf(freq, 20.0),
		"end_freq": maxf(freq if slide_to < 0.0 else slide_to, 20.0),
		"dur": maxf(duration, 0.02),
		"t": -maxf(delay, 0.0),
		"phase": 0.0,
		"wave": wave,
		"vol": clampf(vol, 0.0, 1.0),
		"pan": clampf(pan, -1.0, 1.0)
	})


# --- UI & Portal ---
func play_ui_click() -> void:
	play_tone(640.0, 0.05, "sine", 920.0, 0.18)


func play_switch() -> void:
	play_tone(1200.0, 0.03, "square", 700.0, 0.14)


func play_hover_painting() -> void:
	play_tone(784.0, 0.09, "sine", 1046.0, 0.08)


func play_portal_dive() -> void:
	play_tone(220.0, 0.52, "sine", 880.0, 0.24)
	play_tone(330.0, 0.52, "triangle", 1320.0, 0.18, 0.0, 0.04)
	play_tone(523.0, 0.35, "sine", 1046.0, 0.12, 0.0, 0.18)


func play_portal_exit() -> void:
	play_tone(780.0, 0.38, "sine", 240.0, 0.22)
	play_tone(520.0, 0.30, "triangle", 190.0, 0.14, 0.0, 0.05)


# --- World & Wildlife ---
func play_step(surface: String) -> void:
	match surface:
		"carpet":
			play_tone(95.0, 0.045, "noise", 60.0, 0.08)
		"water":
			# Layered splash + bubbly droplets so wading in water sounds unmistakably wet
			play_tone(640.0, 0.16, "noise", 220.0, 0.34)
			play_tone(290.0, 0.11, "sine", 740.0, 0.16, -0.25, 0.02)
			play_tone(420.0, 0.09, "triangle", 980.0, 0.14, 0.25, 0.06)
		"stone":
			play_tone(210.0, 0.045, "noise", 120.0, 0.12)
		"sand":
			play_tone(145.0, 0.075, "noise", 85.0, 0.10)
		"wood":
			play_tone(175.0, 0.048, "triangle", 95.0, 0.13)
		"crystal":
			play_tone(980.0, 0.065, "sine", 1320.0, 0.11)
		_:
			play_tone(165.0, 0.055, "noise", 95.0, 0.12)


func play_player_jump() -> void:
	play_tone(160.0, 0.10, "sine", 290.0, 0.13)


func play_player_land(in_water: bool = false) -> void:
	if in_water:
		play_tone(560.0, 0.22, "noise", 140.0, 0.38)
		play_tone(240.0, 0.14, "sine", 620.0, 0.18, 0.0, 0.03)
	else:
		play_tone(110.0, 0.08, "noise", 55.0, 0.16)


func play_pipe_warp() -> void:
	play_tone(440.0, 0.09, "square", 180.0, 0.18, 0.0, 0.0)
	play_tone(392.0, 0.09, "square", 150.0, 0.18, 0.0, 0.11)
	play_tone(349.0, 0.12, "square", 110.0, 0.18, 0.0, 0.22)


func play_boost_whoosh() -> void:
	play_tone(220.0, 0.28, "saw", 760.0, 0.20)
	play_tone(480.0, 0.22, "noise", 980.0, 0.18, 0.0, 0.03)


func play_slot_spin() -> void:
	for i: int in range(5):
		play_tone(520.0 + float(i) * 95.0, 0.055, "square", 660.0 + float(i) * 80.0, 0.12, 0.0, float(i) * 0.07)


func play_boing_launch() -> void:
	play_tone(180.0, 0.34, "sine", 820.0, 0.24)
	play_tone(260.0, 0.28, "triangle", 1100.0, 0.16, 0.0, 0.04)


func play_cloud_jump() -> void:
	play_tone(260.0, 0.26, "sine", 780.0, 0.22)
	play_tone(520.0, 0.20, "triangle", 1140.0, 0.13, 0.0, 0.03)


func play_cloud_bonus(combo: int = 1) -> void:
	var k := clampf(1.0 + float(maxi(0, combo - 1)) * 0.11, 1.0, 1.55)
	play_tone(587.3 * k, 0.08, "triangle", 659.3 * k, 0.16, 0.0, 0.0)
	play_tone(880.0 * k, 0.14, "sine", 1174.7 * k, 0.18, 0.0, 0.07)


func play_burner_whoosh() -> void:
	play_tone(95.0, 0.55, "noise", 190.0, 0.30, 0.0, 0.0)
	play_tone(140.0, 0.42, "saw", 240.0, 0.14, 0.0, 0.04)


func play_hoop_boost() -> void:
	play_tone(392.0, 0.12, "triangle", 784.0, 0.22, 0.0, 0.0)
	play_tone(587.3, 0.14, "sine", 1174.7, 0.22, 0.0, 0.05)
	play_tone(784.0, 0.22, "sine", 1568.0, 0.20, 0.0, 0.10)


func play_sky_bell(combo: int = 1) -> void:
	var k := clampf(1.0 + float(maxi(0, combo - 1)) * 0.08, 1.0, 1.45)
	play_tone(1046.5 * k, 0.38, "sine", 1042.0 * k, 0.24, 0.0, 0.0)
	play_tone(1568.0 * k, 0.28, "triangle", 1564.0 * k, 0.16, 0.0, 0.01)
	play_tone(2093.0 * k, 0.22, "sine", 2090.0 * k, 0.11, 0.0, 0.02)


func play_firework_burst() -> void:
	play_tone(190.0, 0.24, "sine", 740.0, 0.20, 0.0, 0.0)
	play_tone(320.0, 0.30, "noise", 95.0, 0.32, 0.0, 0.22)
	play_tone(880.0, 0.14, "triangle", 1320.0, 0.16, 0.0, 0.24)
	play_tone(1174.7, 0.18, "sine", 1760.0, 0.16, 0.0, 0.30)


func play_checkpoint_chime() -> void:
	play_tone(523.2, 0.11, "triangle", 523.2, 0.20, 0.0, 0.0)
	play_tone(659.2, 0.11, "triangle", 659.2, 0.20, 0.0, 0.09)
	play_tone(784.0, 0.12, "triangle", 784.0, 0.22, 0.0, 0.18)
	play_tone(1046.5, 0.32, "sine", 1046.5, 0.24, 0.0, 0.27)


func play_race_lap() -> void:
	play_tone(523.2, 0.10, "triangle", 523.2, 0.18, 0.0, 0.0)
	play_tone(659.2, 0.10, "triangle", 659.2, 0.18, 0.0, 0.10)
	play_tone(784.0, 0.18, "triangle", 1046.5, 0.22, 0.0, 0.20)


func play_countdown_beep(is_go: bool = false) -> void:
	if is_go:
		play_tone(880.0, 0.26, "saw", 987.7, 0.24, 0.0, 0.0)
		play_tone(1318.5, 0.34, "triangle", 1567.9, 0.22, 0.0, 0.02)
	else:
		play_tone(440.0, 0.16, "triangle", 440.0, 0.20, 0.0, 0.0)
		play_tone(220.0, 0.12, "sine", 220.0, 0.12, 0.0, 0.0)


func play_race_finish() -> void:
	var fan := [523.2, 659.2, 784.0, 1046.5, 1318.5]
	for idx: int in range(fan.size()):
		play_tone(fan[idx], 0.14 if idx < 4 else 0.42, "triangle", fan[idx] * 1.01, 0.22, 0.0, float(idx) * 0.09)


func play_bird_song(pan: float = 0.0) -> void:
	var f0 := randf_range(1750.0, 2650.0)
	play_tone(f0, 0.075, "sine", f0 * 1.32, 0.11, pan, 0.0)
	play_tone(f0 * 1.25, 0.065, "sine", f0 * 0.95, 0.10, pan, 0.09)
	play_tone(f0 * 1.08, 0.09, "sine", f0 * 1.45, 0.10, pan, 0.18)


func play_duck_call(pan: float = 0.0) -> void:
	play_tone(420.0, 0.10, "saw", 310.0, 0.10, pan, 0.0)
	play_tone(390.0, 0.11, "saw", 285.0, 0.09, pan, 0.14)


func play_hawk_cry(pan: float = 0.0) -> void:
	play_tone(1950.0, 0.36, "saw", 1180.0, 0.09, pan)


func play_animal_rustle(pan: float = 0.0) -> void:
	play_tone(320.0, 0.14, "noise", 160.0, 0.14, pan)


func play_foliage_rustle(pan: float = 0.0) -> void:
	play_tone(420.0, 0.09, "noise", 220.0, 0.055, pan)


func play_thunder() -> void:
	play_tone(140.0, 0.22, "noise", 45.0, 0.38)
	play_tone(72.0, 1.45, "noise", 28.0, 0.32, 0.0, 0.12)
	play_tone(54.0, 1.60, "triangle", 34.0, 0.14, 0.0, 0.15)


# --- Classic Mini-Game SFX ---
func play_jump() -> void:
	play_tone(290.0, 0.14, "square", 640.0, 0.18)


func play_coin() -> void:
	play_tone(988.0, 0.06, "square", 988.0, 0.17, 0.0, 0.0)
	play_tone(1319.0, 0.16, "square", 1319.0, 0.17, 0.0, 0.06)


func play_stomp() -> void:
	play_tone(340.0, 0.09, "square", 110.0, 0.22)
	play_tone(240.0, 0.08, "triangle", 480.0, 0.14, 0.0, 0.05)


func play_brick_bump() -> void:
	play_tone(180.0, 0.08, "square", 120.0, 0.18)


func play_hit() -> void:
	play_tone(190.0, 0.18, "noise", 65.0, 0.26)
	play_tone(140.0, 0.16, "saw", 60.0, 0.16)


func play_goal() -> void:
	play_tone(523.0, 0.09, "triangle", 523.0, 0.22, 0.0, 0.0)
	play_tone(659.0, 0.09, "triangle", 659.0, 0.22, 0.0, 0.09)
	play_tone(784.0, 0.22, "triangle", 1046.0, 0.24, 0.0, 0.18)


func play_fanfare() -> void:
	var notes := [523.0, 659.0, 784.0, 1046.0]
	for idx in range(notes.size()):
		play_tone(notes[idx], 0.13 if idx < 3 else 0.34, "square", notes[idx], 0.18, 0.0, float(idx) * 0.10)


func play_tetris_move() -> void:
	play_tone(380.0, 0.028, "triangle", 420.0, 0.10)


func play_tetris_rotate() -> void:
	play_tone(520.0, 0.05, "square", 720.0, 0.14)


func play_tetris_drop() -> void:
	play_tone(160.0, 0.07, "triangle", 75.0, 0.22)


func play_tetris_clear(lines: int) -> void:
	for i in range(mini(lines, 4)):
		play_tone(440.0 * pow(1.22, i), 0.14, "square", 660.0 * pow(1.22, i), 0.18, 0.0, float(i) * 0.05)


func play_bomb_place() -> void:
	play_tone(240.0, 0.08, "triangle", 140.0, 0.18)


func play_explosion() -> void:
	play_tone(180.0, 0.36, "noise", 38.0, 0.34)
	play_tone(95.0, 0.28, "saw", 32.0, 0.22)


func play_powerup() -> void:
	play_tone(587.0, 0.07, "triangle", 784.0, 0.18, 0.0, 0.0)
	play_tone(880.0, 0.14, "triangle", 1175.0, 0.18, 0.0, 0.07)


func play_kick() -> void:
	play_tone(150.0, 0.09, "triangle", 65.0, 0.26)
	play_tone(240.0, 0.05, "noise", 110.0, 0.14)


func play_whistle() -> void:
	play_tone(2350.0, 0.16, "sine", 2520.0, 0.15, 0.0, 0.0)
	play_tone(2480.0, 0.22, "sine", 2280.0, 0.14, 0.0, 0.18)


func play_paddle_hit(pitch_shift: float = 0.0) -> void:
	play_tone(460.0 + pitch_shift * 140.0, 0.055, "square", 540.0 + pitch_shift * 140.0, 0.16)


func play_brick_break() -> void:
	play_tone(680.0, 0.07, "square", 440.0, 0.18)
	play_tone(320.0, 0.06, "noise", 180.0, 0.12)


func play_card_flip() -> void:
	play_tone(520.0, 0.035, "noise", 820.0, 0.14)
	play_tone(360.0, 0.03, "triangle", 480.0, 0.10, 0.0, 0.01)


func play_laser() -> void:
	play_tone(960.0, 0.08, "saw", 320.0, 0.15)


func play_enemy_pew() -> void:
	play_tone(420.0, 0.09, "triangle", 180.0, 0.10)


func play_waka() -> void:
	_waka_toggle = not _waka_toggle
	var f1 := 480.0 if _waka_toggle else 340.0
	var f2 := 310.0 if _waka_toggle else 520.0
	play_tone(f1, 0.055, "triangle", f2, 0.11)


func play_ricochet() -> void:
	play_tone(1250.0, 0.08, "triangle", 760.0, 0.16)


func play_tile_merge(val: int = 8) -> void:
	var base := clampf(320.0 + log(maxf(float(val), 2.0)) / log(2.0) * 55.0, 360.0, 1100.0)
	play_tone(base, 0.08, "triangle", base * 1.25, 0.18)


func play_marble_pop(combo: int = 1) -> void:
	var f := clampf(440.0 + float(combo) * 110.0, 440.0, 1280.0)
	play_tone(f, 0.09, "sine", f * 1.5, 0.22)
	play_tone(f * 1.25, 0.07, "triangle", f * 1.8, 0.15, 0.0, 0.04)


func play_puzzle_snap() -> void:
	play_tone(587.3, 0.07, "triangle", 880.0, 0.20)
	play_tone(880.0, 0.11, "sine", 1174.6, 0.18, 0.0, 0.06)


func play_horror_drip(pan: float = 0.0, pitch_scale: float = 1.0) -> void:
	var ps := clampf(pitch_scale, 0.72, 1.42)
	play_tone(880.0 * ps, 0.055, "sine", 1480.0 * ps, 0.17, pan)
	play_tone(610.0 * ps, 0.11, "sine", 380.0 * ps, 0.075, clampf(pan * 0.65, -1.0, 1.0), 0.055)
	play_tone(920.0 * ps, 0.08, "sine", 1320.0 * ps, 0.04, clampf(-pan * 0.4, -1.0, 1.0), 0.19)


func play_horror_dread(pan: float = 0.0, kind: int = 0) -> void:
	if kind == 0:
		# Distant stone scrape & sub-bass cave groan
		play_tone(58.0, 0.95, "saw", 38.0, 0.22, pan * 0.5)
		play_tone(310.0, 0.65, "noise", 160.0, 0.11, pan, 0.08)
	elif kind == 1:
		# Chilling breath rasp right behind the player
		play_tone(960.0, 0.70, "noise", 290.0, 0.14, pan)
		play_tone(72.0, 0.85, "triangle", 46.0, 0.16, 0.0, 0.04)
	else:
		# Eerie metallic knock echoing far away in lower catacombs
		play_tone(185.0, 0.16, "triangle", 120.0, 0.20, pan)
		play_tone(180.0, 0.14, "sine", 110.0, 0.10, -pan * 0.5, 0.24)
		play_tone(175.0, 0.12, "sine", 98.0, 0.05, pan * 0.3, 0.48)


func play_horror_flicker(pan: float = 0.0) -> void:
	play_tone(120.0, 0.055, "saw", 60.0, 0.12, pan)
	play_tone(2400.0, 0.03, "noise", 900.0, 0.09, pan, 0.01)


func play_horror_monster(pan: float = 0.0, intensity: float = 0.6) -> void:
	var v := clampf(intensity, 0.25, 1.0)
	play_tone(96.0, 0.54, "saw", 44.0, 0.28 * v, pan)
	play_tone(142.0, 0.46, "noise", 68.0, 0.22 * v, pan, 0.03)
	play_tone(218.0, 0.30, "square", 112.0, 0.11 * v, pan, 0.05)


func play_horror_footstep(pan: float = 0.0, intensity: float = 0.5) -> void:
	var v := clampf(intensity, 0.15, 1.0)
	play_tone(78.0, 0.14, "triangle", 36.0, 0.26 * v, pan)
	play_tone(240.0, 0.10, "noise", 85.0, 0.16 * v, pan, 0.01)


func play_horror_heartbeat(intensity: float = 0.6) -> void:
	var v := clampf(intensity, 0.2, 1.0)
	play_tone(62.0, 0.12, "sine", 42.0, 0.30 * v, 0.0, 0.0)
	play_tone(52.0, 0.14, "sine", 34.0, 0.24 * v, 0.0, 0.16)


func play_horror_whisper(pan: float = 0.0) -> void:
	play_tone(820.0, 0.55, "noise", 360.0, 0.10, pan, 0.0)
	play_tone(1280.0, 0.35, "sine", 940.0, 0.06, pan, 0.08)


func play_horror_clue() -> void:
	play_tone(587.3, 0.12, "sine", 740.0, 0.16, 0.0, 0.0)
	play_tone(880.0, 0.18, "triangle", 1174.6, 0.14, 0.0, 0.06)


func play_horror_curio(is_curse: bool = false) -> void:
	if is_curse:
		play_tone(132.0, 0.45, "saw", 52.0, 0.26, 0.0, 0.0)
		play_tone(440.0, 0.30, "square", 210.0, 0.16, -0.3, 0.05)
	else:
		play_tone(523.3, 0.10, "triangle", 659.3, 0.20, 0.0, 0.0)
		play_tone(784.0, 0.22, "sine", 1046.5, 0.20, 0.0, 0.09)


func play_horror_teleport() -> void:
	play_tone(140.0, 0.38, "saw", 520.0, 0.22, -0.3)
	play_tone(480.0, 0.42, "sine", 95.0, 0.22, 0.3, 0.04)


func play_paint_splat() -> void:
	play_tone(560.0, 0.075, "noise", 190.0, 0.22)
	play_tone(290.0, 0.09, "sine", 540.0, 0.14, 0.0, 0.015)


func play_horror_scare() -> void:
	play_tone(88.0, 0.55, "saw", 48.0, 0.32, 0.0)
	play_tone(622.2, 0.45, "square", 311.1, 0.22, -0.4, 0.01)
	play_tone(659.3, 0.45, "saw", 293.7, 0.22, 0.4, 0.01)


func play_intro_fanfare() -> void:
	# Warm Emerald-Gold Casino Lounge Chord + Shimmer Arpeggio
	play_tone(130.8, 1.35, "triangle", 130.8, 0.18, 0.0, 0.02)
	play_tone(261.6, 1.15, "sine", 261.6, 0.14, -0.35, 0.08)
	play_tone(329.6, 1.10, "sine", 329.6, 0.14, 0.35, 0.16)
	play_tone(392.0, 1.05, "triangle", 392.0, 0.13, -0.2, 0.24)
	play_tone(493.9, 1.00, "sine", 493.9, 0.12, 0.2, 0.34)
	play_tone(523.3, 1.10, "triangle", 523.3, 0.15, 0.0, 0.48)
	play_tone(659.3, 0.90, "sine", 659.3, 0.13, 0.0, 0.62)


func _flush_silence(pb: AudioStreamGeneratorPlayback) -> void:
	if pb == null:
		return
	var av := pb.get_frames_available()
	if av <= 0:
		return
	if _buf_silence.size() != av:
		_buf_silence.resize(av)
		_buf_silence.fill(Vector2.ZERO)
	pb.push_buffer(_buf_silence)


func _process(delta: float) -> void:
	if _sfx_playback == null:
		return
	if _boot_muted:
		_flush_silence(_sfx_playback)
		_flush_silence(_ambient_playback)
		_flush_silence(_music_playback)
		_flush_silence(_race_playback)
		return
	var safe_delta := minf(delta, 0.1)
	_fill_sfx_buffer()
	_fill_ambient_buffer(safe_delta)
	_fill_music_buffer(safe_delta)
	_fill_race_buffer()


func _next_noise() -> float:
	_noise_seed = (_noise_seed * 1103515245 + 12345) & 0x7fffffff
	return float(_noise_seed % 20000) / 10000.0 - 1.0


func _sample_wave(wave: String, phase: float) -> float:
	match wave:
		"square":
			return 1.0 if phase < 0.5 else -1.0
		"triangle":
			return 4.0 * absf(phase - 0.5) - 1.0
		"saw":
			return 2.0 * phase - 1.0
		"noise":
			return _next_noise()
		_:
			return sin(phase * TAU)


func _fill_sfx_buffer() -> void:
	if _active_tones.is_empty():
		_flush_silence(_sfx_playback)
		return
	var frames := _sfx_playback.get_frames_available()
	if frames <= 0:
		return
	if _buf_sfx.size() != frames:
		_buf_sfx.resize(frames)
	var dt := 1.0 / SAMPLE_RATE
	for i in range(frames):
		var mix_l := 0.0
		var mix_r := 0.0
		for j in range(_active_tones.size() - 1, -1, -1):
			var tone: Dictionary = _active_tones[j]
			var t := float(tone["t"])
			if t < 0.0:
				tone["t"] = t + dt
				continue
			var dur := float(tone["dur"])
			if t >= dur:
				_active_tones.remove_at(j)
				continue
			var u := t / dur
			var freq := lerpf(float(tone["freq"]), float(tone["end_freq"]), u)
			var env := (1.0 - u) * minf(t / 0.006, 1.0)
			var phase := float(tone["phase"]) + freq * dt
			tone["phase"] = fmod(phase, 1.0)
			tone["t"] = t + dt
			var s := _sample_wave(str(tone["wave"]), phase) * env * float(tone["vol"])
			var pan := float(tone["pan"])
			mix_l += s * clampf(1.0 - maxf(pan, 0.0), 0.25, 1.0)
			mix_r += s * clampf(1.0 + minf(pan, 0.0), 0.25, 1.0)
		_buf_sfx[i] = Vector2(clampf(mix_l, -0.85, 0.85), clampf(mix_r, -0.85, 0.85))
	_sfx_playback.push_buffer(_buf_sfx)


func _fill_race_buffer() -> void:
	if _race_playback == null:
		return
	if not _race_active or (get_tree() and get_tree().paused):
		_flush_silence(_race_playback)
		return
	var frames := _race_playback.get_frames_available()
	if frames <= 0:
		return
	if _buf_race.size() != frames:
		_buf_race.resize(frames)
	var dt := 1.0 / SAMPLE_RATE
	var norm_spd := clampf(absf(_race_speed) / 66.0, 0.0, 1.0)
	var gear_cycle := fmod(norm_spd * 5.4, 1.0)
	var rpm := clampf(0.18 + norm_spd * 0.56 + gear_cycle * 0.20 + _race_throttle * 0.14 + (0.16 if _race_boost else 0.0), 0.16, 1.0)
	var eng_freq := lerpf(46.0, 188.0, rpm)
	var turbo_freq := lerpf(420.0, 960.0, rpm)
	var eng_gain := (0.14 + _race_throttle * 0.09 + norm_spd * 0.12 + (0.10 if _race_boost else 0.0)) if _race_in_car else 0.0
	var tire_gain := (norm_spd * (0.04 if _race_airborne else 0.12) + (0.11 if _race_boost else 0.0)) if _race_in_car else 0.0

	var riv_count := mini(_race_rivals_audio.size(), _rival_phases.size())
	if _r_freqs.size() < riv_count:
		_r_freqs.resize(riv_count)
		_r_gains.resize(riv_count)
		_r_pans.resize(riv_count)
	for ri: int in range(riv_count):
		var rv: Dictionary = _race_rivals_audio[ri]
		var rg := clampf(float(rv.get("gain", 0.0)), 0.0, 1.0)
		_r_gains[ri] = rg * 0.34
		_r_pans[ri] = clampf(float(rv.get("pan", 0.0)), -1.0, 1.0)
		var rs := clampf(absf(float(rv.get("speed", 0.0))) / 66.0, 0.0, 1.0)
		var r_rpm := clampf(0.20 + rs * 0.65 + fmod(rs * 5.0, 1.0) * 0.15, 0.18, 1.0)
		var doppler := clampf(1.0 - float(rv.get("rel_speed", 0.0)) * 0.0045, 0.82, 1.20)
		_r_freqs[ri] = lerpf(48.0, 184.0, r_rpm) * doppler * (0.93 + float(ri) * 0.045)

	for i: int in range(frames):
		var own_l := 0.0
		var own_r := 0.0
		if _race_in_car:
			_eng_p1 = fmod(_eng_p1 + eng_freq * dt, 1.0)
			_eng_p2 = fmod(_eng_p2 + eng_freq * 2.0 * dt, 1.0)
			_eng_sub = fmod(_eng_sub + eng_freq * 0.5 * dt, 1.0)
			var raw_eng := sin(_eng_sub * TAU) * 0.42 + _sample_wave("saw", _eng_p1) * 0.34 + _sample_wave("triangle", _eng_p2) * 0.24
			_eng_lp = lerpf(_eng_lp, raw_eng, 0.18 + norm_spd * 0.16)
			var own_s := _eng_lp * eng_gain
			if _race_boost:
				_turbo_p = fmod(_turbo_p + turbo_freq * dt, 1.0)
				own_s += sin(_turbo_p * TAU) * 0.11
			var n := _next_noise()
			_race_wind_lp = lerpf(_race_wind_lp, n, 0.14 if _race_airborne else (0.10 + norm_spd * 0.12))
			own_s += _race_wind_lp * tire_gain
			own_l = own_s
			own_r = own_s

		var riv_l := 0.0
		var riv_r := 0.0
		for ri: int in range(riv_count):
			if _r_gains[ri] <= 0.002:
				continue
			var rp := fmod(_rival_phases[ri] + _r_freqs[ri] * dt, 1.0)
			_rival_phases[ri] = rp
			var r_wave := (sin(rp * TAU) * 0.46 + _sample_wave("saw", rp) * 0.32 + sin(fmod(rp * 2.0, 1.0) * TAU) * 0.22) * _r_gains[ri]
			var pan := _r_pans[ri]
			riv_l += r_wave * clampf(1.0 - maxf(pan, 0.0), 0.18, 1.0)
			riv_r += r_wave * clampf(1.0 + minf(pan, 0.0), 0.18, 1.0)

		_buf_race[i] = Vector2(clampf(own_l + riv_l, -0.82, 0.82), clampf(own_r + riv_r, -0.82, 0.82))
	_race_playback.push_buffer(_buf_race)


func _fill_ambient_buffer(delta: float) -> void:
	if _ambient_playback == null:
		return
	if get_tree() and get_tree().paused:
		_flush_silence(_ambient_playback)
		return
	# Roulette wheel subtle wooden tick when standing close to the casino table
	if _ambient_roulette > 0.15 and _music_mode != "menu" and _music_mode != "minigame":
		_roulette_tick_t -= delta
		if _roulette_tick_t <= 0.0:
			_roulette_tick_t = randf_range(0.14, 0.24)
			play_tone(1450.0, 0.015, "triangle", 900.0, 0.045 * _ambient_roulette)

	var frames := _ambient_playback.get_frames_available()
	if frames <= 0:
		return
	if _buf_ambient.size() != frames:
		_buf_ambient.resize(frames)
	var dt := 1.0 / SAMPLE_RATE
	var outdoors := 1.0 - _ambient_indoors * 0.72
	var wind_gain := (0.05 + _ambient_wind * 0.22) * outdoors
	var rain_gain := _ambient_rain * 0.28 * outdoors
	var water_gain := _ambient_water * 0.22 * (1.0 - _ambient_indoors * 0.5)

	for i in range(frames):
		_wave_lfo += dt * 0.28
		var n1 := _next_noise()
		var n2 := _next_noise()
		_lp_wind = lerpf(_lp_wind, n1, 0.025)
		_lp_water = lerpf(_lp_water, n2, 0.055)
		_lp_rain = lerpf(_lp_rain, n1, 0.30)

		var wave_mod := 0.45 + 0.55 * sin(_wave_lfo * TAU)
		var rain_drop := 0.0
		if _ambient_rain > 0.2 and _drop_env <= 0.001 and randf() < 0.0018 * _ambient_rain:
			_drop_env = 0.09
			_drop_freq = randf_range(650.0, 1450.0)
		if _drop_env > 0.001:
			_drop_phase = fmod(_drop_phase + _drop_freq * dt, 1.0)
			rain_drop = sin(_drop_phase * TAU) * _drop_env * outdoors
			_drop_env *= 0.992

		var s_l := _lp_wind * wind_gain + _lp_rain * rain_gain + _lp_water * water_gain * wave_mod + rain_drop
		var s_r := (_lp_wind * 0.85 + _lp_water * 0.15) * wind_gain + _lp_rain * rain_gain * 0.95 + _lp_water * water_gain * wave_mod - rain_drop * 0.7
		_buf_ambient[i] = Vector2(clampf(s_l, -0.65, 0.65), clampf(s_r, -0.65, 0.65))
	_ambient_playback.push_buffer(_buf_ambient)


func _fill_music_buffer(delta: float) -> void:
	if _music_playback == null:
		return
	if _music_mode == "menu" or _music_mode == "forest" or (get_tree() and get_tree().paused):
		_flush_silence(_music_playback)
		return

	_music_timer -= delta
	if _music_timer <= 0.0:
		if _music_mode == "labyrinth":
			_music_timer = 1.65
			var horror_clusters := [
				[55.0, 82.4, 116.5],
				[49.0, 73.4, 103.8],
				[46.2, 69.3, 138.6],
				[51.9, 77.8, 155.6]
			]
			var hc: Array = horror_clusters[_music_step % horror_clusters.size()]
			_music_step += 1
			_music_notes.append({"freq": float(hc[0]), "t": 0.0, "dur": 1.62, "phase": 0.0, "wave": "saw", "vol": 0.055})
			_music_notes.append({"freq": float(hc[0]) * 1.5, "t": 0.0, "dur": 1.60, "phase": 0.0, "wave": "triangle", "vol": 0.070})
			_music_notes.append({"freq": float(hc[1]), "t": 0.0, "dur": 1.50, "phase": 0.0, "wave": "sine", "vol": 0.055})
			if _music_step % 2 == 0:
				_music_notes.append({"freq": float(hc[2]), "t": 0.0, "dur": 0.95, "phase": 0.0, "wave": "sine", "vol": 0.036})
		elif _music_mode == "casino":
			_music_timer = 1.45
			var chords := [
				[261.6, 329.6, 392.0, 493.9], # Cmaj7
				[220.0, 261.6, 329.6, 392.0], # Am7
				[174.6, 220.0, 261.6, 329.6], # Fmaj7
				[196.0, 246.9, 293.7, 349.2]  # G7
			]
			var ch: Array = chords[_music_step % chords.size()]
			_music_step += 1
			for note in ch:
				_music_notes.append({"freq": float(note), "t": 0.0, "dur": 1.4, "phase": 0.0, "wave": "sine", "vol": 0.06})
		elif _music_mode == "minigame":
			_music_timer = 0.22
			var mel := _get_minigame_melody(_music_game_id)
			var f: float = mel[_music_step % mel.size()]
			if f > 0.0:
				_music_notes.append({"freq": f, "t": 0.0, "dur": 0.19, "phase": 0.0, "wave": "triangle", "vol": 0.12})
			if _music_step % 2 == 0:
				var bass := f * 0.5 if f > 0.0 else 110.0
				_music_notes.append({"freq": bass, "t": 0.0, "dur": 0.20, "phase": 0.0, "wave": "square", "vol": 0.045})
			_music_step += 1
		while _music_notes.size() > 32:
			_music_notes.remove_at(0)

	if _music_notes.is_empty():
		_flush_silence(_music_playback)
		return
	var frames := _music_playback.get_frames_available()
	if frames <= 0:
		return
	if _buf_music.size() != frames:
		_buf_music.resize(frames)
	var dt := 1.0 / SAMPLE_RATE
	for i in range(frames):
		var mix := 0.0
		for j in range(_music_notes.size() - 1, -1, -1):
			var n: Dictionary = _music_notes[j]
			var t := float(n["t"])
			var dur := float(n["dur"])
			if t >= dur:
				_music_notes.remove_at(j)
				continue
			var env := sin((t / dur) * PI)
			var ph := float(n["phase"]) + float(n["freq"]) * dt
			n["phase"] = fmod(ph, 1.0)
			n["t"] = t + dt
			mix += _sample_wave(str(n["wave"]), ph) * env * float(n["vol"])
		mix = clampf(mix, -0.45, 0.45)
		_buf_music[i] = Vector2(mix, mix)
	_music_playback.push_buffer(_buf_music)


func _get_minigame_melody(gid: String) -> Array[float]:
	match gid:
		"mario":
			return [330.0, 330.0, 0.0, 330.0, 0.0, 262.0, 330.0, 392.0, 0.0, 196.0, 0.0, 262.0]
		"tetris":
			return [330.0, 247.0, 262.0, 294.0, 262.0, 247.0, 220.0, 220.0, 262.0, 330.0, 294.0, 262.0]
		"snake":
			return [262.0, 294.0, 330.0, 392.0, 330.0, 294.0, 262.0, 220.0]
		"bomberman":
			return [294.0, 349.0, 440.0, 349.0, 392.0, 330.0, 294.0, 220.0]
		"soccer":
			return [392.0, 392.0, 440.0, 523.0, 440.0, 392.0, 330.0, 392.0]
		"arkanoid":
			return [440.0, 523.0, 587.0, 659.0, 587.0, 523.0, 494.0, 392.0]
		"arcade":
			return [220.0, 262.0, 330.0, 440.0, 392.0, 330.0, 294.0, 247.0]
		"pacman":
			return [262.0, 523.0, 392.0, 330.0, 523.0, 392.0, 330.0, 0.0]
		"tanks":
			return [196.0, 196.0, 262.0, 294.0, 330.0, 294.0, 262.0, 220.0]
		"2048":
			return [294.0, 370.0, 440.0, 587.0, 440.0, 370.0, 330.0, 294.0]
		"zuma":
			return [220.0, 277.0, 330.0, 392.0, 440.0, 392.0, 330.0, 277.0]
		"puzzle":
			return [330.0, 392.0, 494.0, 587.0, 494.0, 440.0, 392.0, 330.0]
		"match3":
			return [392.0, 494.0, 587.0, 784.0, 587.0, 494.0, 440.0, 392.0]
		"minesweeper":
			return [220.0, 0.0, 262.0, 247.0, 220.0, 0.0, 196.0, 220.0]
		"solitaire":
			return [262.0, 330.0, 392.0, 494.0, 440.0, 392.0, 330.0, 294.0]
		"flappy":
			return [330.0, 392.0, 523.0, 440.0, 392.0, 523.0, 659.0, 523.0]
		"sudoku":
			return [247.0, 294.0, 370.0, 440.0, 370.0, 294.0, 247.0, 220.0]
		"python3d", "python3d_0": # World 1 Forest Celtic Folk
			return [220.0, 262.0, 294.0, 330.0, 392.0, 330.0, 294.0, 262.0]
		"python3d_1": # World 2 Desert Phrygian
			return [220.0, 233.1, 277.2, 294.0, 277.2, 233.1, 220.0, 330.0]
		"python3d_2": # World 3 Ocean Dreamscape
			return [294.0, 330.0, 440.0, 494.0, 440.0, 392.0, 330.0, 262.0]
		"python3d_3": # World 4 Deep Space Ambient
			return [196.0, 294.0, 392.0, 494.0, 392.0, 294.0, 247.0, 196.0]
		"python3d_4": # World 5 Cyber Factory Industrial
			return [165.0, 196.0, 220.0, 247.0, 220.0, 196.0, 185.0, 165.0]
		"python3d_5": # World 6 Neon Metropolis Synthwave
			return [220.0, 262.0, 330.0, 440.0, 523.0, 440.0, 330.0, 262.0]
		"python3d_6": # World 7 Frozen Arctic Bell
			return [330.0, 392.0, 494.0, 659.0, 587.0, 494.0, 392.0, 330.0]
		"python3d_7": # World 8 Lava Inferno Darksynth
			return [196.0, 207.7, 294.0, 311.1, 294.0, 233.1, 207.7, 196.0]
		"python3d_8": # World 9 Crystal Caverns Chimes
			return [392.0, 494.0, 587.0, 740.0, 587.0, 494.0, 440.0, 392.0]
		"python3d_9": # World 10 Lost Jungle Tribal
			return [220.0, 262.0, 294.0, 349.0, 294.0, 262.0, 220.0, 196.0]
		"python3d_10": # World 11 Sky Sanctuary Brass
			return [262.0, 330.0, 392.0, 523.0, 659.0, 523.0, 392.0, 330.0]
		"python3d_11": # World 12 Toxic Wasteland Acid
			return [185.0, 220.0, 247.0, 294.0, 247.0, 220.0, 207.7, 185.0]
		"python3d_12": # World 13 Mystic Swamp Myst
			return [247.0, 294.0, 330.0, 440.0, 370.0, 330.0, 294.0, 247.0]
		"python3d_13": # World 14 Ancient Necropolis Harmonic
			return [220.0, 262.0, 277.2, 349.0, 415.3, 349.0, 277.2, 220.0]
		"python3d_14": # World 15 Steampunk Clockwork
			return [294.0, 349.0, 440.0, 523.0, 440.0, 349.0, 330.0, 294.0]
		"python3d_15": # World 16 Event Horizon Void
			return [165.0, 220.0, 247.0, 330.0, 370.0, 330.0, 247.0, 165.0]
		"python3d_16": # World 17 Dragon Dungeon Gothic
			return [196.0, 233.1, 294.0, 392.0, 349.0, 294.0, 233.1, 196.0]
		"python3d_17": # World 18 Quantum Citadel Boss
			return [220.0, 277.2, 330.0, 440.0, 554.4, 659.0, 440.0, 330.0]
		"hexa":
			return [330.0, 415.3, 494.0, 659.3, 587.3, 494.0, 415.3, 330.0]
		"sokoban":
			return [247.0, 294.0, 330.0, 392.0, 330.0, 294.0, 247.0, 196.0]
		"fifteen":
			return [262.0, 330.0, 392.0, 523.0, 392.0, 330.0, 294.0, 262.0]
		"pong":
			return [392.0, 523.0, 587.3, 784.0, 587.3, 523.0, 440.0, 392.0]
		"memory":
			return [294.0, 349.2, 440.0, 523.0, 440.0, 349.2, 330.0, 294.0]
		"codelock":
			return [220.0, 0.0, 277.2, 330.0, 0.0, 392.0, 330.0, 277.2]
		"bullscows":
			return [262.0, 311.1, 392.0, 466.2, 392.0, 311.1, 294.0, 262.0]
		"tictactoe":
			return [349.2, 440.0, 523.0, 587.3, 523.0, 440.0, 392.0, 349.2]
		"balda":
			return [220.0, 294.0, 349.2, 440.0, 392.0, 349.2, 294.0, 262.0]
		"connect4":
			return [261.6, 329.6, 392.0, 523.3, 392.0, 329.6, 293.7, 261.6]
		"reversi":
			return [246.9, 293.7, 370.0, 493.9, 440.0, 370.0, 293.7, 246.9]
		"billiards":
			return [220.0, 277.2, 329.6, 415.3, 329.6, 277.2, 246.9, 220.0]
		"airhockey":
			return [329.6, 440.0, 523.3, 659.3, 523.3, 440.0, 392.0, 329.6]
		"asteroids":
			return [196.0, 246.9, 293.7, 392.0, 349.2, 293.7, 246.9, 196.0]
		"nonogram":
			return [293.7, 349.2, 440.0, 523.3, 440.0, 392.0, 349.2, 293.7]
		"pipes":
			return [261.6, 349.2, 440.0, 523.3, 440.0, 392.0, 349.2, 261.6]
		"mahjong":
			return [293.7, 329.6, 440.0, 493.9, 440.0, 329.6, 293.7, 220.0]
		_:
			return [262.0, 330.0, 392.0, 330.0]
