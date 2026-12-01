extends Control
class_name DeckBuilderPanel

signal deck_saved(deck_data: Dictionary, slot_index: int)

var card_db: Dictionary = {}
var deck_ids: Array = []
var lord_ids: Array = []
var deck_name: String = "编队1"
var slot_index: int = 0
var filter: String = "全部"
var validator: DeckValidator = DeckValidator.new()
var unlocked_ids: Array = []

var name_line: LineEdit
var summary_label: Label
var error_label: Label
var hint_label: Label
var collection_box: VBoxContainer
var deck_box: VBoxContainer


func setup(db: Dictionary, deck_data: Dictionary, target_slot: int, unlocked: Array = []) -> void:
	card_db = db
	slot_index = target_slot
	unlocked_ids = unlocked.duplicate()
	if not deck_data.is_empty():
		deck_ids = deck_data.get("cards", []).duplicate()
		deck_name = str(deck_data.get("name", "编队%d" % (target_slot + 1)))
		var saved_lords: Variant = deck_data.get("lords", [])
		lord_ids = saved_lords.duplicate() if saved_lords is Array else []
	if deck_ids.is_empty():
		deck_ids = validator.make_starter_deck(card_db)
	if lord_ids.is_empty():
		lord_ids = validator.suggest_lords(card_db, deck_ids)
	_build_ui()
	_refresh()


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.05, 0.07, 0.97)
	add_child(bg)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	var title: Label = Label.new()
	title.text = "卡组编队 · 最多 %d 张 / 单卡 %d 张 / 最多 %d 势力 / 仅 1 种主公" % [
		DeckValidator.DECK_SIZE, DeckValidator.MAX_COPIES, DeckValidator.MAX_FACTIONS
	]
	title.add_theme_font_size_override("font_size", 22)
	root.add_child(title)

	var top_row: HBoxContainer = HBoxContainer.new()
	root.add_child(top_row)
	name_line = LineEdit.new()
	name_line.text = deck_name
	name_line.placeholder_text = "卡组名称"
	name_line.custom_minimum_size = Vector2(220, 0)
	top_row.add_child(name_line)
	summary_label = Label.new()
	summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(summary_label)

	error_label = Label.new()
	error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error_label.add_theme_font_size_override("font_size", 13)
	root.add_child(error_label)

	var filter_row: HBoxContainer = HBoxContainer.new()
	for f in ["全部", "魏", "蜀", "吴", "群雄"]:
		var button: Button = Button.new()
		button.text = f
		button.pressed.connect(_set_filter.bind(f))
		filter_row.add_child(button)
	root.add_child(filter_row)

	var content: HBoxContainer = HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 10)
	root.add_child(content)

	var collection_panel: PanelContainer = _make_panel(Color(0.10, 0.12, 0.15), Color(0.35, 0.32, 0.20))
	collection_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var collection_outer: VBoxContainer = VBoxContainer.new()
	collection_panel.add_child(collection_outer)
	var collection_title: Label = Label.new()
	collection_title.text = "卡池（点击加入）"
	collection_outer.add_child(collection_title)
	var collection_scroll: ScrollContainer = ScrollContainer.new()
	collection_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	collection_outer.add_child(collection_scroll)
	collection_box = VBoxContainer.new()
	collection_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	collection_scroll.add_child(collection_box)
	content.add_child(collection_panel)

	var deck_panel: PanelContainer = _make_panel(Color(0.10, 0.12, 0.15), Color(0.20, 0.38, 0.45))
	deck_panel.custom_minimum_size = Vector2(300, 0)
	var deck_outer: VBoxContainer = VBoxContainer.new()
	deck_panel.add_child(deck_outer)
	var deck_title: Label = Label.new()
	deck_title.text = "当前编队（点击移除）"
	deck_outer.add_child(deck_title)
	var deck_scroll: ScrollContainer = ScrollContainer.new()
	deck_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	deck_outer.add_child(deck_scroll)
	deck_box = VBoxContainer.new()
	deck_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck_scroll.add_child(deck_box)
	content.add_child(deck_panel)

	var button_row: HBoxContainer = HBoxContainer.new()
	root.add_child(button_row)
	var auto_button: Button = Button.new()
	auto_button.text = "生成推荐编队"
	auto_button.pressed.connect(_on_auto_fill)
	button_row.add_child(auto_button)
	var clear_button: Button = Button.new()
	clear_button.text = "清空"
	clear_button.pressed.connect(_on_clear)
	button_row.add_child(clear_button)
	var save_button: Button = Button.new()
	save_button.text = "保存编队"
	save_button.pressed.connect(_on_save)
	button_row.add_child(save_button)
	var close_button: Button = Button.new()
	close_button.text = "取消"
	close_button.pressed.connect(queue_free)
	button_row.add_child(close_button)
	hint_label = Label.new()
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button_row.add_child(hint_label)


func _make_panel(bg: Color, border: Color) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _set_filter(value: String) -> void:
	filter = value
	_refresh()


func _refresh() -> void:
	if card_db.is_empty():
		return
	var report: Dictionary = validator.validate(deck_ids, card_db, lord_ids)
	summary_label.text = validator.deck_summary(deck_ids, card_db, lord_ids)
	var errors: Array = report["errors"]
	if errors.is_empty():
		error_label.text = "校验通过，可以保存。"
		error_label.modulate = Color(0.45, 0.95, 0.55)
	else:
		var texts: PackedStringArray = PackedStringArray()
		for error in errors:
			texts.append("• " + str(error))
		error_label.text = "\n".join(texts)
		error_label.modulate = Color(1.0, 0.55, 0.45)

	_clear_children(collection_box)
	var ids: Array = card_db.keys()
	ids.sort_custom(func(a, b):
		return int(card_db[a].get("cost", 0)) < int(card_db[b].get("cost", 0))
	)
	for id in ids:
		var card: Dictionary = card_db[id]
		if not unlocked_ids.is_empty() and not unlocked_ids.has(str(id)):
			continue
		if filter != "全部" and str(card.get("faction", "")) != filter:
			continue
		var count: int = deck_ids.count(str(id))
		var button: Button = Button.new()
		var card_type: String = str(card.get("type", ""))
		var stat: String = str(card.get("effect", ""))
		if card_type == "unit":
			stat = "%d/%d" % [card.get("attack", 0), card.get("health", 0)]
		elif card_type == "equipment":
			stat = "装备 +%d/+%d" % [card.get("attack_bonus", 0), card.get("health_bonus", 0)]
		button.text = "%s [%d] %s %s · 已放入 %d/%d%s" % [
			card.get("name", id), card.get("cost", 0), card.get("faction", ""), stat,
			count, DeckValidator.MAX_COPIES, " · 主公" if lord_ids.has(str(id)) else ""
		]
		button.tooltip_text = str(card.get("text", ""))
		button.pressed.connect(_add_card.bind(str(id)))
		collection_box.add_child(button)

	_clear_children(deck_box)
	var seen: Array = []
	for id in deck_ids:
		var key: String = str(id)
		if seen.has(key):
			continue
		seen.append(key)
		var count: int = deck_ids.count(key)
		var card: Dictionary = card_db.get(key, {})
		var row: HBoxContainer = HBoxContainer.new()
		var remove_button: Button = Button.new()
		remove_button.text = "%s ×%d  [移除]" % [card.get("name", key), count]
		remove_button.pressed.connect(_remove_card.bind(key))
		row.add_child(remove_button)
		if validator.is_general(card):
			var lord_button: Button = Button.new()
			lord_button.text = "取消主公" if lord_ids.has(key) else "设为主公"
			lord_button.disabled = not lord_ids.has(key) and lord_ids.size() >= DeckValidator.MAX_LORDS
			lord_button.pressed.connect(_toggle_lord.bind(key))
			row.add_child(lord_button)
		deck_box.add_child(row)



func _add_card(id: String) -> void:
	if deck_ids.size() >= DeckValidator.DECK_SIZE:
		hint_label.text = "卡组已满 %d 张" % DeckValidator.DECK_SIZE
		return
	if deck_ids.count(id) >= DeckValidator.MAX_COPIES:
		hint_label.text = "单卡最多 %d 张" % DeckValidator.MAX_COPIES
		return
	var card: Dictionary = card_db.get(id, {})
	var faction: String = str(card.get("faction", "群雄"))
	var factions: Array = []
	for existing in deck_ids:
		var f: String = str(card_db.get(existing, {}).get("faction", "群雄"))
		if not factions.has(f):
			factions.append(f)
	if not factions.has(faction):
		factions.append(faction)
	if factions.size() > DeckValidator.MAX_FACTIONS:
		hint_label.text = "卡组最多 %d 个势力" % DeckValidator.MAX_FACTIONS
		return
	deck_ids.append(id)
	hint_label.text = "已加入：%s" % card.get("name", id)
	_refresh()


func _remove_card(id: String) -> void:
	deck_ids.remove_at(deck_ids.find(id))
	if deck_ids.count(id) == 0:
		lord_ids.erase(id)
	hint_label.text = "已移除一张：%s" % card_db.get(id, {}).get("name", id)
	_refresh()


func _toggle_lord(id: String) -> void:
	if lord_ids.has(id):
		lord_ids.erase(id)
		hint_label.text = "已取消主公：%s" % card_db.get(id, {}).get("name", id)
	elif lord_ids.size() < DeckValidator.MAX_LORDS:
		lord_ids.append(id)
		hint_label.text = "已设为主公：%s" % card_db.get(id, {}).get("name", id)
	else:
		hint_label.text = "最多选择 %d 名主公" % DeckValidator.MAX_LORDS
	_refresh()


func _on_auto_fill() -> void:
	var suggested: Array = validator.make_starter_deck(card_db)
	deck_ids.clear()
	for id in suggested:
		if deck_ids.size() >= DeckValidator.DECK_SIZE:
			break
		if unlocked_ids.is_empty() or unlocked_ids.has(str(id)):
			deck_ids.append(id)
	for id in card_db.keys():
		if deck_ids.size() >= DeckValidator.DECK_SIZE:
			break
		if unlocked_ids.is_empty() or unlocked_ids.has(str(id)):
			if deck_ids.count(str(id)) < DeckValidator.MAX_COPIES:
				deck_ids.append(str(id))
	lord_ids = validator.suggest_lords(card_db, deck_ids)
	hint_label.text = "已生成推荐编队"
	_refresh()


func _on_clear() -> void:
	deck_ids.clear()
	lord_ids.clear()
	hint_label.text = "已清空"
	_refresh()


func _on_save() -> void:
	var report: Dictionary = validator.validate(deck_ids, card_db)
	if not bool(report["valid"]):
		hint_label.text = "编队未通过校验，无法保存"
		return
	var data: Dictionary = {
		"name": name_line.text.strip_edges() if name_line.text.strip_edges() != "" else "编队%d" % (slot_index + 1),
		"cards": deck_ids.duplicate(),
		"lords": lord_ids.duplicate()
	}
	deck_saved.emit(data, slot_index)
	queue_free()


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
