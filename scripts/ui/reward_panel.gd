extends Control
class_name RewardPanel

signal reward_chosen(card_id: String)

var card_ids: Array = []
var card_db: Dictionary = {}
var current_deck: Array = []


func setup(ids: Array, db: Dictionary, deck: Array) -> void:
	card_db = db
	current_deck = deck.duplicate()
	var available: Array = []
	for id in ids:
		if current_deck.count(str(id)) < 2:
			available.append(str(id))
	card_ids = available if not available.is_empty() else ids.duplicate()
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
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)
	var title: Label = Label.new()
	title.text = "战斗胜利 · 选择 1 张奖励牌"
	title.add_theme_font_size_override("font_size", 24)
	root.add_child(title)
	var hint: Label = Label.new()
	hint.text = "所选卡牌的 2 张副本会加入本轮连续战役卡组。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint)

	var row: HBoxContainer = HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 14)
	root.add_child(row)
	for id in card_ids:
		var card: Dictionary = card_db.get(id, {})
		var panel: PanelContainer = _make_panel(Color(0.11, 0.12, 0.16), Color(0.45, 0.36, 0.20))
		var inner: VBoxContainer = VBoxContainer.new()
		panel.add_child(inner)
		var name_label: Label = Label.new()
		name_label.text = str(card.get("name", id))
		name_label.add_theme_font_size_override("font_size", 20)
		inner.add_child(name_label)
		var card_type: String = str(card.get("type", ""))
		var stat: String = str(card.get("effect", ""))
		if card_type == "unit":
			stat = "%d/%d" % [card.get("attack", 0), card.get("health", 0)]
		elif card_type == "equipment":
			stat = "装备 +%d/+%d" % [card.get("attack_bonus", 0), card.get("health_bonus", 0)]
		var info: Label = Label.new()
		info.text = "[%d 计策] %s · %s" % [card.get("cost", 0), card.get("faction", ""), stat]
		inner.add_child(info)
		var text: Label = Label.new()
		text.text = str(card.get("text", ""))
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_vertical = Control.SIZE_EXPAND_FILL
		inner.add_child(text)
		var choose: Button = Button.new()
		choose.text = "加入 2 张副本"
		choose.pressed.connect(_on_choose.bind(str(id)))
		inner.add_child(choose)
		row.add_child(panel)


func _on_choose(id: String) -> void:
	reward_chosen.emit(id)
	queue_free()


func _make_panel(bg: Color, border: Color) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", style)
	return panel
