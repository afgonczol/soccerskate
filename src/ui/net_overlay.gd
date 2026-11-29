class_name NetOverlay
extends CanvasLayer
## Network debug overlay (docs/DESIGN.md §13), toggled with F2: ping and
## packet loss, how far behind each remote player's input is, rollback work
## per frame, how big recent corrections were, and any simulated lag.

## Skaters by match slot, to label per-player rows.
var skaters: Array[Skater] = []
## Correction smoothers to report on, by label.
var smoothers: Dictionary = {}

var _label: Label
var _resim_rate := 0.0


func _ready() -> void:
	layer = 9
	visible = false
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 120)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.55)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override(&"panel", style)
	add_child(panel)
	_label = Label.new()
	_label.add_theme_font_size_override(&"font_size", 15)
	panel.add_child(_label)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F2:
		visible = not visible
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var resims := float(NetworkPerformance.get_rollback_ticks())
	_resim_rate = lerpf(_resim_rate, resims / maxf(delta, 1e-3), 1.0 - exp(-3.0 * delta))
	if not visible:
		return
	var lines: PackedStringArray = []
	var me := multiplayer.get_unique_id()
	lines.append("%s  peer %d   tick %d   %d Hz" % [
		"HOST" if multiplayer.is_server() else "CLIENT", me, NetworkTime.tick, NetworkTime.tickrate])
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if not multiplayer.is_server():
		var rtt_ms := NetworkTimeSynchronizer.rtt * 1000.0
		lines.append("ping %d ms  (±%d)%s" % [rtt_ms, NetworkTimeSynchronizer.rtt_jitter * 1000.0, _loss_text(enet, 1)])
	else:
		for s in skaters:
			var peer := s.input.get_multiplayer_authority()
			if peer == me or not is_instance_valid(s):
				continue
			var latest := NetworkRollback.get_latest_input_tick(s)
			var behind := NetworkTime.tick - latest if latest >= 0 else -1
			lines.append("%s: input %d ticks behind%s%s" % [
				s.name, behind, _rtt_text(enet, peer), _loss_text(enet, peer)])
	if Net.sim_latency_ms > 0 or Net.sim_loss > 0.0:
		lines.append("simulated lag +%d ms each way, %.0f%% loss" % [Net.sim_latency_ms, Net.sim_loss * 100.0])
	lines.append("rollback: %d ticks this frame, %.0f/s, %.2f ms" % [
		NetworkPerformance.get_rollback_ticks(), _resim_rate, NetworkPerformance.get_rollback_loop_duration_ms()])
	var corrections: PackedStringArray = []
	for key: String in smoothers:
		var sm: NetSmoother = smoothers[key]
		if is_instance_valid(sm) and sm.recent_correction > 0.01:
			corrections.append("%s %.2f m" % [key, sm.recent_correction])
	lines.append("corrections: %s" % (", ".join(corrections) if not corrections.is_empty() else "none"))
	lines.append("F2 hide")
	_label.text = "\n".join(lines)


func _rtt_text(enet: ENetMultiplayerPeer, peer: int) -> String:
	if enet == null or enet.get_peer(peer) == null:
		return ""
	return ", ping %d ms" % enet.get_peer(peer).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)


func _loss_text(enet: ENetMultiplayerPeer, peer: int) -> String:
	if enet == null or enet.get_peer(peer) == null:
		return ""
	var loss := enet.get_peer(peer).get_statistic(ENetPacketPeer.PEER_PACKET_LOSS) / float(ENetPacketPeer.PACKET_LOSS_SCALE)
	return ", loss %.1f%%" % (loss * 100.0)
