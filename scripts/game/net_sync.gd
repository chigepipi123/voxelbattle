class_name NetSync
extends Node
## ENet 联机同步节点（挂在 GameMain 下，路径 /root/GameMain/NetSync 两端一致）。
## 主机权威：模拟 Bot/据点/票数/破坏；客户端本地操控本机玩家并发送状态，命中与爆炸请求发给主机。
## 高频率状态用 unreliable_ordered；关键事件（加入/重生/命中/死亡/结算/爆炸）用 reliable。

const SNAP_INTERVAL := 0.075
const STATE_INTERVAL := 0.065
const MATCH_INTERVAL := 0.18

var game = null
var host_mode := false
var client_mode := false
var my_net_id := ""
var snap_t := 0.0
var state_t := 0.0
var match_t := 0.0
var _peer_team: Dictionary = {}


func start_host(port: int) -> int:
	host_mode = true
	client_mode = false
	my_net_id = "peer:1"
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 8)
	if err != OK:
		host_mode = false
		return err
	multiplayer.multiplayer_peer = peer
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("[Net] 房间已创建：端口 ", port, " 本机 IP: ", _local_ip())
	return OK


func start_client(ip: String, port: int) -> int:
	host_mode = false
	client_mode = true
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		client_mode = false
		return err
	multiplayer.multiplayer_peer = peer
	if not multiplayer.connected_to_server.is_connected(_on_connected):
		multiplayer.connected_to_server.connect(_on_connected)
		multiplayer.connection_failed.connect(_on_failed)
		multiplayer.server_disconnected.connect(_on_server_lost)
	print("[Net] 正在连接 ", ip, ":", port, " …")
	return OK


func close_peer() -> void:
	host_mode = false
	client_mode = false
	snap_t = 0.0
	state_t = 0.0
	match_t = 0.0
	if multiplayer.multiplayer_peer != null and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func is_active() -> bool:
	return host_mode or client_mode


func _local_ip() -> String:
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and not a.begins_with("172.17.")):
			return a
	return "127.0.0.1"


func _on_connected() -> void:
	print("[Net] 已连接到主机 #", multiplayer.get_unique_id())
	my_net_id = "peer:%d" % multiplayer.get_unique_id()
	send_hello()


func _on_failed() -> void:
	print("[Net] 连接失败")
	if game != null:
		game.net_on_disconnected("连接失败：检查 IP / 端口 / 是否同一局域网")


func _on_server_lost() -> void:
	print("[Net] 与主机断开连接")
	if game != null:
		game.net_on_disconnected("与主机断开连接")


func _on_peer_connected(id: int) -> void:
	print("[Net] 客户端连接: ", id)


func _on_peer_disconnected(id: int) -> void:
	print("[Net] 客户端断开: ", id)
	if game != null:
		game.net_on_peer_left(id)


func send_hello() -> void:
	if client_mode:
		rpc_id(1, "srv_hello", Settings.player_name.strip_edges() if Settings.player_name.strip_edges() != "" else "士兵", game.selected_class if game != null else "assault", game.selected_primary if game != null else "ar_ak")


func send_spawn(pos: Vector3, class_id: String, primary_id: String) -> void:
	if client_mode:
		rpc_id(1, "srv_spawn", pos, class_id, primary_id)


func request_restart() -> void:
	if client_mode:
		rpc_id(1, "srv_request_restart")


func send_state(pos: Vector3, yaw_v: float, pitch_v: float, vel: Vector3) -> void:
	if client_mode:
		rpc_id(1, "srv_state", pos, yaw_v, pitch_v, vel)


func send_hit(target_id: String, dmg: float, weapon_id: String, hit_pos: Vector3, is_head: bool) -> void:
	if client_mode:
		rpc_id(1, "srv_hit", target_id, dmg, weapon_id, hit_pos, is_head)


func send_explosion(pos: Vector3, radius: float) -> void:
	if client_mode:
		rpc_id(1, "srv_explosion", pos, radius)


func broadcast_explosion(pos: Vector3, radius: float, except_peer: int = 0) -> void:
	if not host_mode:
		return
	for p in multiplayer.get_peers():
		if int(p) == except_peer:
			continue
		rpc_id(p, "cli_explosion", pos, radius)


func broadcast_killfeed(text: String, col: Color) -> void:
	if host_mode:
		rpc("cli_killfeed", text, col)


func broadcast_announce(text: String, col: Color) -> void:
	if host_mode:
		rpc("cli_announce", text, col)


func broadcast_round_end(winner: String, tickets: Dictionary, rtime: float, bf: int, rf: int) -> void:
	if host_mode:
		rpc("cli_round_end", winner, tickets, rtime, bf, rf)


func broadcast_restart() -> void:
	if host_mode:
		rpc("cli_restart")


func send_welcome(id: int, team: String, bots: int) -> void:
	if host_mode:
		rpc_id(id, "cli_welcome", team, bots)


func send_you_died(id: int, killer: String, weapon: String) -> void:
	if host_mode:
		rpc_id(id, "cli_you_died", killer, weapon)


func send_hit_ack(id: int, killed: bool, head: bool) -> void:
	if host_mode:
		rpc_id(id, "cli_hit_ack", killed, head)


func tick(delta: float) -> void:
	if not is_active():
		return
	if host_mode:
		snap_t += delta
		if snap_t >= SNAP_INTERVAL:
			snap_t = 0.0
			if multiplayer.get_peers().size() > 0 and game != null:
				game.net_broadcast_snapshot()
		match_t += delta
		if match_t >= MATCH_INTERVAL:
			match_t = 0.0
			if multiplayer.get_peers().size() > 0 and game != null:
				game.net_broadcast_match_state()
	elif client_mode:
		state_t += delta
		if state_t >= STATE_INTERVAL and game != null:
			state_t = 0.0
			game.net_send_local_state()


# ===================================================================== RPC（客户端 → 主机）
@rpc("any_peer", "call_remote", "reliable")
func srv_hello(p_name: String, p_class: String, p_primary: String) -> void:
	if not host_mode or game == null:
		return
	var id := multiplayer.get_remote_sender_id()
	game.net_on_client_hello(id, p_name, p_class, p_primary)


@rpc("any_peer", "call_remote", "reliable")
func srv_spawn(p_pos: Vector3, p_class: String, p_primary: String) -> void:
	if not host_mode or game == null:
		return
	game.net_on_client_spawn(multiplayer.get_remote_sender_id(), p_pos, p_class, p_primary)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func srv_state(p_pos: Vector3, p_yaw: float, p_pitch: float, p_vel: Vector3) -> void:
	if not host_mode or game == null:
		return
	game.net_on_client_state(multiplayer.get_remote_sender_id(), p_pos, p_yaw, p_pitch, p_vel)


@rpc("any_peer", "call_remote", "reliable")
func srv_hit(target_id: String, dmg: float, weapon_id: String, hit_pos: Vector3, is_head: bool) -> void:
	if not host_mode or game == null:
		return
	game.net_on_client_hit(multiplayer.get_remote_sender_id(), target_id, dmg, weapon_id, hit_pos, is_head)


@rpc("any_peer", "call_remote", "reliable")
func srv_explosion(pos: Vector3, radius: float) -> void:
	if not host_mode or game == null:
		return
	game.net_on_client_explosion(multiplayer.get_remote_sender_id(), pos, radius)


@rpc("any_peer", "call_remote", "reliable")
func srv_request_restart() -> void:
	if host_mode and game != null:
		game._on_restart_match()


# ===================================================================== RPC（主机 → 客户端）
@rpc("authority", "call_remote", "reliable")
func cli_welcome(team: String, bots: int) -> void:
	if game != null:
		game.net_on_welcome(team, bots)


@rpc("authority", "call_remote", "unreliable_ordered")
func cli_snapshot(payload: Array) -> void:
	if game != null:
		game.net_on_snapshot(payload)


@rpc("authority", "call_remote", "reliable")
func cli_match_state(tickets: Dictionary, flags: Array, rtime: float) -> void:
	if game != null:
		game.net_on_match_state(tickets, flags, rtime)


@rpc("authority", "call_remote", "reliable")
func cli_killfeed(text: String, col: Color) -> void:
	if game != null:
		game.add_killfeed(text, col)


@rpc("authority", "call_remote", "reliable")
func cli_announce(text: String, col: Color) -> void:
	if game != null:
		game.announcement = {"text": text, "color": col, "t": 0.0}


@rpc("authority", "call_remote", "reliable")
func cli_you_died(killer: String, weapon: String) -> void:
	if game != null:
		game.net_on_you_died(killer, weapon)


@rpc("authority", "call_remote", "reliable")
func cli_round_end(winner: String, tickets: Dictionary, rtime: float, bf: int, rf: int) -> void:
	if game != null:
		game.net_on_round_end(winner, tickets, rtime, bf, rf)


@rpc("authority", "call_remote", "reliable")
func cli_explosion(pos: Vector3, radius: float) -> void:
	if game != null:
		game.net_on_remote_explosion(pos, radius)


@rpc("authority", "call_remote", "reliable")
func cli_restart() -> void:
	if game != null:
		game.net_on_restart()


@rpc("authority", "call_remote", "reliable")
func cli_hit_ack(killed: bool, head: bool) -> void:
	if game != null:
		game.net_on_hit_ack(killed, head)
