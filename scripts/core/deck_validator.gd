extends RefCounted
class_name DeckValidator

const DECK_SIZE: int = 24
const MAX_COPIES: int = 2
const MAX_FACTIONS: int = 2


func validate(deck_ids: Array, card_db: Dictionary) -> Dictionary:
	var result: Dictionary = {
		"valid": false,
		"errors": [],
		"counts": {},
		"factions": [],
		"leader_ids": []
	}
	var errors: Array = result["errors"]
	var counts: Dictionary = result["counts"]
	var factions: Array = result["factions"]
	var leader_ids: Array = result["leader_ids"]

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
		if bool(card.get("leader", false)) and not leader_ids.has(key):
			leader_ids.append(key)

	for key in counts.keys():
		if int(counts[key]) > MAX_COPIES:
			errors.append("%s 超过 %d 张上限" % [card_db[key].get("name", key), MAX_COPIES])
	if factions.size() > MAX_FACTIONS:
		errors.append("卡组最多包含 %d 个势力，当前 %d 个" % [MAX_FACTIONS, factions.size()])
	if leader_ids.size() != 1:
		errors.append("卡组必须且只能包含 1 种主公卡")
	else:
		var leader_count: int = int(counts.get(leader_ids[0], 0))
		if leader_count < 1 or leader_count > MAX_COPIES:
			errors.append("主公卡只能放 1 到 %d 张" % MAX_COPIES)

	result["valid"] = errors.is_empty()
	return result


func make_starter_deck(card_db: Dictionary) -> Array:
	var deck: Array = []
	var leader_id: String = ""
	var candidates: Array = []
	for id in card_db.keys():
		var card: Dictionary = card_db[id]
		if bool(card.get("leader", false)):
			if leader_id.is_empty() or int(card.get("cost", 99)) < int(card_db[leader_id].get("cost", 99)):
				leader_id = str(id)
			candidates.append({"id": str(id), "cost": int(card.get("cost", 0)), "faction": str(card.get("faction", "群雄"))})
	if leader_id.is_empty():
		return deck

	var main_faction: String = str(card_db[leader_id].get("faction", "群雄"))
	deck.append(leader_id)
	deck.append(leader_id)

	candidates.sort_custom(func(a, b):
		return int(card_db[a].get("cost", 0)) < int(card_db[b].get("cost", 0))
	)
	for item in candidates:
		var id: String = str(item.get("id", ""))
		if id == leader_id:
			continue
		var faction: String = str(item.get("faction", "群雄"))
		if faction != main_faction and faction != "群雄":
			continue
		for _i in range(MAX_COPIES):
			if deck.size() >= DECK_SIZE:
				break
			deck.append(id)

	for id in card_db.keys():
		if deck.size() >= DECK_SIZE:
			break
		var key: String = str(id)
		if deck.count(key) < MAX_COPIES:
			deck.append(key)
	return deck.slice(0, DECK_SIZE)


func deck_summary(deck_ids: Array, card_db: Dictionary) -> String:
	var report: Dictionary = validate(deck_ids, card_db)
	var factions: Array = report["factions"]
	var leader_ids: Array = report["leader_ids"]
	var leader_name: String = "未选择"
	if leader_ids.size() > 0:
		leader_name = str(card_db.get(leader_ids[0], {}).get("name", leader_ids[0]))
	var faction_text: PackedStringArray = PackedStringArray()
	for faction in factions:
		faction_text.append(str(faction))
	return "%d/%d 张 · 势力：%s · 主公：%s · %s" % [
		deck_ids.size(), DECK_SIZE,
		"/".join(faction_text) if faction_text.size() > 0 else "无",
		leader_name,
		"合法" if bool(report["valid"]) else "未合法"
	]
