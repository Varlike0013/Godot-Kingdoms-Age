extends RefCounted
class_name AiController

const EASY: String = "easy"
const NORMAL: String = "normal"
const HARD: String = "hard"

var engine: BattleEngine
var pid: int = 1
var difficulty: String = NORMAL
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(battle_engine: BattleEngine, controller_pid: int = 1, seed_value: int = 7, ai_difficulty: String = NORMAL) -> void:
	engine = battle_engine
	pid = controller_pid
	difficulty = _normalize_difficulty(ai_difficulty)
	rng.seed = seed_value


func take_turn() -> void:
	if engine == null or engine.winner != -1 or engine.current_player != pid or engine.phase != "action":
		return
	var guard: int = 0
	while guard < 24:
		guard += 1
		var index: int = _pick_affordable_card()
		if index < 0:
			break
		var card: Dictionary = engine.players[pid]["hand"][index]
		var ok: bool = false
		if str(card.get("type", "")) == "equipment":
			var own_unit: Dictionary = _pick_equip_target()
			if own_unit.is_empty():
				ok = true
			else:
				ok = engine.apply_command({
					"type": "equip_card",
					"pid": pid,
					"hand_index": index,
					"target": {
						"side": pid, "lane": int(own_unit.get("lane", 0)),
						"uid": int(own_unit.get("uid", -1))
					}
				})
		else:
			ok = engine.apply_command({
				"type": "play_card",
				"pid": pid,
				"hand_index": index,
				"lane": _pick_lane(card),
				"target": _pick_target(card)
			})
		if not ok or engine.winner != -1:
			break
	engine.apply_command({"type": "end_turn", "pid": pid})


func respond_to_spell() -> void:
	if engine == null or engine.winner != -1 or engine.phase != "respond" or engine.current_player != pid:
		return
	var allowed: Array = engine.response_allowed_speeds
	var hand: Array = engine.players[pid]["hand"]
	var mana: int = int(engine.players[pid]["mana"])
	for i in range(hand.size()):
		var card: Dictionary = hand[i]
		if str(card.get("type", "")) != "spell":
			continue
		if not allowed.has(str(card.get("speed", BattleEngine.SPEED_BURST))):
			continue
		if int(card.get("cost", 0)) > mana:
			continue
		if engine.apply_command({
			"type": "play_card",
			"pid": pid,
			"hand_index": i,
			"lane": -1,
			"target": _pick_response_target(card)
		}):
			return
	engine.apply_command({"type": "pass_response", "pid": pid})


func respond_to_stargaze() -> void:
	if engine == null or engine.winner != -1 or engine.phase != "stargaze" or engine.current_player != pid:
		return
	var options: Array = engine.pending_stargaze
	if options.is_empty():
		engine.apply_command({"type": "choose_stargaze", "pid": pid, "index": -1})
		return
	var index: int = rng.randi_range(0, options.size() - 1)
	engine.apply_command({"type": "choose_stargaze", "pid": pid, "index": index})


func respond_to_attack() -> void:
	if engine == null or engine.winner != -1 or engine.phase != "block" or engine.current_player != pid:
		return
	for lane in engine.pending_attacks.duplicate():
		var blocker_uid: int = _pick_blocker(int(lane))
		if not engine.apply_command({
			"type": "declare_blocker",
			"pid": pid,
			"lane": int(lane),
			"uid": blocker_uid
		}):
			engine.apply_command({
				"type": "declare_blocker",
				"pid": pid,
				"lane": int(lane),
				"uid": -1
			})


func _normalize_difficulty(value: String) -> String:
	var v: String = value.strip_edges().to_lower()
	if v == "简单" or v == "easy":
		return EASY
	if v == "困难" or v == "hard":
		return HARD
	return NORMAL


func _pick_affordable_card() -> int:
	var hand: Array = engine.players[pid]["hand"]
	var mana: int = int(engine.players[pid]["mana"])
	var candidates: Array = []
	for i in range(hand.size()):
		var card: Dictionary = hand[i]
		if int(card.get("cost", 0)) <= mana:
			candidates.append(i)
	if candidates.is_empty():
		return -1
	if difficulty == EASY:
		return candidates[rng.randi_range(0, candidates.size() - 1)]
	var best_index: int = candidates[0]
	var best_score: int = -9999
	for i in candidates:
		var score: int = _score_card(hand[i])
		if score > best_score:
			best_score = score
			best_index = i
	return best_index


func _score_card(card: Dictionary) -> int:
	var cost: int = int(card.get("cost", 0))
	var score: int = cost * 2
	var keywords: Array = card.get("keywords", []) as Array
	if keywords.has("charge"):
		score += 5
	if keywords.has("draw"):
		score += 4
	if keywords.has("swift"):
		score += 2
	if str(card.get("type", "")) == "spell":
		score += 3
	if difficulty == HARD:
		for lord in engine.players[pid]["lords"]:
			if str(lord.get("id", "")) == str(card.get("id", "")):
				score += 3
				break
	return score


func _pick_equip_target() -> Dictionary:
	for lane in range(BattleEngine.LANES):
		if not engine.board[pid][lane].is_empty():
			var unit: Dictionary = engine.board[pid][lane][0].duplicate()
			unit["lane"] = lane
			return unit
	return {}


func _pick_response_target(card: Dictionary) -> Variant:
	var effect: String = str(card.get("effect", ""))
	if effect == "damage_3" or effect == "damage_2" or effect == "damage_1_unit":
		return _pick_target(card)
	return null


func _pick_lane(card: Dictionary) -> int:
	if str(card.get("type", "")) != "unit":
		return 0
	var enemy: int = 1 - pid
	var counts: Array = []
	for lane in range(BattleEngine.LANES):
		counts.append(engine.board[enemy][lane].size())
	if difficulty == EASY:
		return rng.randi_range(0, BattleEngine.LANES - 1)
	var min_count: int = counts.min()
	var candidates: Array = []
	for lane in range(BattleEngine.LANES):
		var preferred: bool = counts[lane] == min_count
		if difficulty == HARD and engine.board[pid][lane].size() >= 2:
			preferred = true
		if preferred:
			candidates.append(lane)
	return candidates[rng.randi_range(0, candidates.size() - 1)]


func _pick_target(card: Dictionary) -> Variant:
	var effect: String = str(card.get("effect", ""))
	if effect != "damage_3" and effect != "damage_2" and effect != "damage_1_unit":
		return null
	var enemy: int = 1 - pid
	var weakest_uid: int = -1
	var weakest_lane: int = -1
	var weakest_hp: int = 9999
	for lane in range(BattleEngine.LANES):
		for unit in engine.board[enemy][lane]:
			var hp: int = int(unit.get("health", 0))
			if hp < weakest_hp:
				weakest_hp = hp
				weakest_lane = lane
				weakest_uid = int(unit.get("uid", -1))
	if weakest_uid != -1:
		return {"side": enemy, "lane": weakest_lane, "uid": weakest_uid}
	return {"side": enemy, "nexus": true}


func _pick_blocker(lane: int) -> int:
	var units: Array = engine.board[pid][lane]
	if units.is_empty():
		return -1
	if difficulty == EASY and rng.randi_range(0, 2) == 0:
		return -1
	var attacker_power: int = 0
	for unit in engine.board[1 - pid][lane]:
		if bool(unit.get("ready", false)):
			attacker_power += int(unit.get("attack", 0))
	var best_uid: int = int(units[0].get("uid", -1))
	var best_score: int = -9999
	for unit in units:
		var score: int = int(unit.get("health", 0)) * 2 + int(unit.get("attack", 0))
		if difficulty == HARD:
			if int(unit.get("attack", 0)) >= attacker_power:
				score += 10
			if int(unit.get("health", 0)) > attacker_power:
				score += 6
		if score > best_score:
			best_score = score
			best_uid = int(unit.get("uid", -1))
	return best_uid
