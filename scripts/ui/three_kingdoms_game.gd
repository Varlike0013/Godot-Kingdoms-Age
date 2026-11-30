extends Control
class_name ThreeKingdomsGameUI

const CARD_DB_PATH: String = "res://data/cards.json"
const CAMPAIGN_PATH: String = "res://data/campaign.json"
const RUN_STARTS_PATH: String = "res://data/run_starts.json"
const PROFILE_PATH: String = "user://sanguo_profile.json"
const PVP_SEED: int = 20261130
const DECK_SLOTS: int = 3

var card_db: Dictionary = {}
var missions: Array = []
var run_starts: Array = []
var profile: Dictionary = {"completed": [], "decks": [], "active_deck": 0, "active_run": {}, "completed_runs": []}
var deck_validator: DeckValidator = DeckValidator.new()

var engine: BattleEngine = null
var ai: AiController = null
var network: NetworkSession = null
var deck_builder: DeckBuilderPanel = null
var run_setup_panel: RunSetupPanel = null
var reward_panel: RewardPanel = null

var mode: String = ""
var current_mission: Dictionary = {}
var local_battle_pid: int = 0
var pending_pvp: bool = false
var pending_network_commands: Array = []
var pvp_decks: Dictionary = {}
var pvp_local_deck: Array = []
var selected_hand_index: int = -1
var target_mode: bool = false
var blocking_lane: int = -1
var is_busy: bool = false
var reward_pending: bool = false

var title_label: Label
var status_label: Label
var hint_label: Label
var mission_box: VBoxContainer
var deck_button: Button
var hand_box: HBoxContainer
var log_label: RichTextLabel
var end_turn_button: Button
var auto_play_button: Button
var ip_line: LineEdit
var net_status_label: Label
var lane_rows: Array = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_load_data()
	_build_ui()
	_show_main_menu()
	_refresh_all()


func _load_data() -> void:
	var cards_raw: Variant = _read_json(CARD_DB_PATH)
	if cards_raw is Array:
		for item in cards_raw:
			if item is Dictionary:
				var id: String = str(item.get("id", ""))
				if not id.is_empty():
					card_db[id] = item

	var campaigns: Variant = _read_json(CAMPAIGN_PATH)
	if campaigns is Array:
		missions = campaigns
	var starts: Variant = _read_json(RUN_STARTS_PATH)
	if starts is Array:
		run_starts = starts

	if FileAccess.file_exists(PROFILE_PATH):
		var saved: Variant = _read_json(PROFILE_PATH)
		if saved is Dictionary:
			profile = saved
	if not profile.has("completed") or not profile["completed"] is Array:
		profile["completed"] = []
	if not profile.has("decks") or not profile["decks"] is Array or profile["decks"].is_empty():
		profile["decks"] = []
		var starter: Dictionary = {
			"name": "默认编队",
			"cards": deck_validator.make_starter_deck(card_db)
		}
		for i in range(DECK_SLOTS):
			profile["decks"].append(starter.duplicate(true))
	if profile["decks"].size() < DECK_SLOTS:
		for i in range(profile["decks"].size(), DECK_SLOTS):
			profile["decks"].append({
				"name": "编队%d" % (i + 1),
				"cards": deck_validator.make_starter_deck(card_db)
			})
	if not profile.has("active_deck"):
		profile["active_deck"] = 0
	profile["active_deck"] = clamp(int(profile["active_deck"]), 0, DECK_SLOTS - 1)
	if not profile.has("active_run") or not profile["active_run"] is Dictionary:
		profile["active_run"] = {"run_id": "", "stage": 0, "deck": [], "name": ""}
	if not profile.has("completed_runs") or not profile["completed_runs"] is Array:
		profile["completed_runs"] = []
	_save_profile()


func _read_json(path: String) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parser: JSON = JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return null
	return parser.data


func _save_profile() -> void:
	var file: FileAccess = FileAccess.open(PROFILE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(profile))


func _build_ui() -> void:
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.07, 0.08, 0.11, 1.0)
	add_child(bg)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var root: VBoxContainer = VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	title_label = Label.new()
	title_label.text = "三国卡牌 · 群雄逐鹿"
	title_label.add_theme_font_size_override("font_size", 26)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title_label)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 15)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(status_label)

	var top_row: HBoxContainer = HBoxContainer.new()
	top_row.custom_minimum_size = Vector2(0, 190)
	top_row.add_theme_constant_override("separation", 10)
	root.add_child(top_row)

	var mission_panel: PanelContainer = _make_panel(Color(0.12, 0.14, 0.18), Color(0.45, 0.36, 0.20))
	mission_panel.custom_minimum_size = Vector2(330, 0)
	var mission_outer: VBoxContainer = VBoxContainer.new()
	mission_panel.add_child(mission_outer)
	var mission_title: Label = Label.new()
	mission_title.text = "战役选择（点击开始单机对战）"
	mission_outer.add_child(mission_title)
	var mission_scroll: ScrollContainer = ScrollContainer.new()
	mission_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mission_outer.add_child(mission_scroll)
	mission_box = VBoxContainer.new()
	mission_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mission_scroll.add_child(mission_box)
	deck_button = Button.new()
	deck_button.text = "卡组编队"
	deck_button.pressed.connect(_on_open_deck_builder)
	mission_outer.add_child(deck_button)
	top_row.add_child(mission_panel)

	var top_spacer: Control = Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(top_spacer)

	var board_panel: PanelContainer = _make_panel(Color(0.10, 0.11, 0.14), Color(0.30, 0.32, 0.38))
	board_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var board_box: VBoxContainer = VBoxContainer.new()
	board_panel.add_child(board_box)
	for lane in range(BattleEngine.LANES):
		board_box.add_child(_make_lane_row(lane))
	root.add_child(board_panel)

	var network_panel: PanelContainer = _make_panel(Color(0.12, 0.14, 0.18), Color(0.20, 0.38, 0.45))
	network_panel.custom_minimum_size = Vector2(260, 0)
	var network_box: VBoxContainer = VBoxContainer.new()
	network_panel.add_child(network_box)
	var network_title: Label = Label.new()
	network_title.text = "联机 PvP（ENet）"
	network_box.add_child(network_title)
	ip_line = LineEdit.new()
	ip_line.text = "127.0.0.1"
	ip_line.placeholder_text = "主机 IP"
	network_box.add_child(ip_line)
	var host_button: Button = Button.new()
	host_button.text = "主机开局（等待对手）"
	host_button.pressed.connect(_on_host_pressed)
	network_box.add_child(host_button)
	var join_button: Button = Button.new()
	join_button.text = "加入主机"
	join_button.pressed.connect(_on_join_pressed)
	network_box.add_child(join_button)
	net_status_label = Label.new()
	net_status_label.text = "未连接"
	net_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	network_box.add_child(net_status_label)
	top_row.add_child(network_panel)

	var bottom_row: HBoxContainer = HBoxContainer.new()
	bottom_row.custom_minimum_size = Vector2(0, 175)
	bottom_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_row.add_theme_constant_override("separation", 10)
	root.add_child(bottom_row)

	var hand_panel: PanelContainer = _make_panel(Color(0.11, 0.12, 0.16), Color(0.35, 0.30, 0.18))
	hand_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hand_outer: VBoxContainer = VBoxContainer.new()
	hand_panel.add_child(hand_outer)
	var hand_title: Label = Label.new()
	hand_title.text = "手牌：点击卡牌后选择路线或目标"
	hand_outer.add_child(hand_title)
	hand_box = HBoxContainer.new()
	hand_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_box.add_theme_constant_override("separation", 6)
	hand_outer.add_child(hand_box)
	bottom_row.add_child(hand_panel)

	var log_panel: PanelContainer = _make_panel(Color(0.10, 0.11, 0.14), Color(0.25, 0.27, 0.32))
	log_panel.custom_minimum_size = Vector2(330, 0)
	var log_outer: VBoxContainer = VBoxContainer.new()
	log_panel.add_child(log_outer)
	var log_title: Label = Label.new()
	log_title.text = "战报"
	log_outer.add_child(log_title)
	log_label = RichTextLabel.new()
	log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_label.scroll_active = true
	log_label.add_theme_font_size_override("normal_font_size", 13)
	log_outer.add_child(log_label)
	bottom_row.add_child(log_panel)

	var button_row: HBoxContainer = HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 8)
	root.add_child(button_row)
	end_turn_button = Button.new()
	end_turn_button.text = "结束回合 / 发动进攻"
	end_turn_button.custom_minimum_size = Vector2(210, 40)
	end_turn_button.pressed.connect(_on_end_turn_pressed)
	button_row.add_child(end_turn_button)
	auto_play_button = Button.new()
	auto_play_button.text = "自动出牌（战役）"
	auto_play_button.pressed.connect(_on_auto_play_pressed)
	button_row.add_child(auto_play_button)
	var back_button: Button = Button.new()
	back_button.text = "返回选择"
	back_button.pressed.connect(_back_to_menu)
	button_row.add_child(back_button)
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


func _make_lane_row(lane: int) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.custom_minimum_size = Vector2(0, 86)
	row.add_theme_constant_override("separation", 8)

	var side0_nexus: Button = Button.new()
	side0_nexus.custom_minimum_size = Vector2(130, 76)
	side0_nexus.pressed.connect(_on_nexus_pressed.bind(0))
	var side0_units: HBoxContainer = HBoxContainer.new()
	side0_units.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side0_units.add_theme_constant_override("separation", 4)

	var lane_label: Label = Label.new()
	lane_label.text = "第%d路" % (lane + 1)
	lane_label.custom_minimum_size = Vector2(54, 0)
	lane_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var side1_units: HBoxContainer = HBoxContainer.new()
	side1_units.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side1_units.add_theme_constant_override("separation", 4)
	var side1_nexus: Button = Button.new()
	side1_nexus.custom_minimum_size = Vector2(130, 76)
	side1_nexus.pressed.connect(_on_nexus_pressed.bind(1))

	var lane_button: Button = Button.new()
	lane_button.text = "出牌到此路"
	lane_button.custom_minimum_size = Vector2(92, 76)
	lane_button.pressed.connect(_on_lane_pressed.bind(lane))

	row.add_child(side0_nexus)
	row.add_child(side0_units)
	row.add_child(lane_label)
	row.add_child(side1_units)
	row.add_child(side1_nexus)
	row.add_child(lane_button)
	lane_rows.append({
		"row": row,
		"side0_units": side0_units,
		"side1_units": side1_units,
		"side0_nexus": side0_nexus,
		"side1_nexus": side1_nexus,
		"lane_button": lane_button
	})
	return row


func _show_main_menu() -> void:
	_clear_node(mission_box)
	var single_total: int = 0
	for mission in missions:
		if str(mission.get("type", "single")) == "single":
			single_total += 1
	var intro: Label = Label.new()
	intro.text = "单关卡战役：%d/%d 已完成" % [profile["completed"].size(), single_total]
	mission_box.add_child(intro)

	var pvp_info: Label = Label.new()
	pvp_info.text = "PvP 编队：%s\n%s" % [
		_active_deck_name(), deck_validator.deck_summary(_get_active_deck(), card_db)
	]
	pvp_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mission_box.add_child(pvp_info)
	if deck_button != null:
		deck_button.text = "PvP 卡组编队 · 槽位 %d/%d：%s" % [
			int(profile["active_deck"]) + 1, DECK_SLOTS, _active_deck_name()
		]

	var single_title: Label = Label.new()
	single_title.text = "— 单关卡战役（双方卡组由开发者指定）—"
	mission_box.add_child(single_title)
	for mission in missions:
		if str(mission.get("type", "single")) != "single":
			continue
		var button: Button = Button.new()
		var done: bool = profile["completed"].has(str(mission.get("id", "")))
		button.text = ("✓ " if done else "") + str(mission.get("name", "未命名战役")) + " · 难度：" + _difficulty_label(str(mission.get("difficulty", "normal")))
		button.tooltip_text = str(mission.get("desc", ""))
		button.pressed.connect(_on_mission_pressed.bind(mission))
		mission_box.add_child(button)

	var run_title: Label = Label.new()
	run_title.text = "— 连续战役（选择初始卡组，逐关成长）—"
	mission_box.add_child(run_title)
	var run_info: Label = Label.new()
	run_info.text = _run_progress_text()
	run_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mission_box.add_child(run_info)
	for mission in missions:
		if str(mission.get("type", "")) != "run":
			continue
		var button: Button = Button.new()
		var state: Dictionary = _run_stage_state(mission)
		button.text = "%s %s · 难度：%s" % [
			state["mark"], mission.get("name", "未命名关卡"),
			_difficulty_label(str(mission.get("difficulty", "normal")))
		]
		button.tooltip_text = str(mission.get("desc", "")) + "\n" + str(run_info.text)
		button.disabled = not bool(state["enabled"])
		button.pressed.connect(_on_mission_pressed.bind(mission))
		mission_box.add_child(button)


func _on_mission_pressed(mission: Dictionary) -> void:
	if str(mission.get("type", "single")) == "run":
		_on_run_stage_pressed(mission)
		return
	_start_campaign(mission, mission.get("player_deck", []))


func _active_deck_data() -> Dictionary:
	if profile["decks"].is_empty():
		return {"name": "编队1", "cards": []}
	var index: int = clamp(int(profile["active_deck"]), 0, profile["decks"].size() - 1)
	var data: Variant = profile["decks"][index]
	return data if data is Dictionary else {"name": "编队%d" % (index + 1), "cards": []}


func _active_deck_name() -> String:
	return str(_active_deck_data().get("name", "未命名编队"))


func _get_active_deck() -> Array:
	var cards: Variant = _active_deck_data().get("cards", [])
	return cards if cards is Array else []


func _active_deck_valid() -> bool:
	return bool(deck_validator.validate(_get_active_deck(), card_db)["valid"])


func _speed_name(value: String) -> String:
	if value == "fast":
		return "快速"
	if value == "slow":
		return "慢速"
	return "疾速"


func _difficulty_label(value: String) -> String:
	if value == "easy" or value == "简单":
		return "简单"
	if value == "hard" or value == "困难":
		return "困难"
	return "普通"


func _on_open_deck_builder() -> void:
	_open_deck_builder(int(profile["active_deck"]))


func _open_deck_builder(slot_index: int) -> void:
	if deck_builder != null and is_instance_valid(deck_builder):
		deck_builder.queue_free()
	deck_builder = DeckBuilderPanel.new()
	deck_builder.name = "DeckBuilder"
	add_child(deck_builder)
	var slot_data: Dictionary = profile["decks"][clamp(slot_index, 0, profile["decks"].size() - 1)]
	deck_builder.setup(card_db, slot_data, slot_index)
	deck_builder.deck_saved.connect(_on_deck_saved)


func _on_deck_saved(deck_data: Dictionary, slot_index: int) -> void:
	profile["decks"][slot_index] = deck_data
	profile["active_deck"] = slot_index
	_save_profile()
	_show_main_menu()
	_set_hint("编队已保存：%s" % deck_data.get("name", ""))


func _start_campaign(mission: Dictionary, player_deck: Array) -> void:
	current_mission = mission
	mode = "campaign"
	local_battle_pid = 0
	selected_hand_index = -1
	target_mode = false
	blocking_lane = -1
	is_busy = false
	reward_pending = false
	_disconnect_network()
	_close_run_panels()

	engine = BattleEngine.new(card_db, int(mission.get("seed", 1)))
	_connect_engine()
	engine.setup([
		{
			"name": str(mission.get("player_name", "我方")),
			"faction": str(mission.get("player_faction", "群雄")),
			"leader": str(mission.get("player_leader", "")),
			"deck_ids": player_deck.duplicate(),
			"hp": int(mission.get("player_hp", BattleEngine.DEFAULT_NEXUS_HP))
		},
		{
			"name": str(mission.get("enemy_name", "敌方")),
			"faction": str(mission.get("enemy_faction", "群雄")),
			"leader": str(mission.get("enemy_leader", "")),
			"deck_ids": mission.get("enemy_deck", []),
			"hp": int(mission.get("enemy_hp", BattleEngine.DEFAULT_NEXUS_HP))
		}
	])
	ai = AiController.new(
		engine, 1, int(mission.get("seed", 1)) + 77, str(mission.get("difficulty", "normal"))
	)
	_set_hint("战役开始：%s（AI：%s）" % [
		mission.get("name", ""), _difficulty_label(str(mission.get("difficulty", "normal")))
	])
	_refresh_all()


func _run_total(run_id: String) -> int:
	var total: int = 0
	for mission in missions:
		if str(mission.get("run_id", "")) == run_id:
			total = max(total, int(mission.get("run_index", 0)))
	return total


func _run_progress_text() -> String:
	var run_id: String = str(profile["active_run"].get("run_id", ""))
	if profile["completed_runs"].has(run_id) and run_id != "":
		return "连续战役「%s」已完成，可从第一关重新开始。" % run_id
	if run_id.is_empty():
		return "尚未开始连续战役；从第一关选择初始卡组。"
	var deck: Array = profile["active_run"].get("deck", [])
	return "当前「%s」第 %d/%d 关 · 卡组 %d 张 · %s" % [
		run_id, int(profile["active_run"].get("stage", 1)), _run_total(run_id),
		deck.size(), str(profile["active_run"].get("name", ""))
	]


func _run_stage_state(mission: Dictionary) -> Dictionary:
	var run_id: String = str(mission.get("run_id", ""))
	var stage: int = int(mission.get("run_index", 1))
	var active: Dictionary = profile["active_run"]
	if profile["completed_runs"].has(run_id):
		return {"mark": "[可重开]" if stage == 1 else "[已完成]", "enabled": stage == 1}
	if str(active.get("run_id", "")) != run_id or (active.get("deck", []) as Array).is_empty():
		return {"mark": "[开始]" if stage == 1 else "[未解锁]", "enabled": stage == 1}
	var current_stage: int = int(active.get("stage", 1))
	if current_stage > stage:
		return {"mark": "[已完成]", "enabled": false}
	if current_stage == stage:
		return {"mark": "[可玩]", "enabled": true}
	return {"mark": "[未解锁]", "enabled": false}


func _on_run_stage_pressed(mission: Dictionary) -> void:
	var run_id: String = str(mission.get("run_id", ""))
	var stage: int = int(mission.get("run_index", 1))
	var active: Dictionary = profile["active_run"]
	if str(active.get("run_id", "")) != run_id or (active.get("deck", []) as Array).is_empty():
		if stage == 1:
			_open_run_setup(run_id, mission)
		else:
			_set_hint("请先从第一关选择初始卡组")
		return
	if int(active.get("stage", 1)) != stage:
		_set_hint("当前可挑战第 %d 关" % int(active.get("stage", 1)))
		return
	_start_campaign(mission, active.get("deck", []))


func _open_run_setup(run_id: String, mission: Dictionary) -> void:
	_close_run_panels()
	run_setup_panel = RunSetupPanel.new()
	run_setup_panel.name = "RunSetup"
	add_child(run_setup_panel)
	run_setup_panel.setup(run_id, run_starts, card_db)
	run_setup_panel.initial_deck_chosen.connect(_on_initial_deck_chosen.bind(mission))


func _on_initial_deck_chosen(deck_data: Dictionary, mission: Dictionary) -> void:
	profile["active_run"] = {
		"run_id": str(mission.get("run_id", "")),
		"stage": int(mission.get("run_index", 1)),
		"name": str(deck_data.get("name", "初始卡组")),
		"deck": (deck_data.get("cards", []) as Array).duplicate()
	}
	var run_id: String = str(mission.get("run_id", ""))
	profile["completed_runs"].erase(run_id)
	_save_profile()
	_set_hint("已选择初始卡组：%s" % deck_data.get("name", ""))
	_start_campaign(mission, profile["active_run"]["deck"])


func _close_run_panels() -> void:
	if run_setup_panel != null and is_instance_valid(run_setup_panel):
		run_setup_panel.queue_free()
	run_setup_panel = null
	if reward_panel != null and is_instance_valid(reward_panel):
		reward_panel.queue_free()
	reward_panel = null


func _on_reward_chosen(card_id: String) -> void:
	var active: Dictionary = profile["active_run"]
	var deck: Array = active.get("deck", [])
	deck.append(card_id)
	deck.append(card_id)
	active["deck"] = deck
	var run_id: String = str(active.get("run_id", ""))
	var stage: int = int(active.get("stage", 1))
	var total: int = int(current_mission.get("run_total", _run_total(run_id)))
	if stage >= total:
		if not profile["completed_runs"].has(run_id):
			profile["completed_runs"].append(run_id)
		active["stage"] = total + 1
		_set_hint("连续战役完成！最终卡组已保存。")
	else:
		active["stage"] = stage + 1
		_set_hint("已获得 %s ×2，第 %d 关已解锁。" % [card_db.get(card_id, {}).get("name", card_id), stage + 1])
	profile["active_run"] = active
	reward_pending = false
	_save_profile()
	_show_main_menu()
	_refresh_all()


func _ensure_network() -> void:
	if network != null:
		return
	network = NetworkSession.new()
	network.name = "NetworkSession"
	add_child(network)
	network.connected.connect(_on_network_connected)
	network.command_received.connect(_on_network_command)
	network.deck_received.connect(_on_network_deck_received)
	network.connection_failed.connect(_on_network_failed)


func _disconnect_network() -> void:
	if network != null:
		network.close()


func _prepare_pvp() -> bool:
	if not _active_deck_valid():
		_set_hint("当前编队未通过校验，无法联机；请先编辑卡组")
		_open_deck_builder(int(profile["active_deck"]))
		return false
	mode = "pvp"
	pending_pvp = true
	pvp_decks.clear()
	pvp_local_deck = _get_active_deck().duplicate()
	selected_hand_index = -1
	target_mode = false
	blocking_lane = -1
	engine = null
	ai = null
	return true


func _on_host_pressed() -> void:
	if not _prepare_pvp():
		return
	_ensure_network()
	local_battle_pid = 0
	if not network.host_game():
		pending_pvp = false
		_set_hint("无法启动主机，请检查端口 %d 是否被占用" % NetworkSession.PORT)
	else:
		net_status_label.text = "已开房，等待对手加入…"


func _on_join_pressed() -> void:
	if not _prepare_pvp():
		return
	_ensure_network()
	local_battle_pid = 1
	if not network.join_game(ip_line.text):
		pending_pvp = false
		_set_hint("无法连接主机")
	else:
		net_status_label.text = "正在连接 %s…" % ip_line.text


func _on_network_connected(battle_pid: int) -> void:
	local_battle_pid = battle_pid
	net_status_label.text = "已连接，你的势力编号：%d（等待双方卡组）" % (battle_pid + 1)
	pvp_decks[battle_pid] = pvp_local_deck.duplicate()
	network.send_deck(pvp_local_deck)


func _on_network_deck_received(sender_pid: int, deck_ids: Array) -> void:
	if mode != "pvp" or not pending_pvp:
		return
	var sender_battle_pid: int = 0 if sender_pid == 1 else 1
	pvp_decks[sender_battle_pid] = deck_ids.duplicate()
	net_status_label.text = "已收到双方卡组，准备开局…"
	_begin_pvp_match()


func _on_network_failed(message: String) -> void:
	net_status_label.text = message
	_set_hint(message)


func _on_network_command(cmd: Dictionary) -> void:
	if engine == null or mode != "pvp":
		pending_network_commands.append(cmd)
		return
	selected_hand_index = -1
	target_mode = false
	blocking_lane = -1
	engine.apply_command(cmd)
	_refresh_all()


func _begin_pvp_match() -> void:
	if not pending_pvp or pvp_decks.size() < 2:
		return
	pending_pvp = false
	current_mission = {"id": "pvp", "name": "联机对战"}
	selected_hand_index = -1
	target_mode = false
	blocking_lane = -1
	is_busy = false
	ai = null
	var deck0: Array = pvp_decks.get(0, [])
	var deck1: Array = pvp_decks.get(1, [])
	engine = BattleEngine.new(card_db, PVP_SEED)
	_connect_engine()
	engine.setup([
		{"name": "玩家一", "deck_ids": deck0.duplicate(), "hp": 22},
		{"name": "玩家二", "deck_ids": deck1.duplicate(), "hp": 22}
	])
	for cmd in pending_network_commands:
		engine.apply_command(cmd)
	pending_network_commands.clear()
	_set_hint("联机对局开始，双方使用各自编队")
	_refresh_all()


func _connect_engine() -> void:
	if engine == null:
		return
	engine.state_changed.connect(_on_engine_state_changed)
	engine.logged.connect(_on_engine_logged)


func _on_engine_state_changed() -> void:
	_refresh_all()
	if engine == null:
		return
	if mode == "campaign" and engine.winner == 0 and not reward_pending:
		if str(current_mission.get("type", "single")) == "run":
			reward_pending = true
			_show_reward_panel()
		else:
			var mission_id: String = str(current_mission.get("id", ""))
			if not mission_id.is_empty() and not profile["completed"].has(mission_id):
				profile["completed"].append(mission_id)
				_save_profile()
				_show_main_menu()
				_set_hint("战役胜利！已记录进度")
	if mode == "campaign" and ai != null and engine.winner == -1 and engine.current_player == ai.pid and not is_busy:
		is_busy = true
		if engine.phase == "block":
			_run_ai_block()
		elif engine.phase == "respond":
			_run_ai_respond()
		else:
			_run_ai_turn()


func _on_engine_logged(message: String) -> void:
	_set_hint(message)


func _show_reward_panel() -> void:
	await get_tree().create_timer(0.5).timeout
	if engine == null or engine.winner != 0 or not reward_pending:
		return
	_close_run_panels()
	reward_panel = RewardPanel.new()
	reward_panel.name = "RewardPanel"
	add_child(reward_panel)
	var rewards: Array = current_mission.get("rewards", [])
	var deck: Array = profile["active_run"].get("deck", [])
	reward_panel.setup(rewards, card_db, deck)
	reward_panel.reward_chosen.connect(_on_reward_chosen)


func _run_ai_turn() -> void:
	await get_tree().create_timer(0.45).timeout
	if ai != null and engine != null and engine.winner == -1 and engine.phase == "action" and engine.current_player == ai.pid:
		ai.take_turn()
	is_busy = false
	_refresh_all()


func _run_ai_block() -> void:
	await get_tree().create_timer(0.35).timeout
	if ai != null and engine != null and engine.winner == -1 and engine.phase == "block" and engine.current_player == ai.pid:
		ai.respond_to_attack()
	is_busy = false
	_refresh_all()


func _run_ai_respond() -> void:
	await get_tree().create_timer(0.35).timeout
	if ai != null and engine != null and engine.winner == -1 and engine.phase == "respond" and engine.current_player == ai.pid:
		ai.respond_to_spell()
	is_busy = false
	_refresh_all()


func _is_local_turn() -> bool:
	if engine == null or engine.winner != -1 or is_busy or engine.phase != "action":
		return false
	if mode == "campaign":
		return engine.current_player == 0
	if mode == "pvp":
		return engine.current_player == local_battle_pid
	return false


func _is_local_block() -> bool:
	if engine == null or engine.winner != -1 or is_busy or engine.phase != "block":
		return false
	return engine.current_player == local_battle_pid


func _is_local_respond() -> bool:
	if engine == null or engine.winner != -1 or is_busy or engine.phase != "respond":
		return false
	return engine.current_player == local_battle_pid


func _selected_card() -> Dictionary:
	if engine == null or selected_hand_index < 0:
		return {}
	var hand: Array = engine.players[local_battle_pid]["hand"]
	if selected_hand_index >= hand.size():
		return {}
	return hand[selected_hand_index]


func _submit_command(cmd: Dictionary) -> void:
	if engine == null:
		return
	var ok: bool = engine.apply_command(cmd)
	if ok and mode == "pvp" and network != null:
		network.send_command(cmd)
	selected_hand_index = -1
	target_mode = false
	blocking_lane = -1
	_refresh_all()


func _on_card_pressed(index: int) -> void:
	var responding: bool = _is_local_respond()
	if not _is_local_turn() and not responding:
		return
	var hand: Array = engine.players[local_battle_pid]["hand"]
	if index < 0 or index >= hand.size():
		return
	var card: Dictionary = hand[index]
	var card_type: String = str(card.get("type", ""))
	if responding:
		if card_type != "spell" or not engine.response_allowed_speeds.has(str(card.get("speed", BattleEngine.SPEED_BURST))):
			_set_hint("当前只能用允许的法术响应")
			return
	elif card_type == "equipment":
		pass
	elif card_type != "unit" and card_type != "spell":
		return
	if int(card.get("cost", 0)) > int(engine.players[local_battle_pid]["mana"]):
		_set_hint("计策点不足：%s 需要 %d" % [card.get("name", ""), card.get("cost", 0)])
		return
	selected_hand_index = index
	target_mode = (card_type == "equipment") or (card_type == "spell" and engine.spell_needs_target(card))
	if responding:
		_set_hint("响应 %s：请点击目标或跳过" % str(engine.pending_spell.get("card", {}).get("name", "法术")))
	elif card_type == "equipment":
		_set_hint("请点击己方武将装备 %s" % card.get("name", ""))
	elif target_mode:
		_set_hint("请点击目标武将或主公")
	else:
		_set_hint("请点击一条路线出牌")
	_refresh_all()


func _current_block_lane() -> int:
	if engine == null:
		return -1
	if blocking_lane >= 0 and engine.pending_attacks.has(blocking_lane) and not engine.blockers.has(blocking_lane):
		return blocking_lane
	for lane in engine.pending_attacks:
		if not engine.blockers.has(lane):
			return int(lane)
	return -1


func _on_block_lane_pressed(lane: int) -> void:
	if not _is_local_block() or not engine.pending_attacks.has(lane):
		return
	if engine.blockers.has(lane):
		_set_hint("第%d路已指定阻挡者" % (lane + 1))
		return
	blocking_lane = lane
	_set_hint("请点击第%d路的己方武将作为阻挡者" % (lane + 1))
	_refresh_all()


func _on_blocker_pressed(side: int, lane: int, uid: int) -> void:
	if not _is_local_block() or side != local_battle_pid:
		return
	var target_lane: int = _current_block_lane()
	if target_lane == -1:
		_set_hint("所有进攻路线都已处理")
		return
	_submit_command({
		"type": "declare_blocker",
		"pid": local_battle_pid,
		"lane": target_lane,
		"uid": uid
	})


func _on_lane_pressed(lane: int) -> void:
	if engine != null and engine.phase == "block":
		_on_block_lane_pressed(lane)
		return
	if not _is_local_turn() or selected_hand_index < 0 or target_mode:
		return
	_submit_command({
		"type": "play_card",
		"pid": local_battle_pid,
		"hand_index": selected_hand_index,
		"lane": lane,
		"target": null
	})


func _on_unit_pressed(side: int, lane: int, uid: int) -> void:
	if engine != null and engine.phase == "block":
		_on_blocker_pressed(side, lane, uid)
		return
	if not (_is_local_turn() or _is_local_respond()) or selected_hand_index < 0 or not target_mode:
		return
	var card: Dictionary = _selected_card()
	if str(card.get("type", "")) == "equipment":
		if side != local_battle_pid:
			_set_hint("装备只能给己方武将")
			return
		_submit_command({
			"type": "equip_card",
			"pid": local_battle_pid,
			"hand_index": selected_hand_index,
			"target": {"side": side, "lane": lane, "uid": uid}
		})
		return
	_submit_command({
		"type": "play_card",
		"pid": local_battle_pid,
		"hand_index": selected_hand_index,
		"lane": -1,
		"target": {"side": side, "lane": lane, "uid": uid}
	})


func _on_nexus_pressed(side: int) -> void:
	if not (_is_local_turn() or _is_local_respond()) or selected_hand_index < 0 or not target_mode:
		return
	if str(_selected_card().get("type", "")) == "equipment":
		_set_hint("装备不能给主公")
		return
	_submit_command({
		"type": "play_card",
		"pid": local_battle_pid,
		"hand_index": selected_hand_index,
		"lane": -1,
		"target": {"side": side, "nexus": true}
	})


func _on_end_turn_pressed() -> void:
	if engine != null and engine.phase == "respond":
		if _is_local_respond():
			_submit_command({"type": "pass_response", "pid": local_battle_pid})
		return
	if engine != null and engine.phase == "block":
		if _is_local_block():
			_submit_command({"type": "auto_block", "pid": local_battle_pid})
		return
	if not _is_local_turn():
		return
	_submit_command({"type": "end_turn", "pid": local_battle_pid})


func _on_auto_play_pressed() -> void:
	if mode != "campaign" or not _is_local_turn():
		return
	var difficulty: String = str(current_mission.get("difficulty", "normal"))
	var temp_ai: AiController = AiController.new(engine, 0, 999, difficulty)
	temp_ai.take_turn()


func _back_to_menu() -> void:
	_disconnect_network()
	if deck_builder != null and is_instance_valid(deck_builder):
		deck_builder.queue_free()
		deck_builder = null
	_close_run_panels()
	reward_pending = false
	engine = null
	ai = null
	mode = ""
	current_mission = {}
	local_battle_pid = 0
	pending_pvp = false
	pending_network_commands.clear()
	pvp_decks.clear()
	selected_hand_index = -1
	target_mode = false
	blocking_lane = -1
	is_busy = false
	net_status_label.text = "未连接"
	_show_main_menu()
	_refresh_all()


func _refresh_all() -> void:
	_refresh_status()
	_refresh_lanes()
	_refresh_hand()
	_refresh_log()
	if engine != null and engine.phase == "respond":
		end_turn_button.text = "跳过响应"
		end_turn_button.disabled = not _is_local_respond()
	elif engine != null and engine.phase == "block":
		end_turn_button.text = "跳过全部阻挡"
		end_turn_button.disabled = not _is_local_block()
	else:
		end_turn_button.text = "结束回合 / 发动进攻"
		end_turn_button.disabled = not _is_local_turn()
	auto_play_button.disabled = mode != "campaign" or not _is_local_turn()


func _refresh_status() -> void:
	if engine == null:
		status_label.text = "请选择一场战役，或开启 / 加入联机对局"
		return
	var state: Dictionary = engine.get_state(local_battle_pid)
	var active_name: String = str(state["players"][str(state["current_player"])]["name"])
	var result: String = "进行中"
	if int(state["winner"]) == 0:
		result = "%s 获胜" % state["players"]["0"]["name"]
	elif int(state["winner"]) == 1:
		result = "%s 获胜" % state["players"]["1"]["name"]
	elif int(state["winner"]) == -2:
		result = "平局"
	var phase_text: String = str(state["phase"])
	if phase_text == "block":
		phase_text = "选择阻挡者"
	elif phase_text == "respond":
		phase_text = "法术响应"
	elif phase_text == "action":
		phase_text = "出牌"
	elif phase_text == "over":
		phase_text = "结束"
	var pending_text: String = ""
	if phase_text == "选择阻挡者":
		pending_text = " · 待阻挡路线：%s" % _format_pending_lanes(state["pending_attacks"])
	elif phase_text == "法术响应":
		pending_text = " · 待响应：%s" % str(state["pending_spell"].get("card", {}).get("name", "法术"))
	status_label.text = "第%d回合 · 行动方：%s · 阶段：%s%s · 结果：%s" % [
		state["round"], active_name, phase_text, pending_text, result
	]


func _format_pending_lanes(lanes: Array) -> String:
	var texts: PackedStringArray = PackedStringArray()
	for lane in lanes:
		var mark: String = "✓" if state_blocked(int(lane)) else "?"
		texts.append("第%d路%s" % [int(lane) + 1, mark])
	return "、".join(texts)


func state_blocked(lane: int) -> bool:
	return engine != null and engine.blockers.has(lane)


func _refresh_lanes() -> void:
	var state: Dictionary = engine.get_state(local_battle_pid) if engine != null else {}
	var is_block_phase: bool = engine != null and str(state.get("phase", "")) == "block"
	var can_block: bool = is_block_phase and _is_local_block()
	var can_target: bool = target_mode and (_is_local_turn() or _is_local_respond()) and not is_block_phase
	var selected_type: String = str(_selected_card().get("type", ""))
	for lane in range(lane_rows.size()):
		var row: Dictionary = lane_rows[lane]
		_clear_node(row["side0_units"])
		_clear_node(row["side1_units"])
		var pending: bool = is_block_phase and state["pending_attacks"].has(lane)
		var blocked: bool = pending and state["blockers"].has(str(lane))
		row["row"].modulate = Color(1, 0.90, 0.55) if (pending and can_block) or (selected_hand_index >= 0 and not target_mode and _is_local_turn()) else Color.WHITE

		if is_block_phase:
			row["lane_button"].text = "选阻挡者" if pending and not blocked else ("已阻挡" if blocked else "无进攻")
			row["lane_button"].disabled = not (can_block and pending and not blocked)
		else:
			row["lane_button"].text = "出牌到此路"
			row["lane_button"].disabled = not (selected_hand_index >= 0 and not target_mode and _is_local_turn())

		if engine == null:
			row["side0_nexus"].text = "势力一主公"
			row["side1_nexus"].text = "势力二主公"
			row["side0_nexus"].disabled = true
			row["side1_nexus"].disabled = true
			continue

		for side in range(2):
			var target_box: HBoxContainer = row["side0_units"] if side == 0 else row["side1_units"]
			for unit in state["board"][side][lane]:
				var button: Button = Button.new()
				var ready_mark: String = " ⚡" if bool(unit.get("ready", false)) else ""
				button.text = "%s\n%d/%d%s" % [unit.get("name", "武将"), unit.get("attack", 0), unit.get("health", 0), ready_mark]
				button.tooltip_text = str(unit.get("text", ""))
				if is_block_phase:
					button.disabled = not (can_block and pending and side == local_battle_pid)
					if button.disabled:
						button.modulate = Color(0.72, 0.72, 0.75)
					else:
						button.modulate = Color(1.0, 0.65, 0.45)
						button.tooltip_text = "点击作为第%d路阻挡者" % (lane + 1)
				else:
					var equip_ready: bool = selected_type == "equipment" and side == local_battle_pid
					button.disabled = not can_target or (selected_type == "equipment" and not equip_ready)
					if not button.disabled:
						button.modulate = Color(1.0, 0.65, 0.45)
						if selected_type == "equipment":
							button.tooltip_text = "点击装备 %s" % _selected_card().get("name", "装备")
				button.pressed.connect(_on_unit_pressed.bind(side, lane, int(unit.get("uid", -1))))
				target_box.add_child(button)

		var p0: Dictionary = state["players"]["0"]
		var p1: Dictionary = state["players"]["1"]
		row["side0_nexus"].text = "%s\nHP %d  盾 %d" % [p0["name"], p0["hp"], p0["shield"]]
		row["side1_nexus"].text = "%s\nHP %d  盾 %d" % [p1["name"], p1["hp"], p1["shield"]]
		var nexus_targetable: bool = can_target and selected_type != "equipment"
		row["side0_nexus"].disabled = not nexus_targetable
		row["side1_nexus"].disabled = not nexus_targetable
		if nexus_targetable:
			row["side0_nexus"].modulate = Color(1.0, 0.65, 0.45)
			row["side1_nexus"].modulate = Color(1.0, 0.65, 0.45)
		else:
			row["side0_nexus"].modulate = Color.WHITE
			row["side1_nexus"].modulate = Color.WHITE


func _refresh_hand() -> void:
	_clear_node(hand_box)
	if engine == null:
		var label: Label = Label.new()
		label.text = "开始对局后这里显示手牌"
		hand_box.add_child(label)
		return
	var p: Dictionary = engine.players[local_battle_pid]
	var hand: Array = p["hand"]
	var mana: int = int(p["mana"])
	for i in range(hand.size()):
		var card: Dictionary = hand[i]
		var button: Button = Button.new()
		var card_type: String = str(card.get("type", ""))
		var detail: String = ""
		if card_type == "spell":
			detail = " · " + _speed_name(str(card.get("speed", "burst")))
		elif card_type == "equipment":
			detail = " · 装备 +%d/+%d" % [card.get("attack_bonus", 0), card.get("health_bonus", 0)]
		button.custom_minimum_size = Vector2(132, 112)
		button.text = "%s\n[%d 计策] %s%s\n%d/%d\n%s" % [
			card.get("name", ""), card.get("cost", 0), card.get("faction", ""), detail,
			card.get("attack", 0), card.get("health", 0), card.get("text", "")
		]
		button.tooltip_text = "%s · %s\n%s" % [card.get("name", ""), card.get("faction", ""), card.get("text", "")]
		var can_use: bool = _is_local_turn() or (
			_is_local_respond() and card_type == "spell" and
			engine.response_allowed_speeds.has(str(card.get("speed", "burst")))
		)
		button.disabled = not can_use or int(card.get("cost", 0)) > mana
		if i == selected_hand_index:
			button.modulate = Color(1.0, 0.85, 0.40)
		button.pressed.connect(_on_card_pressed.bind(i))
		hand_box.add_child(button)
	var info: Label = Label.new()
	info.text = "计策点：%d/%d\n牌库：%d  弃牌：%d" % [p["mana"], p["max_mana"], p["deck"].size(), p["graveyard"].size()]
	info.custom_minimum_size = Vector2(130, 0)
	hand_box.add_child(info)


func _refresh_log() -> void:
	if engine == null:
		log_label.text = "暂无战报"
		return
	var lines: Array = engine.match_log.duplicate()
	if lines.size() > 16:
		lines = lines.slice(lines.size() - 16, lines.size())
	var texts: PackedStringArray = PackedStringArray()
	for line in lines:
		texts.append(str(line))
	log_label.text = "\n".join(texts)


func _set_hint(message: String) -> void:
	if hint_label != null:
		hint_label.text = message


func _clear_node(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
