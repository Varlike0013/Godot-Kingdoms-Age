extends Node2D
class_name HexGrid

# ----- 导出属性 -----
@export var grid_radius: int = 3:
	set(value):
		grid_radius = value
		_generate_grid()
@export var hex_radius: float = 32.0:
	set(value):
		hex_radius = value
		_update_all_slots()

# ----- 内部变量 -----
var _slots: Array[HexSlot] = []

# ----- 生成网格 -----
func _ready():
	_generate_grid()

func _generate_grid():
	clear()
	for q in range(-grid_radius, grid_radius + 1):
		for r in range(-grid_radius, grid_radius + 1):
			var s = -q - r
			if abs(s) > grid_radius:
				continue
			var slot = HexSlot.new()
			slot.cube_coords = Vector3i(q, r, s)
			slot.hex_radius = hex_radius
			add_child(slot)
			_slots.append(slot)

func clear():
	for slot in _slots:
		slot.queue_free()
	_slots.clear()

# ----- 查询 -----
func get_slot_at(coords: Vector3i) -> HexSlot:
	for slot in _slots:
		if slot.cube_coords == coords:
			return slot
	return null

func get_all_slots() -> Array[HexSlot]:
	return _slots.duplicate()

# ----- 邻居（6方向） -----
func get_neighbors(coords: Vector3i) -> Array[HexSlot]:
	var dirs = [
		Vector3i(1, -1, 0), Vector3i(1, 0, -1), Vector3i(0, 1, -1),
		Vector3i(-1, 1, 0), Vector3i(-1, 0, 1), Vector3i(0, -1, 1)
	]
	var result: Array[HexSlot] = []
	for d in dirs:
		var n = get_slot_at(coords + d)
		if n:
			result.append(n)
	return result

# ----- 更新所有槽位半径 -----
func _update_all_slots():
	for slot in _slots:
		slot.hex_radius = hex_radius
		slot.cube_coords = slot.cube_coords   # 触发重新定位
