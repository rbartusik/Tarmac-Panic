class_name DelayMeter
extends Node

signal meter_changed(value: float)
signal shift_over

@export_range(0.0, 100.0, 0.1) var value: float = 0.0

var _shift_ended: bool = false

func _is_authoritative() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return true
	return multiplayer.is_server()

func add_penalty(amount: float) -> void:
	if not _is_authoritative() or _shift_ended:
		return
	if amount <= 0.0:
		return
	set_meter(value + amount)

func set_meter(new_value: float) -> void:
	if not _is_authoritative():
		return
	var clamped := clampf(new_value, 0.0, 100.0)
	if is_equal_approx(clamped, value):
		return
	value = clamped
	meter_changed.emit(value)
	if value >= 100.0 and not _shift_ended:
		_shift_ended = true
		shift_over.emit()

func reset_meter() -> void:
	if not _is_authoritative():
		return
	_shift_ended = false
	value = 0.0
	meter_changed.emit(value)