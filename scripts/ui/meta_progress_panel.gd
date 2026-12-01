extends Control
class_name MetaProgressPanel

signal profile_changed

var profile: Dictionary = {}
var card_db: Dictionary = {}
var progression: Progression = null
var selected_general: String = ""

var currency_label: Label
var card_box: VBoxContainer
var general_box: VBoxContainer
var talent_box: VBoxContainer


func setup(profile_ref: Dictionary, db: Dictionary, meta: Progression) -> void:
	profile = profile_ref
	card_db = db
	progression = meta
	if selected_general.is_empty():
		selected_general = str(profile.get("unlocked_generals", ["cao_cao"])[0]) if not profile.get("unlocked_generals", []).is_empty() else "cao_cao"
	_build_ui()


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.05, 0.07, 0.97)
	add_child(bg)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	var title: Label = Label.new()
	title.text = "局外养成 · 卡牌解锁 / 武将升级 / 专属天赋"
	title.add_theme_font_size_override("font_size", 22)
	root.add_child(title)
	currency_label = Label.new()
	root.add_child(currency_label)

	var content: HBoxContainer = HBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	root.add_child(content)

	var card_panel: PanelContainer = _make_panel(Color(0.10, 0.12, 0.15), Color(0.25, 0.40, 0.55))
	card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card_outer: VBoxContainer = VBoxContainer.new()
	card_panel.add_child(card_outer)
	card_outer.add_child(_title_label("蓝晶 · 基础卡牌解锁"))
	card_box = _make_scroll_box(card_outer)
	content.add_child(card_panel)

	var general_panel: PanelContainer = _make_panel(Color(0.10, 0.12, 0.15), Color(0.50, 0.35, 0.55))
	general_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var general_outer: VBoxContainer = VBoxContainer.new()
	general_panel.add_child(general_outer)
	general_outer.add_child(_title_label("紫晶解锁 · 黄晶升级（上限 30 级）"))
	general_box = _make_scroll_box(general_outer)
	content.add_child(general_panel)

	var talent_panel: PanelContainer = _make_panel(Color(0.10, 0.12, 0.15), Color(0.55, 0.42, 0.20))
	talent_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var talent_outer: VBoxContainer = VBoxContainer.new()
	talent_panel.add_child(talent_outer)
	talent_outer.add_child(_title_label("武将专属天赋树 · 最多 6 行，每行 1 项"))
	talent_box = _make_scroll_box(talent_outer)
	content.add_child(talent_panel)

	var close: Button = Button.new()
	close.text = "关闭"
	close.pressed.connect(queue_free)
	root.add_child(close)

	_refresh()


func _title_label(text: String) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 16)
	return label


func _make_scroll_box(parent: Node) -> VBoxContainer:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	return box


func _refresh() -> void:
	currency_label.text = "蓝晶：%d    紫晶：%d    黄晶：%d" % [
		profile.get("blue_crystals", 0), profile.get("purple_crystals", 0), profile.get("yellow_crystals", 0)
	]
	_refresh_cards()
	_refresh_generals()
	_refresh_talents()


func _refresh_cards() -> void:
	_clear_children(card_box)
	for id in card_db.keys():
		var card: Dictionary = card_db[id]
		if progression.is_general(card):
			continue
		var key: String = str(id)
		var row: HBoxContainer = HBoxContainer.new()
		var label: Label = Label.new()
		label.text = "%s [%d]" % [card.get("name", key), card.get("cost", 0)]
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		if progression.is_card_unlocked(profile, key):
			var owned: Label = Label.new()
			owned.text = "已解锁"
			row.add_child(owned)
		else:
			var button: Button = Button.new()
			button.text = "解锁 %d 蓝晶" % progression.card_unlock_cost(key)
			button.disabled = int(profile.get("blue_crystals", 0)) < progression.card_unlock_cost(key)
			button.pressed.connect(_unlock_card.bind(key))
			row.add_child(button)
		card_box.add_child(row)


func _refresh_generals() -> void:
	_clear_children(general_box)
	for id in card_db.keys():
		var card: Dictionary = card_db[id]
		if not progression.is_general(card):
			continue
		var key: String = str(id)
		var panel: PanelContainer = PanelContainer.new()
		var inner: VBoxContainer = VBoxContainer.new()
		panel.add_child(inner)
		var name_button: Button = Button.new()
		name_button.text = "%s [%d] · Lv.%d" % [
			card.get("name", key), card.get("cost", 0), progression.general_level(profile, key)
		]
		name_button.pressed.connect(_select_general.bind(key))
		inner.add_child(name_button)
		if not progression.is_general_unlocked(profile, key):
			var unlock: Button = Button.new()
			unlock.text = "解锁武将 %d 紫晶" % progression.general_unlock_cost()
			unlock.disabled = int(profile.get("purple_crystals", 0)) < progression.general_unlock_cost()
			unlock.pressed.connect(_unlock_general.bind(key))
			inner.add_child(unlock)
		else:
			var level: int = progression.general_level(profile, key)
			var up: Button = Button.new()
			up.text = "升级到 Lv.%d · %d 黄晶" % [level + 1, progression.level_up_cost(level)]
			up.disabled = level >= Progression.MAX_GENERAL_LEVEL or int(profile.get("yellow_crystals", 0)) < progression.level_up_cost(level)
			up.pressed.connect(_level_up.bind(key))
			inner.add_child(up)
		general_box.add_child(panel)


func _refresh_talents() -> void:
	_clear_children(talent_box)
	if selected_general.is_empty() or not profile.get("unlocked_generals", []).has(selected_general):
		var label: Label = Label.new()
		label.text = "请先解锁并选择一名武将"
		talent_box.add_child(label)
		return
	var level: int = progression.general_level(profile, selected_general)
	var rows: Array = progression.talent_rows(selected_general)
	var chosen: Array = progression.selected_talents(profile, selected_general)
	for row in range(rows.size()):
		var row_label: Label = Label.new()
		row_label.text = "第 %d 行 · 需要武将 Lv.%d" % [row + 1, row + 1]
		talent_box.add_child(row_label)
		var options: Array = rows[row]
		var button_row: HBoxContainer = HBoxContainer.new()
		for i in range(options.size()):
			var node: Dictionary = options[i]
			var node_id: String = str(node.get("id", ""))
			var selected: bool = row < chosen.size() and str(chosen[row]) == node_id
			var button: Button = Button.new()
			button.text = ("✓ " if selected else "") + str(node.get("name", node_id))
			button.tooltip_text = "%s +%d" % [node.get("effect", ""), node.get("value", 0)]
			button.disabled = selected or level < row + 1 or int(profile.get("purple_crystals", 0)) < progression.talent_unlock_cost(row)
			if not selected and level >= row + 1:
				button.pressed.connect(_unlock_talent.bind(row, i))
			button_row.add_child(button)
		talent_box.add_child(button_row)


func _select_general(id: String) -> void:
	selected_general = id
	_refresh()


func _unlock_card(id: String) -> void:
	if progression.unlock_card(profile, id):
		profile_changed.emit()
		_refresh()


func _unlock_general(id: String) -> void:
	if progression.unlock_general(profile, id):
		selected_general = id
		profile_changed.emit()
		_refresh()


func _level_up(id: String) -> void:
	if progression.level_up_general(profile, id):
		profile_changed.emit()
		_refresh()


func _unlock_talent(row: int, option: int) -> void:
	if progression.unlock_talent(profile, selected_general, row, option):
		profile_changed.emit()
		_refresh()


func _make_panel(bg: Color, border: Color) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
