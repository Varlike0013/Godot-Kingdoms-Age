extends Node

@onready var player_piece_scene = preload("res://scenes/Piece.tscn")
@export var grid: HexGrid

var selected_slot: HexSlot = null
var current_player_piece: Piece = null

func _ready():
	# 连接所有槽位的点击信号
	for slot in grid.get_all_slots():
		slot.clicked.connect(_on_slot_clicked)
	
	# 初始化：在中心放置一个玩家棋子
	var center_coords = Vector3i(0, 0, 0)
	var center_slot = grid.get_slot_at(center_coords)
	if center_slot:
		var piece = player_piece_scene.instantiate()
		piece.team = 0
		piece.piece_color = Color.BLUE
		center_slot.set_piece(piece)
		current_player_piece = piece

# ----- 槽位点击处理 -----
func _on_slot_clicked(slot: HexSlot):
	if selected_slot == null:
		# 第一次点击：尝试选择棋子
		if slot.has_piece() and slot.get_piece().team == 0:
			selected_slot = slot
			slot.highlighted = true
			# 高亮可移动区域（这里简单显示1步内）
			_highlight_movable_area(slot.cube_coords, 1)
	else:
		# 已经选中了一个棋子
		if slot == selected_slot:
			# 点击同一个槽位：取消选中
			_deselect()
			return
		elif slot.movable:
			# 移动棋子
			_move_piece(selected_slot, slot)
			_deselect()
		else:
			# 点击其他地方：取消选中
			_deselect()

# ----- 高亮可移动区域 -----
func _highlight_movable_area(coords: Vector3i, steps: int):
	# 使用 BFS 找到 steps 步内的所有槽位（简单示例）
	var visited = {}
	var queue = []
	queue.append(coords)
	visited[coords] = true
	var distance = { coords: 0 }
	
	var idx = 0
	while idx < queue.size():
		var current = queue[idx]
		idx += 1
		var cur_dist = distance[current]
		if cur_dist >= steps:
			continue
		var neighbors = grid.get_neighbors(current)
		for neighbor in neighbors:
			var n_coords = neighbor.cube_coords
			if not visited.has(n_coords):
				visited[n_coords] = true
				distance[n_coords] = cur_dist + 1
				queue.append(n_coords)
				# 高亮（且不能有棋子）
				if not neighbor.has_piece():
					neighbor.movable = true
	
	# 清除旧高亮？我们会在 _deselect 中清除

func _clear_movable_highlight():
	for slot in grid.get_all_slots():
		slot.movable = false

func _deselect():
	if selected_slot:
		selected_slot.highlighted = false
		selected_slot = null
	_clear_movable_highlight()

func _move_piece(from_slot: HexSlot, to_slot: HexSlot):
	var piece = from_slot.get_piece()
	if piece:
		from_slot.set_piece(null)
		to_slot.set_piece(piece)
		# 更新当前棋子引用
		current_player_piece = piece
