@tool
extends EditorPlugin

var commit_shortcut: Shortcut

func _enter_tree() -> void:
	# 创建快捷键
	commit_shortcut = Shortcut.new()
	var key_event = InputEventKey.new()
	key_event.keycode = KEY_S
	key_event.alt_pressed = true
	commit_shortcut.events = [key_event]
	# 添加快捷键到编辑器命令面板
	add_shortcut(commit_shortcut, _on_commit_shortcut)
func _exit_tree() -> void:
	remove_shortcut(commit_shortcut)
func _on_commit_shortcut() -> void:
	# 1. 保存所有文件（模拟 Ctrl+S）
	var editor_interface = get_editor_interface()
	editor_interface.save_all_scenes()
	editor_interface.save_all_scripts()
	# 2. 执行 git commit（简单版）
	# 注意：这里只是演示，实际使用需要处理错误、多文件等情况
	var output = []
	var exit_code = OS.execute("git", ["commit", "-a", "-m", "Auto commit from Godot"], output)
	if exit_code == 0:
		print("自动提交成功: ", output)
	else:
		print("自动提交失败: ", output)
