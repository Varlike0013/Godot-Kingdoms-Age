extends Node2D
class_name Piece

@export var piece_color: Color = Color.WHITE
@export var team: int = 0   # 0=玩家, 1=敌人

func _ready():
	queue_redraw()

func _draw():
	draw_circle(Vector2.ZERO, 12, piece_color)
	draw_circle(Vector2.ZERO, 12, Color.BLACK, false, 2.0)
