class_name TugController
extends VehicleBody3D

@export_group("Engine")
@export var max_engine_force: float = 1600.0
@export var reverse_speed_multiplier: float = 0.65

@export_group("Steering")
@export var max_steering_angle: float = 0.52 # ~30 degrees
@export var steering_speed: float = 3.2      # radians/sec — how fast steering reaches full lock
@export var steering_return_speed: float = 4.5 # radians/sec — faster return to center

@export_group("Brakes")
@export var max_brake_torque: float = 220.0  # Service brake (S) torque in N·m
@export var handbrake_force: float = 1200.0  # Space handbrake force in N·m

@export_group("Cab Camera")
@export var cab_camera: Camera3D

@export_group("Debug")
@export var debug_tuning_overlay: bool = false

@export_group("Input Actions")
@export var action_throttle: StringName = &"move_forward"
@export var action_brake_reverse: StringName = &"move_back"
@export var action_steer_left: StringName = &"move_left"
@export var action_steer_right: StringName = &"move_right"
@export var action_handbrake: StringName = &"handbrake"
@export var action_towbar_attach: StringName = &"towbar_attach"

var _throttle_input: float = 0.0
var _steer_input: float = 0.0
var _brake_input: float = 0.0
var _handbrake_input: float = 0.0
var _current_steering: float = 0.0

func _is_authoritative() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return true
	return multiplayer.is_server()

func _ready() -> void:
	_set_camera_current()

func _physics_process(delta: float) -> void:
	if _is_local_driver():
		_sample_local_input()
		if not _is_authoritative():
			_submit_input.rpc_id(1, _throttle_input, _steer_input, _handbrake_input)

	if not _is_authoritative():
		return

	_apply_drive_forces(delta)

	if debug_tuning_overlay:
		_print_tuning_snapshot()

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
	_brake_input = clampf(backward, 0.0, 1.0)
	_handbrake_input = 1.0 if Input.is_action_pressed(action_handbrake) else 0.0

	# Space always breaks when held, and clamps the drive.
	if _handbrake_input > 0.0:
		_brake_input = 1.0

@rpc("any_peer", "unreliable")
func _submit_input(throttle: float, steer: float, handbrake: float) -> void:
	if not _is_authoritative():
		return
	_throttle_input = clampf(throttle, -1.0, 1.0)
	_steer_input = clampf(steer, -1.0, 1.0)
	_handbrake_input = clampf(handbrake, 0.0, 1.0)

func _apply_drive_forces(delta: float) -> void:
	_apply_steering(delta)
	_apply_engine_and_brakes(delta)

func _apply_steering(delta: float) -> void:
	var target_steer := _steer_input * max_steering_angle
	var rate := steering_return_speed if _steer_input == 0.0 else steering_speed
	_current_steering = move_toward(_current_steering, target_steer, rate * delta)
	steering = _current_steering

func _apply_engine_and_brakes(_delta: float) -> void:
	var forward_speed := _current_speed_forward()
	var drive_scale := 1.0 if _throttle_input >= 0.0 else reverse_speed_multiplier

	# Engine force along forward (-Z) axis.
	engine_force = _throttle_input * max_engine_force * drive_scale

	# Service brake (S) and handbrake (Space) both apply braking torque.
	var brake_torque := _brake_input * max_brake_torque
	brake_torque += _handbrake_input * handbrake_force

	# Handbrake locks wheels hard: kill motion directly when stopped.
	if _handbrake_input > 0.0 and absf(forward_speed) < 0.05:
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		brake = 0.0
		return

	brake = brake_torque

func _current_speed_forward() -> float:
	# Tug forward is -Z, so positive velocity along -Z = forward motion.
	return linear_velocity.dot(-global_transform.basis.z)

func _set_camera_current() -> void:
	if cab_camera == null:
		return
	var should_own_camera := not multiplayer.has_multiplayer_peer() or is_multiplayer_authority()
	if should_own_camera and not cab_camera.current:
		cab_camera.make_current()
	elif not should_own_camera and cab_camera.current:
		cab_camera.current = false

func _print_tuning_snapshot() -> void:
	var speed_mps := _current_speed_forward()
	print("[Tug] throttle=%.2f steer=%.2f (%.1f deg) brake=%.2f hb=%.2f speed=%.2f m/s engine=%.0f N brake=%.0f N" % [
		_throttle_input,
		_steer_input,
		rad_to_deg(_current_steering),
		_brake_input,
		_handbrake_input,
		speed_mps,
		engine_force,
		brake,
	])