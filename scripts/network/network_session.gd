extends Node
class_name NetworkSession

signal connected(battle_pid: int)
signal command_received(cmd: Dictionary)
signal deck_received(sender_pid: int, deck_data: Dictionary)
signal connection_failed(message: String)

const PORT: int = 7777

var peer: ENetMultiplayerPeer = null
var remote_pid: int = -1


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func host_game() -> bool:
	close()
	peer = ENetMultiplayerPeer.new()
	var err: int = peer.create_server(PORT, 2)
	if err != OK:
		peer = null
		connection_failed.emit("主机启动失败，错误码：%d" % err)
		return false
	multiplayer.multiplayer_peer = peer
	remote_pid = -1
	return true


func join_game(address: String) -> bool:
	close()
	var host: String = address.strip_edges()
	if host.is_empty():
		host = "127.0.0.1"
	peer = ENetMultiplayerPeer.new()
	var err: int = peer.create_client(host, PORT)
	if err != OK:
		peer = null
		connection_failed.emit("连接失败，错误码：%d" % err)
		return false
	multiplayer.multiplayer_peer = peer
	remote_pid = -1
	return true


func send_command(cmd: Dictionary) -> void:
	if remote_pid == -1:
		return
	rpc_id(remote_pid, "rpc_command", cmd)


func send_deck(deck_data: Dictionary) -> void:
	if remote_pid == -1:
		return
	rpc_id(remote_pid, "rpc_deck", deck_data)


func close() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	peer = null
	remote_pid = -1


func _on_peer_connected(id: int) -> void:
	remote_pid = id if multiplayer.is_server() else 1
	connected.emit(0 if multiplayer.is_server() else 1)


func _on_peer_disconnected(_id: int) -> void:
	remote_pid = -1
	connection_failed.emit("对手已断开连接")


@rpc("any_peer", "reliable")
func rpc_command(cmd: Dictionary) -> void:
	command_received.emit(cmd)


@rpc("any_peer", "reliable")
func rpc_deck(deck_data: Dictionary) -> void:
	deck_received.emit(multiplayer.get_remote_sender_id(), deck_data)
