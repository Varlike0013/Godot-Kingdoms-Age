extends Control
class_name LordSelectPanel

signal lord_chosen(lord_id: String)

var card_db: Dictionary = {}
var general_ids: Array = []


func setup(deck_ids: Array, db: Dictionary, validator: DeckValidator) -> void:
	card_db = db
	general_ids.clear()
	for id in deck_ids:
		var key: String = str(id)
		if not general_ids.has(key) and validator.is_general(card_db.get(key, {})):
			general_ids.append(key)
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
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var title: Label = Label.new()
	title.text = "选择主公武将 · 任意武将都可以成为主公"
	title.add_theme_font_size_override("font_size", 24)
	root.add_child(title)
	var hint: Label = Label.new()
	hint.text = "主公等级从 1 开始，每通过一关提升 1 级，最高 3 级。等级提供技能点并强化被动效果。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)

	for id in general_ids:
		var card: Dictionary = card_db.get(id, {})
		var passive: Dictionary = card.get("lord_passive", {"effect": "power", "values": [1, 2, 3]})
		var button: Button = Button.new()
		button.text = "%s [%d] %s · %d/%d · 被动：%s" % [
			card.get("name", id), card.get("cost", 0), card.get("faction", ""),
			card.get("attack", 0), card.get("health", 0), _passive_label(str(passive.get("effect", "power")))
		]
		button.tooltip_text = str(card.get("text", ""))
		button.pressed.connect(_on_choose.bind(id))
		box.add_child(button)


func _passive_label(effect: String) -> String:
	if effect == "draw":
		return "额外抽牌"
	if effect == "shield":
		return "每回合护盾"
	if effect == "heal":
		return "每回合治疗"
	return "新武将 +技能点/+技能点"


func _on_choose(id: String) -> void:
	lord_chosen.emit(id)
	queue_free()
