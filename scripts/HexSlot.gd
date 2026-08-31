extends Area2D
class_name HexSlot

# ----- 信号 -----
signal clicked(slot: HexSlot)

# ----- 导出属性 -----
@export var occupied: bool = false:
	set(value):
		occupied = value
		_update_visual()
@export var highlighted: bool = false:
	set(value):
		highlighted = value
		_update_visual()
@export var movable: bool = false:
	set(value):
		movable = value
		_update_visual()
@export var _piece:Piece
# ----- 子节点引用 -----
@onready var collision_polygon: CollisionPolygon2D = $CollisionPolygon2D
@onready var animated_sprite: AnimatedSprite2D = $AnimatedSprite2D

# ----- 内部状态 -----
var _is_hovered: bool = false

# ----- 初始化 -----
func _ready():
	_update_visual()

func _get_hex_polygon(radius: float) -> PackedVector2Array:
	var points = PackedVector2Array()
	for i in range(6):
		var angle = PI/3.0 * i - PI/6.0
		points.append(Vector2(radius * cos(angle), radius * sin(angle)))
	return points

# ----- 视觉更新（通过 AnimatedSprite2D） -----
func _update_visual():
	## 根据状态选择动画名称
	#var animation_name = "normal"
	#if occupied:
		#animation_name = "occupied"
	#elif movable:
		#animation_name = "movable"
	#elif highlighted:
		#animation_name = "highlighted"
	#elif _is_hovered:
		#animation_name = "hovered"
	## 若当前动画与要播放的不同，则切换
	#if animated_sprite.animation != animation_name:
		#animated_sprite.play(animation_name)
	if _is_hovered:
		animated_sprite.modulate = Color(0.093, 0.33, 1.0, 1.0)
	else:
		animated_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)

# ----- 鼠标交互 -----
func _on_mouse_entered():
	_is_hovered = true
	_update_visual()

func _on_mouse_exited():
	_is_hovered = false
	_update_visual()

func _on_input_event(viewport: Node, event: InputEvent, shape_idx: int):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(self)

# ----- 棋子管理 -----
func set_piece(piece: Node2D):
	queue_piece()
	if piece:
		piece.position = Vector2.ZERO
		_piece = piece
		occupied = true
	else:
		occupied = false
	_update_visual()
func queue_piece():
	if _piece:
		_piece.queue_free()
		_piece = null
func get_piece() -> Node2D:
	return _piece
func has_piece() -> bool:
	if _piece:
		return true
	else:
		return false
