extends RefCounted
class_name DeckValidator

const DECK_SIZE: int = 24
const MAX_COPIES: int = 2
const MAX_FACTIONS: int = 2
const MAX_LORDS: int = 2
const MAX_LORD_COPIES: int = 4
const MAX_LORD_LEVEL: int = 3


func is_general(card: Dictionary) -> bool:
	if str(card.get("type", "")) != "unit":
		return false
	var kind: String = str(card.get("kind", "general"))
	return kind == "general"


func validate(deck_ids: Array, card_db: Dictionary, lords: Array = []) -> Dictionary:
	var result: Dictionary = {
		"valid": false,
		"errors": [],
		"counts": {},
		"factions": [],
		"lord_ids": []
	}
	var errors: Array = result["errors"]
	var counts: Dictionary = result["counts"]
	var factions: Array = result["factions"]
	var lord_ids: Array = result["lord_ids"]

	if deck_ids.size() != DECK_SIZE:
		errors.append("卡组需要 %d 张牌，当前 %d 张" % [DECK_SIZE, deck_ids.size()])

	for id in deck_ids:
		var key: String = str(id)
		var card: Dictionary = card_db.get(key, {})
		if card.is_empty():
			errors.append("未知卡牌：%s" % key)
			continue
		counts[key] = int(counts.get(key, 0)) + 1
		var faction: String = str(card.get("faction", "群雄"))
		if not factions.has(faction):
			factions.append(faction)

	for key in counts.keys():
		if int(counts[key]) > MAX_COPIES:
			errors.append("%s 超过 %d 张上限" % [card_db[key].get("name", key), MAX_COPIES])
	if factions.size() > MAX_FACTIONS:
		errors.append("卡组最多包含 %d 个势力，当前 %d 个" % [MAX_FACTIONS, factions.size()])

	var effective_lords: Array = lords.duplicate()
	if effective_lords.is_empty():
		for id in deck_ids:
			if bool(card_db.get(id, {}).get("leader", false)) and not effective_lords.has(str(id)):
				effective_lords.append(str(id))
	for id in effective_lords:
		var key: String = str(id)
		if not lord_ids.has(key):
			lord_ids.append(key)
		var card: Dictionary = card_db.get(key, {})
		if card.is_empty():
			errors.append("主公 %s 不在卡池中" % key)
		elif not is_general(card):
			errors.append("%s 不是武将，不能作为主公" % card.get("name", key))
		elif not counts.has(key):
			errors.append("主公 %s 不在卡组中" % card.get("name", key))

	if lord_ids.is_empty():
		errors.append("至少选择 1 名主公武将")
	elif lord_ids.size() > MAX_LORDS:
		errors.append("最多选择 %d 名主公武将" % MAX_LORDS)
	var lord_copies: int = 0
	for id in lord_ids:
		lord_copies += int(counts.get(id, 0))
	if lord_copies > MAX_LORD_COPIES:
		errors.append("主公卡合计最多 %d 张，当前 %d 张" % [MAX_LORD_COPIES, lord_copies])

	result["valid"] = errors.is_empty()
	return result


func suggest_lords(card_db: Dictionary, deck_ids: Array = []) -> Array:
	var candidates: Array = []
	for id in (deck_ids if not deck_ids.is_empty() else card_db.keys()):
		var card: Dictionary = card_db.get(str(id), {})
		if is_general(card):
			candidates.append(str(id))
	candidates.sort_custom(func(a, b):
		return int(card_db[a].get("cost", 99)) < int(card_db[b].get("cost", 99))
	)
	var result: Array = []
	for id in candidates:
		if result.size() >= MAX_LORDS:
			break
		if deck_ids.is_empty() or deck_ids.has(id):
			result.append(id)
	return result


func make_starter_deck(card_db: Dictionary) -> Array:
	var lords: Array = suggest_lords(card_db)
	if lords.is_empty():
		return []
	var leader_id: String = str(lords[0])
	var deck: Array = [leader_id, leader_id]
	var main_faction: String = str(card_db[leader_id].get("faction", "群雄"))
	for id in card_db.keys():
		var card: Dictionary = card_db[id]
		var key: String = str(id)
		if key == leader_id:
			continue
		var faction: String = str(card.get("faction", "群雄"))
		if faction != main_faction and faction != "群雄":
			continue
		for _i in range(MAX_COPIES):
			if deck.size() >= DECK_SIZE:
				break
			deck.append(key)
	for id in card_db.keys():
		if deck.size() >= DECK_SIZE:
			break
		var key: String = str(id)
		if deck.count(key) < MAX_COPIES:
			deck.append(key)
	return deck.slice(0, DECK_SIZE)


func deck_summary(deck_ids: Array, card_db: Dictionary, lords: Array = []) -> String:
	var report: Dictionary = validate(deck_ids, card_db, lords)
	var factions: Array = report["factions"]
	var lord_names: PackedStringArray = PackedStringArray()
	for id in report["lord_ids"]:
		lord_names.append(str(card_db.get(id, {}).get("name", id)))
	var faction_text: PackedStringArray = PackedStringArray()
	for faction in factions:
		faction_text.append(str(faction))
	return "%d/%d 张 · 势力：%s · 主公：%s · %s" % [
		deck_ids.size(), DECK_SIZE,
		"/".join(faction_text) if faction_text.size() > 0 else "无",
		"/".join(lord_names) if lord_names.size() > 0 else "未选择",
		"合法" if bool(report["valid"]) else "未合法"
	]
