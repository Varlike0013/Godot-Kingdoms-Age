extends Control

@onready var color_rect: ColorRect = $ColorRect

@export var control_size:Vector2 = Vector2(100,100)


func _ready() -> void:
	size = control_size
func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MouseButton.MOUSE_BUTTON_LEFT:
			if event.pressed:
				_on_control_pressed_left()
			else:
				_on_control_released_left()
		if event.button_index == MouseButton.MOUSE_BUTTON_RIGHT:
			if event.pressed:
				_on_control_pressed_right()
			else:
				_on_control_released_right()
func _on_control_pressed_left():
	print("left_clicked_pressed")
func _on_control_released_left():
	print("left_clicked_released")
func _on_control_pressed_right():
	print("right_clicked_pressed")
func _on_control_released_right():
	print("right_clicked_released")
