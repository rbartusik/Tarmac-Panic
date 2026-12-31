class_name TugController
extends VehicleBody3D

@export_group("Engine & Steering")
@export var max_engine_force: float = 1600.0
@export var max_brake_force: float = 90.0
@export var max_steering_angle: float = 0.52 # ~30 degrees
@export var steering_response: float = 3.2   # Heavy lag for tug feel
@export var reverse_speed_multiplier: float = 0.65

@export_group("Input Actions")
@export var action_throttle: StringName = &"move_forward"
@export var action_brake_reverse: StringName = &"move_back"
@export var action_steer_left: StringName = &"move_left"
@export var action_steer_right: StringName = &"move_right"
@export var action_handbrake: StringName = &"handbrake"

@export_group("Cab Camera")
@export var cab_camera: Camera3D

var _throttle_input: float = 0.0
var _steer_input: float = 0.0
var _brake_input: float = 0.0
var _current_steering: float = 0.0

func _is_authoritative() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return true
	return multiplayer.is_server()

func _ready() -> void:
	if cab_camera != null:
		cab_camera.current = is_multiplayer_authority() or not multiplayer.has_multiplayer_peer()

func _physics_process(delta: float) -> void:
	if _is_local_driver():
		_sample_local_input()
		if not _is_authoritative():
			_submit_input.rpc_id(1, _throttle_input, _steer_input, _brake_input)

	if not _is_authoritative():
		return

	_apply_drive_forces(delta)

func _is_local_driver() -> bool:
	if not multiplayer.has_multiplayer_peer():
		return true
	return is_multiplayer_authority()

func _sample_local_input() -> void:
	var forward := Input.get_action_strength(action_throttle)
	var backward := Input.get_action_strength(action_brake_reverse)
	var left := Input.get_action_strength(action_steer_left)
	var right := Input.get_action_strength(action_steer_right)

	_throttle_input = clampf(forward - backward, -1.0, 1.0)
	_steer_input = clampf(left - right, -1.0, 1.0)
	_brake_input = 1.0 if Input.is_action_pressed(action_handbrake) else 0.0

@rpc("any_peer", "unreliable")
func _submit_input(throttle: float, steer: float, handbrake: float) -> void:
	if not _is_authoritative():
		return
	_throttle_input = clampf(throttle, -1.0, 1.0)
	_steer_input = clampf(steer, -1.0, 1.0)
	_brake_input = clampf(handbrake, 0.0, 1.0)

func _apply_drive_forces(delta: float) -> void:
	var target_steer := _steer_input * max_steering_angle
	_current_steering = move_toward(_current_steering, target_steer, steering_response * delta)
	steering = _current_steering

	var force_scale := 1.0 if _throttle_input >= 0.0 else reverse_speed_multiplier
	engine_force = _throttle_input * max_engine_force * force_scale
	brake = _brake_input * max_brake_force