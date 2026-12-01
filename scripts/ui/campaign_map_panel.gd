extends Control
class_name CampaignMapPanel

signal battle_node_selected(mission: Dictionary)
signal reward_node_selected(node: Dictionary)
signal closed

var map_data: Dictionary = {}
var active_run: Dictionary = {}
var missions: Array = []
var card_db: Dictionary = {}
var node_box: VBoxContainer = null


func setup(map: Dictionary, run: Dictionary, all_missions: Array, db: Dictionary) -> void:
	map_data = map
	active_run = run
	missions = all_missions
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
	title.text = "%s · %s" % [map_data.get("theme", ""), map_data.get("name", "未命名战役")]
	title.add_theme_font_size_override("font_size", 24)
	root.add_child(title)
	var desc: Label = Label.new()
	desc.text = str(map_data.get("desc", ""))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(desc)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(scroll)
	node_box = VBoxContainer.new()
	node_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(node_box)
	_refresh_nodes()

	var close: Button = Button.new()
	close.text = "返回"
	close.pressed.connect(_on_close)
	root.add_child(close)


func _current_node_id() -> String:
	if str(active_run.get("map_id", "")) == str(map_data.get("id", "")):
		return str(active_run.get("node_id", map_data.get("start_node", "")))
	return str(map_data.get("start_node", ""))


func _cleared_nodes() -> Array:
	if str(active_run.get("map_id", "")) != str(map_data.get("id", "")):
		return []
	var cleared: Variant = active_run.get("cleared_nodes", [])
	return cleared if cleared is Array else []


func _refresh_nodes() -> void:
	_clear_children(node_box)
	var current: String = _current_node_id()
	var cleared: Array = _cleared_nodes()
	for node in map_data.get("nodes", []):
		var node_id: String = str(node.get("id", ""))
		var node_type: String = str(node.get("type", "normal"))
		var panel: PanelContainer = _make_panel(_node_color(node_type))
		var inner: VBoxContainer = VBoxContainer.new()
		panel.add_child(inner)
		var status: String = "已通过" if cleared.has(node_id) else ("当前" if node_id == current else "未解锁")
		var mission: Dictionary = _mission_for(str(node.get("mission_id", "")))
		var label: Label = Label.new()
		label.text = "%s · %s [%s]" % [_type_label(node_type), status, mission.get("name", _reward_label(node))]
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		inner.add_child(label)
		var enter: Button = Button.new()
		enter.text = "进入节点" if node_id == current else "未解锁"
		enter.disabled = node_id != current
		if node_type == "reward":
			enter.pressed.connect(reward_node_selected.emit.bind(node))
		else:
			enter.pressed.connect(battle_node_selected.emit.bind(mission))
		inner.add_child(enter)
		node_box.add_child(panel)


func _mission_for(mission_id: String) -> Dictionary:
	for mission in missions:
		if str(mission.get("id", "")) == mission_id:
			return mission
	return {}


func _reward_label(node: Dictionary) -> String:
	var ids: Array = node.get("rewards", [])
	var names: PackedStringArray = PackedStringArray()
	for id in ids:
		names.append(str(card_db.get(str(id), {}).get("name", id)))
	return " / ".join(names)


func _type_label(node_type: String) -> String:
	if node_type == "elite":
		return "精英"
	if node_type == "reward":
		return "奖励"
	if node_type == "boss":
		return "Boss"
	return "普通"


func _node_color(node_type: String) -> Color:
	if node_type == "elite":
		return Color(0.50, 0.35, 0.55)
	if node_type == "reward":
		return Color(0.45, 0.40, 0.20)
	if node_type == "boss":
		return Color(0.55, 0.20, 0.20)
	return Color(0.25, 0.35, 0.45)


func _make_panel(border: Color) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.10, 0.12, 0.15)
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _on_close() -> void:
	closed.emit()
	queue_free()
