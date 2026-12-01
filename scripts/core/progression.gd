extends RefCounted
class_name Progression

const MAX_GENERAL_LEVEL: int = 30
const MAX_TALENT_ROW: int = 6

var config: Dictionary = {}
var card_db: Dictionary = {}


func _init(progression_config: Dictionary, cards: Dictionary) -> void:
	config = progression_config
	card_db = cards


func ensure_profile(profile: Dictionary) -> void:
	if not profile.has("blue_crystals"):
		profile["blue_crystals"] = 120
	if not profile.has("purple_crystals"):
		profile["purple_crystals"] = 60
	if not profile.has("yellow_crystals"):
		profile["yellow_crystals"] = 0
	if not profile.has("unlocked_cards") or not profile["unlocked_cards"] is Array:
		profile["unlocked_cards"] = [
			"zhoubing", "qingqi", "huo_gong", "jiu_ji", "luo_shi",
			"kong_cheng_ji", "mu_bing", "jian_yi", "fang_tian_hua_ji", "chi_tu_ma",
			"shan_zei", "huang_jin_shi_bing", "huang_jin_li_shi",
			"guan_jun_gong_shou", "xi_liang_qi_bing", "nan_yang_shou_jun"
		]
	if not profile.has("unlocked_generals") or not profile["unlocked_generals"] is Array:
		profile["unlocked_generals"] = ["cao_cao", "liu_bei", "zhou_yu"]
	if not profile.has("general_levels") or not profile["general_levels"] is Dictionary:
		profile["general_levels"] = {}
	if not profile.has("general_talents") or not profile["general_talents"] is Dictionary:
		profile["general_talents"] = {}
	if not profile.has("unlocked_talents") or not profile["unlocked_talents"] is Array:
		profile["unlocked_talents"] = []


func is_card_unlocked(profile: Dictionary, id: String) -> bool:
	return profile["unlocked_cards"].has(id)


func is_general_unlocked(profile: Dictionary, id: String) -> bool:
	return profile["unlocked_generals"].has(id)


func card_unlock_cost(id: String) -> int:
	var base: int = int(config.get("costs", {}).get("basic_card", 40))
	var card: Dictionary = card_db.get(id, {})
	return base + int(card.get("cost", 0)) * 5


func general_unlock_cost() -> int:
	return int(config.get("costs", {}).get("general_unlock", 200))


func level_up_cost(level: int) -> int:
	var base: int = int(config.get("costs", {}).get("level_up_base", 40))
	var step: int = int(config.get("costs", {}).get("level_up_step", 10))
	return base + level * step


func talent_unlock_cost(row: int) -> int:
	var base: int = int(config.get("costs", {}).get("talent_base", 120))
	var step: int = int(config.get("costs", {}).get("talent_step", 60))
	return base + row * step


func unlock_card(profile: Dictionary, id: String) -> bool:
	if card_db.get(id, {}).is_empty() or is_card_unlocked(profile, id):
		return false
	var cost: int = card_unlock_cost(id)
	if int(profile["blue_crystals"]) < cost:
		return false
	profile["blue_crystals"] = int(profile["blue_crystals"]) - cost
	profile["unlocked_cards"].append(id)
	return true


func unlock_general(profile: Dictionary, id: String) -> bool:
	if not card_db.has(id) or is_general_unlocked(profile, id):
		return false
	var cost: int = general_unlock_cost()
	if int(profile["purple_crystals"]) < cost:
		return false
	profile["purple_crystals"] = int(profile["purple_crystals"]) - cost
	profile["unlocked_generals"].append(id)
	if not profile["general_levels"].has(id):
		profile["general_levels"][id] = 1
	return true


func general_level(profile: Dictionary, id: String) -> int:
	return clamp(int(profile["general_levels"].get(id, 1)), 1, MAX_GENERAL_LEVEL)


func level_up_general(profile: Dictionary, id: String) -> bool:
	if not is_general_unlocked(profile, id):
		return false
	var level: int = general_level(profile, id)
	if level >= MAX_GENERAL_LEVEL:
		return false
	var cost: int = level_up_cost(level)
	if int(profile["yellow_crystals"]) < cost:
		return false
	profile["yellow_crystals"] = int(profile["yellow_crystals"]) - cost
	profile["general_levels"][id] = level + 1
	return true


func talent_template_id(id: String) -> String:
	return str(config.get("general_talent_map", {}).get(id, "power"))


func talent_rows(id: String) -> Array:
	var templates: Dictionary = config.get("talent_templates", {})
	var rows: Variant = templates.get(talent_template_id(id), [])
	return rows if rows is Array else []


func selected_talents(profile: Dictionary, id: String) -> Array:
	var talents: Variant = profile["general_talents"].get(id, [])
	return talents if talents is Array else []


func unlock_talent(profile: Dictionary, id: String, row: int, option_index: int) -> bool:
	if row < 0 or row >= MAX_TALENT_ROW:
		return false
	if not is_general_unlocked(profile, id):
		return false
	if general_level(profile, id) < row + 1:
		return false
	var rows: Array = talent_rows(id)
	if row >= rows.size():
		return false
	var options: Array = rows[row]
	if option_index < 0 or option_index >= options.size():
		return false
	var chosen: Array = selected_talents(profile, id)
	if chosen.size() > row and str(chosen[row]) != "":
		return false
	var node: Dictionary = options[option_index]
	var node_key: String = "%s/%s" % [id, node.get("id", "")]
	if profile["unlocked_talents"].has(node_key):
		return false
	var cost: int = talent_unlock_cost(row)
	if int(profile["purple_crystals"]) < cost:
		return false
	profile["purple_crystals"] = int(profile["purple_crystals"]) - cost
	profile["unlocked_talents"].append(node_key)
	while chosen.size() <= row:
		chosen.append("")
	chosen[row] = str(node.get("id", ""))
	profile["general_talents"][id] = chosen
	return true


func effects_from_nodes(general_id: String, node_ids: Array) -> Dictionary:
	var effects: Dictionary = {}
	var rows: Array = talent_rows(general_id)
	for node_id in node_ids:
		var key: String = str(node_id)
		for row in rows:
			for option in row:
				if str(option.get("id", "")) == key:
					if option.has("effects") and option["effects"] is Dictionary:
						for effect in option["effects"].keys():
							var effect_key: String = str(effect)
							effects[effect_key] = int(effects.get(effect_key, 0)) + int(option["effects"][effect])
					else:
						var effect: String = str(option.get("effect", ""))
						effects[effect] = int(effects.get(effect, 0)) + int(option.get("value", 0))
					break
	return effects


func get_meta_config(profile: Dictionary, general_ids: Array) -> Dictionary:
	var max_level: int = 1
	var levels: Dictionary = {}
	for id in general_ids:
		var level: int = general_level(profile, str(id))
		levels[str(id)] = level
		max_level = max(max_level, level)
	var common: Dictionary = config.get("common_bonuses", {})
	var hp_bonus: int = int(float(max_level) * float(common.get("hp_per_level", 0.4)))
	var shield_bonus: int = int(max_level / max(1, int(common.get("shield_per_10_levels", 10))))
	var mana_bonus: int = int(max_level / max(1, int(common.get("mana_per_15_levels", 15))))
	var effects: Dictionary = {}
	for id in general_ids:
		var rows: Array = talent_rows(str(id))
		var chosen: Array = selected_talents(profile, str(id))
		for row in range(min(chosen.size(), rows.size())):
			var node_id: String = str(chosen[row])
			if node_id.is_empty():
				continue
			var options: Array = rows[row]
			for option in options:
				if str(option.get("id", "")) == node_id:
					if option.has("effects") and option["effects"] is Dictionary:
						for effect_key in option["effects"].keys():
							var key: String = str(effect_key)
							effects[key] = int(effects.get(key, 0)) + int(option["effects"][effect_key])
					else:
						var effect: String = str(option.get("effect", ""))
						effects[effect] = int(effects.get(effect, 0)) + int(option.get("value", 0))
					break
	return {
		"general_levels": levels,
		"hp_bonus": hp_bonus,
		"shield_bonus": shield_bonus,
		"mana_bonus": mana_bonus,
		"talent_effects": effects
	}


func settle_battle(profile: Dictionary, mode: String, result: int, _mission_id: String) -> Dictionary:
	var rewards: Dictionary = config.get("rewards", {})
	var granted: Dictionary = {"blue": 0, "purple": 0, "yellow": 0}
	if mode == "pvp":
		var yellow: int = int(rewards.get("pvp_loss_yellow", 25))
		if result == 0:
			yellow = int(rewards.get("pvp_win_yellow", 60))
		elif result == -2:
			yellow = int(rewards.get("pvp_draw_yellow", 35))
		profile["yellow_crystals"] = int(profile["yellow_crystals"]) + yellow
		granted["yellow"] = yellow
	elif result == 0:
		if mode == "run":
			granted["blue"] = int(rewards.get("run_win_blue", 30))
			granted["purple"] = int(rewards.get("run_win_purple", 15))
		else:
			granted["blue"] = int(rewards.get("single_win_blue", 40))
			granted["purple"] = int(rewards.get("single_win_purple", 10))
		profile["blue_crystals"] = int(profile["blue_crystals"]) + int(granted["blue"])
		profile["purple_crystals"] = int(profile["purple_crystals"]) + int(granted["purple"])
	return granted
