extends Control
class_name StargazePanel

signal stargaze_chosen(index: int)

var card_db: Dictionary = {}
var options: Array = []


func setup(option_cards: Array, db: Dictionary) -> void:
	card_db = db
	options = option_cards.duplicate(true)
	_build_ui()


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.05, 0.10, 0.97)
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
	title.text = "观星 · 选择 1 张加入手牌"
	title.add_theme_font_size_override("font_size", 24)
	root.add_child(title)
	var hint: Label = Label.new()
	hint.text = "未选择的牌会被标记为已观星，然后洗回牌堆。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint)

	var row: HBoxContainer = HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 12)
	root.add_child(row)
	for i in range(options.size()):
		var card: Dictionary = options[i]
		var panel: PanelContainer = PanelContainer.new()
		var style: StyleBoxFlat = StyleBoxFlat.new()
		style.bg_color = Color(0.10, 0.12, 0.18)
		style.border_color = Color(0.35, 0.55, 0.85)
		style.set_border_width_all(1)
		style.set_corner_radius_all(6)
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.content_margin_top = 10
		style.content_margin_bottom = 10
		panel.add_theme_stylebox_override("panel", style)
		var inner: VBoxContainer = VBoxContainer.new()
		panel.add_child(inner)
		var name_label: Label = Label.new()
		name_label.text = "%s [%d]" % [card.get("name", ""), card.get("cost", 0)]
		name_label.add_theme_font_size_override("font_size", 18)
		inner.add_child(name_label)
		var info: Label = Label.new()
		var stat: String = "%d/%d" % [card.get("attack", 0), card.get("health", 0)]
		if str(card.get("type", "")) == "spell":
			stat = str(card.get("effect", ""))
		elif str(card.get("type", "")) == "equipment":
			stat = "装备"
		info.text = "%s · %s" % [card.get("faction", ""), stat]
		inner.add_child(info)
		var text: Label = Label.new()
		text.text = str(card.get("text", ""))
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_vertical = Control.SIZE_EXPAND_FILL
		inner.add_child(text)
		var choose: Button = Button.new()
		choose.text = "选择此牌"
		choose.pressed.connect(_on_choose.bind(i))
		inner.add_child(choose)
		row.add_child(panel)


func _on_choose(index: int) -> void:
	stargaze_chosen.emit(index)
	queue_free()
