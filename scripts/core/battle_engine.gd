extends RefCounted
class_name BattleEngine

signal state_changed
signal logged(message: String)

const LANES: int = 3
const MAX_MANA: int = 10
const HAND_LIMIT: int = 7
const DEFAULT_NEXUS_HP: int = 20
const SPEED_BURST: String = "burst"
const SPEED_FAST: String = "fast"
const SPEED_SLOW: String = "slow"

var card_db: Dictionary = {}
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var players: Dictionary = {}
var board: Array = []
var current_player: int = 0
var round: int = 1
var phase: String = "action"
var winner: int = -1
var match_log: Array = []
var last_seed: int = 0
var pending_attacks: Array = []
var blockers: Dictionary = {}
var attacker_side: int = -1
var spell_resolution_order: int = 0
var pending_spell: Dictionary = {}
var response_allowed_speeds: Array = []
var pending_stargaze: Array = []
var stargaze_player: int = -1
var stargaze_options_count: int = 3


func _init(card_database: Dictionary = {}, seed_value: int = 0) -> void:
	card_db = card_database
	last_seed = seed_value
	rng.seed = seed_value


func _build_lords(cfg: Dictionary) -> Array:
	var lord_ids: Array = []
	if cfg.has("lords") and cfg["lords"] is Array:
		for id in cfg["lords"]:
			if not lord_ids.has(str(id)):
				lord_ids.append(str(id))
	elif str(cfg.get("leader", "")) != "":
		lord_ids.append(str(cfg.get("leader", "")))
	var levels: Dictionary = cfg.get("lord_levels", {})
	var result: Array = []
	for id in lord_ids:
		var card: Dictionary = card_db.get(id, {})
		if card.is_empty():
			continue
		var level: int = 1
		if levels.has(id):
			level = int(levels[id])
		elif cfg.has("lord_level"):
			level = int(cfg.get("lord_level", 1))
		level = clamp(level, 0, DeckValidator.MAX_LORD_LEVEL)
		var passive: Dictionary = card.get("lord_passive", {})
		var effect: String = str(passive.get("effect", "power"))
		var values: Array = passive.get("values", [1, 2, 3])
		var value: int = 0
		if level > 0 and values.size() > 0:
			value = int(values[min(level - 1, values.size() - 1)])
		result.append({
			"id": id,
			"name": str(card.get("name", id)),
			"level": level,
			"skill_points": level,
			"effect": effect,
			"value": value,
			"faction": str(card.get("faction", "群雄"))
		})
	return result


func setup(player_configs: Array) -> void:
	players.clear()
	for i in range(2):
		var cfg: Dictionary = {}
		if i < player_configs.size() and player_configs[i] is Dictionary:
			cfg = player_configs[i]
		var deck_ids: Array = cfg.get("deck_ids", [])
		deck_ids = deck_ids.duplicate()
		_shuffle(deck_ids)
		var meta: Dictionary = cfg.get("meta", {})
		var effects: Dictionary = meta.get("talent_effects", {})
		var hp: int = int(cfg.get("hp", DEFAULT_NEXUS_HP)) + int(meta.get("hp_bonus", 0))
		var start_shield: int = int(meta.get("shield_bonus", 0)) + int(effects.get("start_shield", 0))
		players[i] = {
			"name": str(cfg.get("name", "势力%d" % (i + 1))),
			"faction": str(cfg.get("faction", "群雄")),
			"leader": str(cfg.get("leader", "")),
			"hp": hp,
			"max_hp": hp,
			"shield": start_shield,
			"mana": 0,
			"max_mana": 0,
			"deck": deck_ids,
			"hand": [],
			"graveyard": [],
			"lords": _build_lords(cfg),
			"skill_points": 0,
			"meta": meta.duplicate(true),
			"viewed_uids": [],
			"bagua_triggers": 0,
			"lethal_guard": int(effects.get("kong_cheng_guard", 0)) > 0,
			"revive_token": int(effects.get("qi_xing_revive", 0)) > 0,
			"revealed_opponent_card": {},
			"free_general_uid": -1,
			"lord_leveled": false
		}
		var total_points: int = 0
		for lord in players[i]["lords"]:
			total_points += int(lord.get("skill_points", 0))
		players[i]["skill_points"] = total_points

	board = [[[], [], []], [[], [], []]]
	current_player = 0
	round = 1
	phase = "action"
	winner = -1
	pending_attacks.clear()
	blockers.clear()
	attacker_side = -1
	spell_resolution_order = 0
	pending_spell.clear()
	response_allowed_speeds.clear()
	pending_stargaze.clear()
	stargaze_player = -1
	stargaze_options_count = 3
	match_log.clear()
	rng.seed = last_seed
	_log("对局开始：%s 对阵 %s" % [players[0]["name"], players[1]["name"]])
	start_round(0)


func apply_command(cmd: Dictionary) -> bool:
	if winner != -1:
		return false
	var type: String = str(cmd.get("type", ""))
	match type:
		"play_card":
			return play_card(
				int(cmd.get("pid", -1)),
				int(cmd.get("hand_index", -1)),
				int(cmd.get("lane", -1)),
				cmd.get("target", null)
			)
		"end_turn":
			return end_turn(int(cmd.get("pid", -1)))
		"declare_blocker":
			return declare_blocker(
				int(cmd.get("pid", -1)),
				int(cmd.get("lane", -1)),
				int(cmd.get("uid", -1))
			)
		"auto_block":
			return auto_block(int(cmd.get("pid", -1)))
		"equip_card":
			return equip_card(
				int(cmd.get("pid", -1)),
				int(cmd.get("hand_index", -1)),
				cmd.get("target", null)
			)
		"pass_response":
			return pass_response(int(cmd.get("pid", -1)))
		"choose_stargaze":
			return choose_stargaze(int(cmd.get("pid", -1)), int(cmd.get("index", -1)))
		_:
			return false


func play_card(pid: int, hand_index: int, lane: int, target: Variant) -> bool:
	var in_response: bool = phase == "respond" and current_player == pid and not pending_spell.is_empty()
	if not in_response and not _is_active(pid):
		return false
	var p: Dictionary = players[pid]
	if hand_index < 0 or hand_index >= p["hand"].size():
		return false

	var card: Dictionary = p["hand"][hand_index]
	var card_type: String = str(card.get("type", "unit"))
	var speed: String = str(card.get("speed", SPEED_BURST))
	if in_response:
		if card_type != "spell" or not response_allowed_speeds.has(speed):
			return false
	else:
		if card_type == "unit" and (lane < 0 or lane >= LANES):
			return false
		if card_type == "equipment":
			return equip_card(pid, hand_index, target)
	if card_type == "spell" and spell_needs_target(card) and not _valid_target(target):
		return false
	var cost: int = int(card.get("cost", 0))
	if int(card.get("uid", -1)) == int(p.get("free_general_uid", -1)):
		cost = 0
	if cost > int(p["mana"]):
		return false

	p["mana"] = int(p["mana"]) - cost
	if cost == 0:
		p["free_general_uid"] = -1
	p["hand"].remove_at(hand_index)

	if card_type == "unit":
		var keywords: Array = card.get("keywords", []) as Array
		var card_id: String = str(card.get("id", ""))
		var power_bonus: int = _lord_power_bonus(pid)
		var effects: Dictionary = p.get("meta", {}).get("talent_effects", {})
		var meta_attack: int = int(effects.get("unit_attack", 0))
		var meta_health: int = int(effects.get("unit_health", 0))
		var levels: Dictionary = p.get("meta", {}).get("general_levels", {})
		if levels.has(card_id):
			var general_level: int = clamp(int(levels[card_id]), 1, 30)
			meta_attack += int(general_level / 10) + int(effects.get("general_attack", 0))
			meta_health += int(general_level / 10) + int(effects.get("general_health", 0))
		var attack: int = int(card.get("attack", 0)) + power_bonus + meta_attack
		var health: int = int(card.get("health", 0)) + power_bonus + meta_health
		if _lord_grants(pid, "charge", 2) and not keywords.has("charge"):
			keywords.append("charge")
		if _lord_grants(pid, "swift", 3) and not keywords.has("swift"):
			keywords.append("swift")
		var unit: Dictionary = {
			"id": str(card.get("id", "")),
			"name": str(card.get("name", "")),
			"faction": str(card.get("faction", "群雄")),
			"attack": attack,
			"health": health,
			"max_health": health,
			"keywords": keywords.duplicate(),
			"ready": keywords.has("charge"),
			"uid": int(card.get("uid", rng.randi())),
			"text": str(card.get("text", "")),
			"equipment": []
		}
		if power_bonus > 0:
			_log("主公被动为新武将提供 +%d/+%d" % [power_bonus, power_bonus])
		board[pid][lane].append(unit)
		_log("%s 在第%d路派出 %s" % [p["name"], lane + 1, unit["name"]])
		if keywords.has("draw"):
			draw_cards(pid, 1)
	elif card_type == "spell":
		if in_response:
			spell_resolution_order += 1
			_log("%s 以 %s 响应（结算序号 %d）" % [p["name"], card.get("name", ""), spell_resolution_order])
			_resolve_spell(pid, card, target)
			p["graveyard"].append(card)
			if winner != -1:
				pending_spell.clear()
				response_allowed_speeds.clear()
				state_changed.emit()
				return true
			_resolve_pending_spell()
			return true
		if speed == SPEED_BURST:
			spell_resolution_order += 1
			_log("%s 使用疾速计策：%s（结算序号 %d）" % [p["name"], card.get("name", ""), spell_resolution_order])
			_resolve_spell(pid, card, target)
			p["graveyard"].append(card)
		else:
			pending_spell = {
				"caster": pid,
				"card": card.duplicate(true),
				"target": target.duplicate(true) if target is Dictionary else target,
				"speed": speed
			}
			response_allowed_speeds = [SPEED_BURST, SPEED_FAST]
			if speed == SPEED_SLOW:
				response_allowed_speeds.append(SPEED_SLOW)
			phase = "respond"
			current_player = 1 - pid
			_log("%s 使用%s计策：%s，等待 %s 响应" % [
				p["name"], _speed_label(speed), card.get("name", ""), players[current_player]["name"]
			])
			state_changed.emit()
			return true
	else:
		p["graveyard"].append(card)

	_check_winner()
	state_changed.emit()
	return true


func equip_card(pid: int, hand_index: int, target: Variant) -> bool:
	if not _is_active(pid):
		return false
	var p: Dictionary = players[pid]
	if hand_index < 0 or hand_index >= p["hand"].size():
		return false
	var card: Dictionary = p["hand"][hand_index]
	if str(card.get("type", "")) != "equipment" or not _valid_target(target):
		return false
	var unit: Dictionary = _get_target_unit(target)
	if unit.is_empty():
		return false
	var cost: int = int(card.get("cost", 0))
	if cost > int(p["mana"]):
		return false
	p["mana"] = int(p["mana"]) - cost
	p["hand"].remove_at(hand_index)
	var bonus_attack: int = int(card.get("attack_bonus", 0))
	var bonus_health: int = int(card.get("health_bonus", 0))
	var keywords: Array = card.get("keywords", []) as Array
	unit["attack"] = int(unit.get("attack", 0)) + bonus_attack
	unit["health"] = int(unit.get("health", 0)) + bonus_health
	unit["max_health"] = int(unit.get("max_health", 0)) + bonus_health
	var unit_keywords: Array = unit.get("keywords", []) as Array
	for keyword in keywords:
		if not unit_keywords.has(keyword):
			unit_keywords.append(keyword)
	var equipment: Array = unit.get("equipment", []) as Array
	equipment.append(card.duplicate(true))
	unit["equipment"] = equipment
	_log("%s 为 %s 装备 %s（+%d/+%d）" % [
		p["name"], unit.get("name", "武将"), card.get("name", "装备"), bonus_attack, bonus_health
	])
	state_changed.emit()
	return true


func pass_response(pid: int) -> bool:
	if winner != -1 or phase != "respond" or current_player != pid or pending_spell.is_empty():
		return false
	_log("%s 放弃响应" % players[pid]["name"])
	_resolve_pending_spell()
	return true


func _resolve_pending_spell() -> void:
	if pending_spell.is_empty():
		return
	var caster: int = int(pending_spell.get("caster", -1))
	var card: Dictionary = pending_spell.get("card", {})
	var target: Variant = pending_spell.get("target", null)
	pending_spell.clear()
	response_allowed_speeds.clear()
	phase = "action"
	current_player = caster
	spell_resolution_order += 1
	_log("%s 的计策 %s 结算（序号 %d）" % [
		players[caster]["name"], card.get("name", ""), spell_resolution_order
	])
	_resolve_spell(caster, card, target)
	players[caster]["graveyard"].append(card)
	_check_winner()
	state_changed.emit()


func _lord_power_bonus(pid: int) -> int:
	var total: int = 0
	for lord in players[pid]["lords"]:
		if str(lord.get("effect", "")) == "power":
			total += int(lord.get("value", 0))
	return total


func _lord_grants(pid: int, effect: String, min_level: int) -> bool:
	for lord in players[pid]["lords"]:
		if str(lord.get("effect", "")) == effect and int(lord.get("level", 1)) >= min_level:
			return true
	return false


func _lord_passive_total(pid: int, effect: String) -> int:
	var total: int = 0
	for lord in players[pid]["lords"]:
		if str(lord.get("effect", "")) == effect:
			total += int(lord.get("value", 0))
	return total


func _speed_label(speed: String) -> String:
	if speed == SPEED_FAST:
		return "快速"
	if speed == SPEED_SLOW:
		return "慢速"
	return "疾速"


func end_turn(pid: int) -> bool:
	if not _is_active(pid):
		return false
	if _has_effect(pid, "wolong_economy"):
		var enemy: int = 1 - pid
		players[enemy]["max_mana"] = max(1, int(players[enemy]["max_mana"]) - 1)
		_log("卧龙蓄势：%s 下回合计策点上限 -1" % players[enemy]["name"])
	attacker_side = pid
	pending_attacks.clear()
	blockers.clear()
	for lane in range(LANES):
		for unit in board[pid][lane]:
			if bool(unit.get("ready", false)):
				pending_attacks.append(lane)
				break
	if pending_attacks.is_empty():
		_log("%s 无单位可攻击，直接进入下一回合" % players[pid]["name"])
		_advance_turn()
		return true
	phase = "block"
	current_player = 1 - pid
	_log("%s 宣布进攻路线：%s，等待 %s 选择阻挡者" % [
		players[pid]["name"], _format_lanes(pending_attacks), players[current_player]["name"]
	])
	state_changed.emit()
	return true


func declare_blocker(pid: int, lane: int, uid: int) -> bool:
	if winner != -1 or phase != "block" or pid != current_player:
		return false
	if not pending_attacks.has(lane):
		return false
	if uid != -1:
		var defender_units: Array = board[pid][lane]
		var found: bool = false
		for unit in defender_units:
			if int(unit.get("uid", -1)) == uid:
				found = true
				break
		if not found:
			return false
	blockers[lane] = uid
	var defender_name: String = str(players[pid]["name"])
	if uid == -1:
		_log("%s 不阻挡第%d路" % [defender_name, lane + 1])
	else:
		var chosen: Dictionary = _get_unit_by_uid(uid)
		_log("%s 以 %s 阻挡第%d路" % [defender_name, chosen.get("name", "武将"), lane + 1])
	_resolve_block_phase()
	return true


func auto_block(pid: int) -> bool:
	if winner != -1 or phase != "block" or pid != current_player:
		return false
	for lane in pending_attacks:
		if not blockers.has(lane):
			blockers[lane] = -1
	_log("%s 放弃全部阻挡" % players[pid]["name"])
	_resolve_block_phase()
	return true


func _resolve_block_phase() -> void:
	for lane in pending_attacks:
		if not blockers.has(lane):
			return
	_resolve_attack(attacker_side, blockers)
	_check_winner()
	if winner != -1:
		phase = "over"
		pending_attacks.clear()
		blockers.clear()
		state_changed.emit()
		return
	_advance_turn()


func _advance_turn() -> void:
	var next_player: int = 1 - attacker_side
	attacker_side = -1
	pending_attacks.clear()
	blockers.clear()
	round += 1
	start_round(next_player)


func _format_lanes(lanes: Array) -> String:
	var result: PackedStringArray = PackedStringArray()
	for lane in lanes:
		result.append("第%d路" % (int(lane) + 1))
	return "、".join(result)


func _get_unit_by_uid(uid: int) -> Dictionary:
	for side in range(2):
		for lane in range(LANES):
			for unit in board[side][lane]:
				if int(unit.get("uid", -1)) == uid:
					return unit
	return {}


func start_round(pid: int) -> void:
	if winner != -1:
		return
	current_player = pid
	phase = "action"
	var p: Dictionary = players[pid]
	var effects: Dictionary = p.get("meta", {}).get("talent_effects", {})
	p["max_mana"] = min(int(p["max_mana"]) + 1, MAX_MANA)
	p["mana"] = p["max_mana"]
	p["bagua_triggers"] = 0
	if round == 1:
		var meta: Dictionary = p.get("meta", {})
		var mana_bonus: int = int(meta.get("mana_bonus", 0)) + int(effects.get("start_mana", 0))
		if mana_bonus > 0:
			p["mana"] = min(int(p["mana"]) + mana_bonus, MAX_MANA)
			p["max_mana"] = min(int(p["max_mana"]) + mana_bonus, MAX_MANA)
			_log("局外养成提供 %d 点起始计策点" % mana_bonus)
	for side in range(2):
		for lane in range(LANES):
			for unit in board[side][lane]:
				if side == pid:
					unit["ready"] = true

	var stargaze_active: bool = int(effects.get("stargaze_count", 0)) > 0 or _lord_passive_total(pid, "stargaze") > 0
	if stargaze_active:
		var count: int = int(effects.get("stargaze_count", 0))
		if count <= 0:
			count = _lord_passive_total(pid, "stargaze")
		count += int(effects.get("stargaze_count_plus", 0))
		count = clamp(count, 2, 6)
		if int(effects.get("stargaze_draw_normal", 0)) > 0:
			draw_cards(pid, 1)
			_log("观星简悟：先进行 1 次普通抽牌")
		_begin_stargaze(pid, count)
	else:
		draw_cards(pid, 1)
		if round == 1:
			var start_draw: int = int(effects.get("start_draw", 0))
			if start_draw > 0:
				draw_cards(pid, start_draw)
				_log("局外养成额外抽 %d 张牌" % start_draw)
		var draw_bonus: int = max(0, _lord_passive_total(pid, "draw") - 1)
		if draw_bonus > 0:
			draw_cards(pid, draw_bonus)
			_log("主公被动额外抽 %d 张牌" % draw_bonus)

	if round == 1 and int(effects.get("wolong_economy", 0)) > 0:
		_ensure_general_in_hand(pid, "zhuge_liang")
	if round == 3 and int(effects.get("wolong_field", 0)) > 0:
		_field_free_general(pid, "zhuge_liang")

	var shield_bonus: int = _lord_passive_total(pid, "shield")
	if shield_bonus > 0:
		p["shield"] = int(p["shield"]) + shield_bonus
		_log("主公被动获得 %d 点护盾" % shield_bonus)
	var heal_bonus: int = _lord_passive_total(pid, "heal")
	if heal_bonus > 0:
		p["hp"] = min(int(p["hp"]) + heal_bonus, int(p["max_hp"]))
		_log("主公被动恢复 %d 点生命" % heal_bonus)
	_log("第%d回合：%s 行动，计策点 %d/%d，技能点 %d" % [
		round, p["name"], p["mana"], p["max_mana"], p["skill_points"]
	])
	state_changed.emit()


func draw_cards(pid: int, count: int) -> void:
	var p: Dictionary = players[pid]
	for _i in range(count):
		if p["hand"].size() >= HAND_LIMIT:
			_log("%s 手牌已满，停止抽牌" % p["name"])
			break
		if p["deck"].is_empty():
			if p["graveyard"].is_empty():
				break
			p["deck"] = p["graveyard"].duplicate()
			p["graveyard"].clear()
			_shuffle(p["deck"])
			_log("%s 重洗弃牌堆" % p["name"])
		var id: String = str(p["deck"].pop_back())
		var base: Dictionary = card_db.get(id, {})
		if base.is_empty():
			continue
		var card: Dictionary = _create_card_instance(base)
		p["hand"].append(card)
		var observer: int = 1 - pid
		if int(players[observer].get("meta", {}).get("talent_effects", {}).get("reveal_opponent_draw", 0)) > 0:
			players[observer]["revealed_opponent_card"] = card.duplicate(true)
			_log("%s 窥见 %s 抽到 %s" % [
				players[observer]["name"], p["name"], card.get("name", "")
			])


func _has_effect(pid: int, effect: String) -> bool:
	return int(players[pid].get("meta", {}).get("talent_effects", {}).get(effect, 0)) > 0


func _mark_viewed(pid: int, card: Dictionary) -> void:
	var uid: int = int(card.get("uid", -1))
	var uids: Array = players[pid].get("viewed_uids", [])
	if not uids.has(uid):
		uids.append(uid)
	players[pid]["viewed_uids"] = uids
	card["viewed"] = true


func _begin_stargaze(pid: int, count: int) -> void:
	pending_stargaze.clear()
	stargaze_player = pid
	stargaze_options_count = count
	var p: Dictionary = players[pid]
	for _i in range(count):
		if p["deck"].is_empty():
			if p["graveyard"].is_empty():
				break
			p["deck"] = p["graveyard"].duplicate()
			p["graveyard"].clear()
			_shuffle(p["deck"])
		if p["deck"].is_empty():
			break
		var id: String = str(p["deck"].pop_back())
		var base: Dictionary = card_db.get(id, {})
		if base.is_empty():
			continue
		var card: Dictionary = _create_card_instance(base)
		_mark_viewed(pid, card)
		pending_stargaze.append(card)
	phase = "stargaze"
	if not pending_stargaze.is_empty():
		_log("%s 发动观星，观看了 %d 张牌" % [p["name"], pending_stargaze.size()])


func choose_stargaze(pid: int, index: int) -> bool:
	if winner != -1 or phase != "stargaze" or pid != stargaze_player:
		return false
	if index < 0 or index >= pending_stargaze.size():
		return false
	var p: Dictionary = players[pid]
	var chosen: Dictionary = pending_stargaze[index]
	if p["hand"].size() < HAND_LIMIT:
		p["hand"].append(chosen)
	else:
		p["graveyard"].append(chosen)
	for i in range(pending_stargaze.size()):
		if i == index:
			continue
		p["deck"].append(pending_stargaze[i])
	pending_stargaze.clear()
	_shuffle(p["deck"])
	phase = "action"
	stargaze_player = -1
	_log("%s 选择 %s 加入手牌，其余观星牌回到牌堆" % [p["name"], chosen.get("name", "")])
	_check_stargaze_level_up(pid)
	state_changed.emit()
	return true


func _check_stargaze_level_up(pid: int) -> void:
	var p: Dictionary = players[pid]
	if bool(p.get("lord_leveled", false)):
		return
	var threshold: int = int(p.get("meta", {}).get("talent_effects", {}).get("stargaze_threshold", 80))
	threshold = clamp(threshold, 10, 100)
	var total: int = p["deck"].size() + p["hand"].size() + p["graveyard"].size()
	if total <= 0:
		return
	var viewed: int = (p.get("viewed_uids", []) as Array).size()
	if viewed * 100 < total * threshold:
		return
	p["lord_leveled"] = true
	for lord in p["lords"]:
		lord["level"] = min(int(lord.get("level", 1)) + 1, DeckValidator.MAX_LORD_LEVEL)
		lord["skill_points"] = int(lord.get("level", 1))
	p["skill_points"] = int(p.get("skill_points", 0)) + 1
	for lane in range(LANES):
		for unit in board[pid][lane]:
			unit["attack"] = int(unit.get("attack", 0)) + 1
			unit["health"] = int(unit.get("health", 0)) + 1
			unit["max_health"] = int(unit.get("max_health", 0)) + 1
	if not _has_effect(pid, "bagua_chance"):
		p["meta"]["talent_effects"]["bagua_chance"] = 30
	_log("观星进度达标：主公升级，全军 +1/+1，并觉醒八卦阵（30%）")


func _ensure_general_in_hand(pid: int, general_id: String) -> void:
	var p: Dictionary = players[pid]
	for card in p["hand"]:
		if str(card.get("id", "")) == general_id:
			return
	for i in range(p["deck"].size()):
		if str(p["deck"][i]) == general_id:
			var id: String = str(p["deck"].pop_at(i))
			p["hand"].append(_create_card_instance(card_db[id]))
			_log("%s 因卧龙效果找到 %s" % [p["name"], card_db[id].get("name", general_id)])
			return


func _field_free_general(pid: int, general_id: String) -> void:
	var p: Dictionary = players[pid]
	for card in p["hand"]:
		if str(card.get("id", "")) == general_id:
			p["free_general_uid"] = int(card.get("uid", -1))
			_log("%s 因卧龙出山可免费登场 %s" % [p["name"], card.get("name", general_id)])
			return
	var card: Dictionary = _create_card_instance(card_db.get(general_id, {}))
	p["hand"].append(card)
	p["free_general_uid"] = int(card.get("uid", -1))
	_log("%s 因卧龙出山抽到并免费登场 %s" % [p["name"], card.get("name", general_id)])


func spell_needs_target(card: Dictionary) -> bool:
	var effect: String = str(card.get("effect", ""))
	return effect == "damage_3" or effect == "damage_2" or effect == "damage_1_unit"


func get_state(viewer: int = -1) -> Dictionary:
	var result: Dictionary = {
		"round": round,
		"current_player": current_player,
		"phase": phase,
		"winner": winner,
		"attacker_side": attacker_side,
		"pending_attacks": pending_attacks.duplicate(),
		"blockers": {},
		"pending_spell": pending_spell.duplicate(true),
		"response_allowed_speeds": response_allowed_speeds.duplicate(),
		"pending_stargaze": pending_stargaze.duplicate(true),
		"stargaze_player": stargaze_player,
		"spell_resolution_order": spell_resolution_order,
		"log": match_log.duplicate(),
		"board": []
	}
	for lane in blockers.keys():
		result["blockers"][str(lane)] = blockers[lane]

	for side in range(2):
		var lanes: Array = []
		for lane in range(LANES):
			var units: Array = []
			for unit in board[side][lane]:
				units.append(unit.duplicate(true))
			lanes.append(units)
		result["board"].append(lanes)

	result["players"] = {}
	for pid in range(2):
		var p: Dictionary = players[pid]
		var hand_view: Array = []
		if viewer == -1 or viewer == pid:
			for card in p["hand"]:
				hand_view.append(card.duplicate(true))
		else:
			for card in p["hand"]:
				hand_view.append({
					"id": "hidden",
					"name": "？",
					"faction": "",
					"type": "hidden",
					"cost": int(card.get("cost", 0)),
					"attack": 0,
					"health": 0,
					"keywords": [],
					"effect": "",
					"text": "对方手牌",
					"uid": 0
				})
		result["players"][str(pid)] = {
			"name": p["name"],
			"faction": p["faction"],
			"leader": p["leader"],
			"lords": p["lords"].duplicate(true),
			"skill_points": p["skill_points"],
			"meta": p["meta"].duplicate(true),
			"viewed_count": (p.get("viewed_uids", []) as Array).size(),
			"bagua_triggers": p.get("bagua_triggers", 0),
			"lethal_guard": p.get("lethal_guard", false),
			"revive_token": p.get("revive_token", false),
			"revealed_opponent_card": p.get("revealed_opponent_card", {}).duplicate(true),
			"hp": p["hp"],
			"max_hp": p["max_hp"],
			"shield": p["shield"],
			"mana": p["mana"],
			"max_mana": p["max_mana"],
			"hand": hand_view,
			"deck_count": p["deck"].size(),
			"graveyard_count": p["graveyard"].size()
		}
	return result


func _is_active(pid: int) -> bool:
	return winner == -1 and phase == "action" and current_player == pid and players.has(pid)


func _create_card_instance(base: Dictionary) -> Dictionary:
	var keywords: Array = base.get("keywords", []) as Array
	return {
		"id": str(base.get("id", "")),
		"name": str(base.get("name", "")),
		"faction": str(base.get("faction", "")),
		"leader": bool(base.get("leader", false)),
		"type": str(base.get("type", "unit")),
		"cost": int(base.get("cost", 0)),
		"attack": int(base.get("attack", 0)),
		"health": int(base.get("health", 0)),
		"keywords": keywords.duplicate(),
		"effect": str(base.get("effect", "")),
		"speed": str(base.get("speed", SPEED_BURST)),
		"attack_bonus": int(base.get("attack_bonus", 0)),
		"health_bonus": int(base.get("health_bonus", 0)),
		"text": str(base.get("text", "")),
		"uid": rng.randi(),
		"viewed": false
	}


func _shuffle(array: Array) -> void:
	for i in range(array.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = array[i]
		array[i] = array[j]
		array[j] = tmp


func _valid_target(target: Variant) -> bool:
	if target == null or not target is Dictionary:
		return false
	var t: Dictionary = target
	if not t.has("side"):
		return false
	var side: int = int(t.get("side", -1))
	if side < 0 or side > 1:
		return false
	if t.has("nexus") and bool(t.get("nexus", false)):
		return true
	if t.has("lane") and t.has("uid"):
		var lane: int = int(t.get("lane", -1))
		if lane < 0 or lane >= LANES:
			return false
		return _unit_alive({"uid": int(t.get("uid", -1))})
	return false


func _unit_alive(unit_ref: Dictionary) -> bool:
	var uid: int = int(unit_ref.get("uid", -1))
	for side in range(2):
		for lane in range(LANES):
			for unit in board[side][lane]:
				if int(unit.get("uid", -1)) == uid:
					return true
	return false


func _get_target_unit(target: Dictionary) -> Dictionary:
	if not target.has("lane") or not target.has("uid"):
		return {}
	var side: int = int(target.get("side", -1))
	var lane: int = int(target.get("lane", -1))
	var uid: int = int(target.get("uid", -1))
	if side < 0 or side > 1 or lane < 0 or lane >= LANES:
		return {}
	for unit in board[side][lane]:
		if int(unit.get("uid", -1)) == uid:
			return unit
	return {}


func _resolve_spell(pid: int, card: Dictionary, target: Variant) -> void:
	var effect: String = str(card.get("effect", ""))
	var t: Dictionary = target if target is Dictionary else {}
	match effect:
		"damage_3":
			_deal_to_target(t, 3)
		"damage_2":
			_deal_to_target(t, 2)
		"damage_1_unit":
			var unit: Dictionary = _get_target_unit(t)
			if not unit.is_empty():
				_damage_unit(unit, 1)
		"damage_1_all":
			var enemy: int = 1 - pid
			for lane in range(LANES):
				for unit in board[enemy][lane].duplicate():
					_damage_unit(unit, 1)
		"shield_4":
			players[pid]["shield"] = int(players[pid]["shield"]) + 4
			_log("%s 获得 4 点护盾" % players[pid]["name"])
		"heal_3":
			var p: Dictionary = players[pid]
			p["hp"] = min(int(p["hp"]) + 3, int(p["max_hp"]))
			_log("%s 恢复生命至 %d" % [p["name"], p["hp"]])
		"draw_2":
			draw_cards(pid, 2)
			_log("%s 抽 2 张牌" % players[pid]["name"])
		"buff_own_1":
			for lane in range(LANES):
				for unit in board[pid][lane]:
					unit["attack"] = int(unit.get("attack", 0)) + 1
					unit["health"] = int(unit.get("health", 0)) + 1
					unit["max_health"] = int(unit.get("max_health", 0)) + 1
			_log("%s 全军 +1/+1" % players[pid]["name"])
		_:
			_log("未知计策效果：%s" % effect)


func _deal_to_target(target: Dictionary, amount: int) -> void:
	if target.is_empty():
		return
	if target.has("nexus") and bool(target.get("nexus", false)):
		_deal_to_nexus(int(target.get("side", -1)), amount)
	else:
		var unit: Dictionary = _get_target_unit(target)
		if not unit.is_empty():
			_damage_unit(unit, amount)


func _damage_unit(unit: Dictionary, amount: int) -> void:
	var keywords: Array = unit.get("keywords", []) as Array
	var reduction: int = 1 if keywords.has("tough") else 0
	var damage: int = max(0, amount - reduction)
	unit["health"] = int(unit.get("health", 0)) - damage
	_log("%s 受到 %d 点伤害，剩余 %d 生命" % [unit.get("name", "武将"), damage, unit["health"]])
	if int(unit["health"]) <= 0:
		_remove_unit(unit)


func _remove_unit(unit: Dictionary) -> void:
	var uid: int = int(unit.get("uid", -1))
	for side in range(2):
		for lane in range(LANES):
			for i in range(board[side][lane].size()):
				if int(board[side][lane][i].get("uid", -1)) == uid:
					var dead: Dictionary = board[side][lane].pop_at(i)
					players[side]["graveyard"].append(dead)
					_log("%s 被击退" % dead.get("name", "武将"))
					return


func _deal_to_nexus(side: int, amount: int) -> void:
	if side < 0 or side > 1:
		return
	var p: Dictionary = players[side]
	var absorbed: int = min(int(p["shield"]), amount)
	p["shield"] = int(p["shield"]) - absorbed
	var real: int = amount - absorbed
	var hp_before: int = int(p["hp"])
	p["hp"] = hp_before - real
	if hp_before > 0 and int(p["hp"]) <= 0 and bool(p.get("lethal_guard", false)):
		p["lethal_guard"] = false
		p["hp"] = 1
		_log("空城计触发：%s 免疫本次致死伤害" % p["name"])
		return
	_log("%s 受到 %d 点伤害（护盾吸收 %d），剩余 %d 生命" % [p["name"], real, absorbed, p["hp"]])


func _resolve_attack(attacker_side: int, chosen_blockers: Dictionary) -> void:
	var defender_side: int = 1 - attacker_side
	_log("%s 发动进攻" % players[attacker_side]["name"])
	for lane in pending_attacks:
		var attackers: Array = board[attacker_side][lane].duplicate()
		var blocker_uid: int = int(chosen_blockers.get(lane, -1))
		var blocker: Dictionary = _get_unit_by_uid(blocker_uid) if blocker_uid != -1 else {}
		for attacker in attackers:
			if not bool(attacker.get("ready", false)) or not _unit_alive(attacker):
				continue
			var defender_player: Dictionary = players[defender_side]
			var bagua_chance: int = int(defender_player.get("meta", {}).get("talent_effects", {}).get("bagua_chance", 0))
			var bagua_max: int = 2 if _has_effect(defender_side, "bagua_two_triggers") else 1
			if bagua_chance > 0 and int(defender_player.get("bagua_triggers", 0)) < bagua_max:
				if rng.randf() * 100.0 < float(bagua_chance):
					defender_player["bagua_triggers"] = int(defender_player.get("bagua_triggers", 0)) + 1
					_log("八卦阵触发：%s 的攻击落空" % attacker.get("name", "武将"))
					attacker["ready"] = false
					continue
			if not blocker.is_empty() and _unit_alive(blocker):
				_fight(attacker, blocker)
			else:
				_deal_to_nexus(defender_side, int(attacker.get("attack", 0)))
				_log("%s 直击主公" % attacker.get("name", "武将"))
			attacker["ready"] = false


func _fight(attacker: Dictionary, defender: Dictionary) -> void:
	var attacker_keywords: Array = attacker.get("keywords", []) as Array
	var defender_keywords: Array = defender.get("keywords", []) as Array
	var a_reduction: int = 1 if defender_keywords.has("tough") else 0
	var d_reduction: int = 1 if attacker_keywords.has("tough") else 0
	var a_damage: int = max(0, int(attacker.get("attack", 0)) - a_reduction)
	var d_damage: int = max(0, int(defender.get("attack", 0)) - d_reduction)

	if attacker_keywords.has("swift"):
		_damage_unit(defender, a_damage)
		if _unit_alive(defender):
			_damage_unit(attacker, d_damage)
		else:
			_log("%s 迅捷先手击退 %s" % [attacker.get("name", "武将"), defender.get("name", "武将")])
	else:
		_damage_unit(defender, a_damage)
		_damage_unit(attacker, d_damage)


func _check_winner() -> void:
	for pid in range(2):
		var p: Dictionary = players[pid]
		if int(p["hp"]) <= 0 and bool(p.get("revive_token", false)):
			p["revive_token"] = false
			if rng.randf() * 100.0 < float(p.get("meta", {}).get("talent_effects", {}).get("qi_xing_revive", 77)):
				p["hp"] = int(p["max_hp"])
				_log("七星灯触发：%s 复活并恢复满血" % p["name"])
			else:
				_log("七星灯未能救回 %s" % p["name"])
	var hp0: int = int(players[0]["hp"])
	var hp1: int = int(players[1]["hp"])
	if hp0 > 0 and hp1 > 0:
		return
	phase = "over"
	if hp0 <= 0 and hp1 <= 0:
		winner = -2
		_log("对局结束：平局")
	elif hp0 <= 0:
		winner = 1
		_log("对局结束：%s 获胜" % players[1]["name"])
	else:
		winner = 0
		_log("对局结束：%s 获胜" % players[0]["name"])


func _log(message: String) -> void:
	match_log.append(message)
	if match_log.size() > 100:
		match_log.pop_front()
	logged.emit(message)
