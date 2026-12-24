class_name QuestManager
extends RefCounted

signal state_changed
signal quest_event(msg: String, is_complete: bool)

var chips: int = 0
var played_games: Dictionary = {} # game_id -> true
var quests: Array[Dictionary] = [
	{
		"id": "explorer_basement",
		"title": "Таємниці Підземелля",
		"desc": "Відвідайте Виставочний зал, Винний погріб і Сховище в підвалі",
		"reward": 150,
		"targets": ["exhibition", "cellar", "vault"],
		"done_steps": {},
		"completed": false
	},
	{
		"id": "relic_hunter",
		"title": "Мисливець за Реліквіями",
		"desc": "Огляньте Кубок і Винну Амфору в залах підвалу",
		"reward": 250,
		"targets": ["relic_cup", "relic_amphora"],
		"done_steps": {},
		"completed": false
	},
	{
		"id": "arcade_newcomer",
		"title": "Поціновувач Новинок",
		"desc": "Зіграйте на триногах у «2048», «Зуму» та «Пазли»",
		"reward": 200,
		"targets": ["2048", "zuma", "puzzle"],
		"done_steps": {},
		"completed": false
	},
	{
		"id": "vault_heist",
		"title": "Сейф Сховища й ВІП-Диско",
		"desc": "Відкрийте Сейф у сховищі та увімкніть ВІП-диско",
		"reward": 150,
		"targets": ["vault_safe", "disco_button"],
		"done_steps": {},
		"completed": false
	},
	{
		"id": "stunt_driver",
		"title": "Король Гірської Траси",
		"desc": "Проїдьте Мертву петлю і виконайте Стрибок через прірву",
		"reward": 300,
		"targets": ["loop", "jump"],
		"done_steps": {},
		"completed": false
	},
	{
		"id": "valley_master",
		"title": "Спостерігач Долини",
		"desc": "Подивіться в бінокль (мансарда), вівтар погоди та гриб-батут",
		"reward": 200,
		"targets": ["binoculars", "weather_altar", "bounce_shroom"],
		"done_steps": {},
		"completed": false
	},
	{
		"id": "conqueror_abyss",
		"title": "Підкорювач лабіринту",
		"desc": "Пройдіть темний лабіринт під сходами, уникніть монстрів і пасток та дістаньтеся Святилища Виходу",
		"reward": 400,
		"targets": ["labyrinth_altar"],
		"done_steps": {},
		"completed": false
	},
	{
		"id": "sky_luna_park",
		"title": "Небесний Лунапарк",
		"desc": "Відвідайте 5 повітряних куль/хмар, пролетіть крізь кільце, дзенькніть у дзвіночок та запаліть Кулю-Маяк",
		"reward": 500,
		"targets": ["sky_visit_5", "sky_hoop", "sky_bell", "sky_beacon"],
		"done_steps": {},
		"completed": false
	},
	{
		"id": "desert_s", "title": "Дюна-Дром і Білий Солончак",
		"desc": "Виграйте ралі або досягніть 42 м/с на солончаку та здобудьте Печатку Швидкості",
		"reward": 450, "targets": ["seal_speed"], "done_steps": {}, "completed": false
	},
	{
		"id": "desert_e", "title": "Піраміда Фортуни",
		"desc": "Наведіть 3 сонячні обеліски, відкрийте Гробницю та здобудьте Печатку Сонця",
		"reward": 550, "targets": ["seal_sun"], "done_steps": {}, "completed": false
	},
	{
		"id": "desert_n", "title": "Каньйон Червоних Мес",
		"desc": "Полагодьте вагонетку, проїдьте в Кришталевий Грот та здобудьте Печатку Надр",
		"reward": 500, "targets": ["seal_earth"], "done_steps": {}, "completed": false
	},
	{
		"id": "desert_w", "title": "Кратер НЛО «Зона-777»",
		"desc": "Зберіть 5 енерго-ядер, наведіть 3 радари та здобудьте Печатку Гравітації",
		"reward": 550, "targets": ["seal_gravity"], "done_steps": {}, "completed": false
	},
	{
		"id": "desert_se", "title": "Оаза «Тропічний Міраж»",
		"desc": "Полагодьте лінзу Маяка, запаліть 3 жаровні та здобудьте Печатку Припливу",
		"reward": 500, "targets": ["seal_tide"], "done_steps": {}, "completed": false
	},
	{
		"id": "desert_sw", "title": "Бухта Корсарів",
		"desc": "Зберіть 4 частини карти, пробийте Грот гарматою та здобудьте Печатку Шторму",
		"reward": 550, "targets": ["seal_storm"], "done_steps": {}, "completed": false
	},
	{
		"id": "desert_ne", "title": "Хребет Вітрів",
		"desc": "Пролетіть крізь кам'яні арки до Орлиного Гнізда та здобудьте Печатку Вітру",
		"reward": 500, "targets": ["seal_wind"], "done_steps": {}, "completed": false
	},
	{
		"id": "desert_nw", "title": "Скляна Пустеля",
		"desc": "Наведіть 4 спектральні призми на Обсерваторію та здобудьте Печатку Міражу",
		"reward": 600, "targets": ["seal_mirage"], "done_steps": {}, "completed": false
	},
	{
		"id": "desert_crown", "title": "Корона Пустелі",
		"desc": "Зберіть усі 8 Печаток Стихій і відкрийте Скриню Великого Круп'є на Золотому Атолі",
		"reward": 2000,
		"targets": ["seal_speed", "seal_sun", "seal_earth", "seal_gravity", "seal_tide", "seal_storm", "seal_wind", "seal_mirage", "atoll_crown"],
		"done_steps": {}, "completed": false
	},
	{
		"id": "desert_caravan", "title": "Великий Караванний Шлях",
		"desc": "Активуйте всі 8 маяків-телепортів у хабах пустелі",
		"reward": 600,
		"targets": ["beacon_s", "beacon_e", "beacon_n", "beacon_w", "beacon_se", "beacon_sw", "beacon_ne", "beacon_nw"],
		"done_steps": {}, "completed": false
	},
	{
		"id": "desert_explorer", "title": "Натураліст Пустелі",
		"desc": "Відвідайте всі 4 біоми життя: Дюна-Дром, Некрополь, Червоні Меси й Оазу",
		"reward": 400,
		"targets": ["biome_s", "biome_e", "biome_n", "biome_se"],
		"done_steps": {}, "completed": false
	},
	{
		"id": "desert_relics", "title": "Мисливець за Реліквіями",
		"desc": "Зберіть 4 дари пустелі: амфору (Схід), самородок (Північ), скриню корсарів (ПдЗх), дзвіночок вітрів (ПнСх)",
		"reward": 500,
		"targets": ["relic_amphora", "relic_gold", "relic_chest", "relic_chime"],
		"done_steps": {}, "completed": false
	}
]


func _quest_title(q: Dictionary) -> String:
	if str(q["id"]) == "conqueror_abyss":
		return ConfigManager.t("quest_labyrinth_title", str(q["title"]))
	return ConfigManager.t("q_%s_t" % q["id"], str(q["title"]))


func _quest_desc(q: Dictionary) -> String:
	if str(q["id"]) == "conqueror_abyss":
		return ConfigManager.t("quest_labyrinth_desc", str(q["desc"]))
	return ConfigManager.t("q_%s_d" % q["id"], str(q["desc"]))


func record_step(quest_id: String, step_key: String) -> bool:
	for q in quests:
		if str(q["id"]) != quest_id or bool(q["completed"]):
			continue
		var targets: Array = q["targets"]
		if not (step_key in targets):
			return false
		var done_map: Dictionary = q["done_steps"]
		if done_map.has(step_key):
			return false
		done_map[step_key] = true
		var cnt := done_map.size()
		var total := targets.size()
		var q_title := _quest_title(q)
		if cnt >= total:
			q["completed"] = true
			var rw := int(q["reward"])
			chips += rw
			quest_event.emit(ConfigManager.t("q_toast_done") % [q_title, rw], true)
		else:
			quest_event.emit(ConfigManager.t("q_toast_prog") % [q_title, cnt, total], false)
		state_changed.emit()
		return true
	return false


func record_any(step_key: String) -> void:
	for q in quests:
		if not bool(q["completed"]) and (step_key in (q["targets"] as Array)):
			record_step(str(q["id"]), step_key)


func record_played_game(game_id: String) -> bool:
	if game_id == "" or played_games.has(game_id):
		return false
	played_games[game_id] = true
	state_changed.emit()
	return true


func get_played_games_count() -> int:
	return played_games.size()


func add_chips(amount: int) -> void:
	chips = maxi(0, chips + amount)
	state_changed.emit()


func get_completed_count() -> int:
	var n := 0
	for q in quests:
		if bool(q["completed"]):
			n += 1
	return n


func is_completed(quest_id: String) -> bool:
	for q in quests:
		if str(q["id"]) == quest_id:
			return bool(q["completed"])
	return false


func get_hud_summary(prefer_quest_id: String = "") -> String:
	var done_n := get_completed_count()
	var next_line := ConfigManager.t("q_hud_done_all")
	if prefer_quest_id != "":
		for q in quests:
			if str(q["id"]) == prefer_quest_id and not bool(q["completed"]):
				var dp: Dictionary = q["done_steps"]
				var tp: Array = q["targets"]
				next_line = "%s (%d/%d)" % [_quest_title(q), dp.size(), tp.size()]
				return ConfigManager.t("q_hud_summary") % [done_n, quests.size(), chips, next_line]
	for q in quests:
		if not bool(q["completed"]):
			var d: Dictionary = q["done_steps"]
			var t: Array = q["targets"]
			next_line = "%s (%d/%d)" % [_quest_title(q), d.size(), t.size()]
			break
	return ConfigManager.t("q_hud_summary") % [done_n, quests.size(), chips, next_line]


func format_journal_text() -> String:
	var lines: Array[String] = []
	lines.append(ConfigManager.t("q_journal_header") % [chips, get_completed_count(), quests.size()])
	var unit := ConfigManager.t("q_chips_unit")
	for q in quests:
		var done_m: Dictionary = q["done_steps"]
		var t_arr: Array = q["targets"]
		var icon := "✅" if bool(q["completed"]) else "🔸"
		lines.append("%s %s  [%d/%d]  (+%d %s)" % [icon, _quest_title(q), done_m.size(), t_arr.size(), int(q["reward"]), unit])
		lines.append("    %s\n" % _quest_desc(q))
	return "\n".join(lines)


func get_save_state() -> Dictionary:
	var q_map: Dictionary = {}
	for q in quests:
		q_map[str(q["id"])] = {
			"done_steps": (q["done_steps"] as Dictionary).duplicate(true),
			"completed": bool(q["completed"])
		}
	return {"chips": chips, "quests": q_map, "played_games": played_games.duplicate(true)}


func apply_save_state(st: Dictionary) -> void:
	chips = maxi(0, int(st.get("chips", 0)))
	var raw_pg: Variant = st.get("played_games", {})
	played_games = (raw_pg as Dictionary).duplicate(true) if raw_pg is Dictionary else {}
	var raw_q: Variant = st.get("quests", {})
	var q_map: Dictionary = raw_q as Dictionary if raw_q is Dictionary else {}
	for q in quests:
		var qid := str(q["id"])
		if q_map.has(qid) and q_map[qid] is Dictionary:
			var saved_q: Dictionary = q_map[qid]
			var raw_steps: Variant = saved_q.get("done_steps", {})
			q["done_steps"] = (raw_steps as Dictionary).duplicate(true) if raw_steps is Dictionary else {}
			q["completed"] = bool(saved_q.get("completed", false))
		else:
			q["done_steps"] = {}
			q["completed"] = false
	state_changed.emit()
