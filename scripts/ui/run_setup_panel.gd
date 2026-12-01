extends Control
class_name RunSetupPanel

signal initial_deck_chosen(deck_data: Dictionary)

var run_id: String = ""
var run_starts: Array = []
var card_db: Dictionary = {}


func setup(target_run_id: String, starts: Array, db: Dictionary) -> void:
	run_id = target_run_id
	run_starts = starts
	card_db = db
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
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	var title: Label = Label.new()
	title.text = "选择初始卡组 · 连续战役将从这里开始"
	title.add_theme_font_size_override("font_size", 24)
	root.add_child(title)
	var hint: Label = Label.new()
	hint.text = "初始卡组较小，每关胜利后可选择 1 张奖励牌的 2 张副本，最终成长为完整卡组。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	var box: VBoxContainer = VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)

	for start in run_starts:
		if str(start.get("run_id", "")) != run_id:
			continue
		var panel: PanelContainer = _make_panel(Color(0.10, 0.12, 0.15), Color(0.45, 0.36, 0.20))
		var inner: VBoxContainer = VBoxContainer.new()
		panel.add_child(inner)
		var name_label: Label = Label.new()
		name_label.text = str(start.get("name", "未命名初始卡组"))
		name_label.add_theme_font_size_override("font_size", 20)
		inner.add_child(name_label)
		var info: Label = Label.new()
		info.text = _describe_deck(start)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(info)
		var desc: Label = Label.new()
		desc.text = str(start.get("desc", ""))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(desc)
		var choose: Button = Button.new()
		choose.text = "使用此初始卡组"
		choose.pressed.connect(_on_choose.bind(start))
		inner.add_child(choose)
		box.add_child(panel)

	var close: Button = Button.new()
	close.text = "返回"
	close.pressed.connect(queue_free)
	root.add_child(close)


func _describe_deck(start: Dictionary) -> String:
	var cards: Array = start.get("cards", [])
	var factions: Array = []
	var leader_id: String = str(start.get("leader", ""))
	var leader_name: String = str(card_db.get(leader_id, {}).get("name", leader_id))
	for id in cards:
		var faction: String = str(card_db.get(id, {}).get("faction", "群雄"))
		if not factions.has(faction):
			factions.append(faction)
	var faction_text: PackedStringArray = PackedStringArray()
	for faction in factions:
		faction_text.append(str(faction))
	return "%d 张 · 势力：%s · 预设主公：%s（下一步可任选武将）" % [cards.size(), "/".join(faction_text), leader_name]


func _on_choose(start: Dictionary) -> void:
	initial_deck_chosen.emit({
		"name": str(start.get("name", "初始卡组")),
		"cards": (start.get("cards", []) as Array).duplicate()
	})
	queue_free()


func _make_panel(bg: Color, border: Color) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", style)
	return panel
