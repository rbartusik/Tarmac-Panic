class_name TugController
extends VehicleBody3D

const MPH_TO_MPS := 0.44704

@export_group("Speed Limit")
@export var max_speed_mph: float = 20.0
@export var taper_start_fraction: float = 0.75

@export_group("Engine")
@export var max_engine_force: float = 1600.0
@export var reverse_speed_multiplier: float = 0.65

@export_group("Steering")
@export var max_steering_angle: float = 0.52
@export var steering_speed: float = 3.2
@export var steering_return_speed: float = 4.5
@export var steering_taper_speed: float = 4.0
@export var steering_min_multiplier: float = 0.35

@export_group("Brakes")
@export var max_brake_torque: float = 220.0
@export var handbrake_force: float = 1200.0

@export_group("Stability")
@export var center_of_mass_offset_y: float = -0.3
@export var yaw_damping_torque: float = 60.0
@export var roll_stabilization_torque: float = 90.0
@export var stability_min_speed: float = 0.5
@export var stability_max_torque: float = 900.0

@export_group("Input Actions")
@export var action_throttle: StringName = &"move_forward"
@export var action_brake: StringName = &"move_backward"
@export var action_steer_left: StringName = &"steer_left"
@export var action_steer_right: StringName = &"steer_right"
@export var action_handbrake: StringName = &"handbrake"
@export var action_handbrake_fallback: StringName = &"handbreak"

@export_group("Cab Camera")
@export var cab_camera: Camera3D

@export_group("Debug")
@export var debug_tuning_overlay: bool = false

var max_speed_mps: float = 20.0 * MPH_TO_MPS
var _current_steering: float = 0.0
var _throttle_input: float = 0.0
var _brake_input: float = 0.0
var _steer_input: float = 0.0
var _handbrake_input: float = 0.0

func _ready() -> void:
	_refresh_speed_cap()
	_set_camera_current()

	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, center_of_mass_offset_y, 0.0)

	if angular_damp < 0.35:
		angular_damp = 0.45

func _physics_process(delta: float) -> void:
	_refresh_speed_cap()

	if _is_local_driver():
		_sample_local_input()

	_apply_steering(delta)
	_apply_engine_and_brakes(delta)
	_apply_stability_forces(delta)

	if debug_tuning_overlay:
		_print_tuning_snapshot()

func _refresh_speed_cap() -> void:
	max_speed_mps = maxf(max_speed_mph, 0.0) * MPH_TO_MPS

func _set_camera_current() -> void:
	if cab_camera != null:
		cab_camera.current = true

func _is_local_driver() -> bool:
	if multiplayer == null or multiplayer.multiplayer_peer == null:
		return true
	if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return true
	return is_multiplayer_authority()

func _sample_local_input() -> void:
	var fwd: bool = _pressed_or_key(action_throttle, &"ui_up", KEY_W)
	var rev: bool = _pressed_or_key(action_brake, &"ui_down", KEY_S)
	var left: bool = _pressed_or_key(action_steer_left, &"ui_left", KEY_A)
	var right: bool = _pressed_or_key(action_steer_right, &"ui_right", KEY_D)

	var hb: bool = _pressed_or_key(action_handbrake, action_handbrake_fallback, KEY_SPACE)

	_handbrake_input = 1.0 if hb else 0.0
	# In Godot VehicleBody3D, positive steering turns left (+Y), negative turns right (-Y).
	_steer_input = (1.0 if left else 0.0) - (1.0 if right else 0.0)

	if fwd and not rev:
		_throttle_input = 1.0
		_brake_input = 0.0
	elif rev and not fwd:
		_throttle_input = 0.0
		_brake_input = 1.0
	else:
		_throttle_input = 0.0
		_brake_input = 0.0

func _pressed_or_key(primary: StringName, fallback: StringName, keycode: Key) -> bool:
	if primary != &"" and InputMap.has_action(primary) and Input.is_action_pressed(primary):
		return true
	if fallback != &"" and InputMap.has_action(fallback) and Input.is_action_pressed(fallback):
		return true
	return Input.is_key_pressed(keycode)

func _apply_steering(delta: float) -> void:
	var speed_mps: float = absf(_current_speed_forward())
	var taper: float = 1.0
	if speed_mps > steering_taper_speed:
		var denom: float = maxf(max_speed_mps - steering_taper_speed, 0.001)
		var t: float = clampf((speed_mps - steering_taper_speed) / denom, 0.0, 1.0)
		taper = lerpf(1.0, steering_min_multiplier, t)

	var target_steer: float = _steer_input * max_steering_angle * taper
	var rate: float = steering_return_speed if is_zero_approx(_steer_input) else steering_speed
	_current_steering = move_toward(_current_steering, target_steer, rate * delta)
	steering = _current_steering

func _apply_engine_and_brakes(_delta: float) -> void:
	var forward_speed: float = _current_speed_forward()

	if _handbrake_input > 0.0:
		engine_force = 0.0
		brake = handbrake_force
		return

	if _throttle_input > 0.0:
		brake = 0.0
		if forward_speed >= max_speed_mps:
			engine_force = 0.0
		else:
			var taper: float = 1.0
			var taper_start_mps: float = max_speed_mps * clampf(taper_start_fraction, 0.0, 0.99)
			if forward_speed > taper_start_mps:
				var denom: float = maxf(max_speed_mps - taper_start_mps, 0.001)
				var t: float = clampf((forward_speed - taper_start_mps) / denom, 0.0, 1.0)
				taper = 1.0 - (t * t * (3.0 - 2.0 * t))
			engine_force = _throttle_input * max_engine_force * taper
	elif _brake_input > 0.0:
		if forward_speed > 0.5:
			engine_force = 0.0
			brake = _brake_input * max_brake_torque
		else:
			brake = 0.0
			engine_force = -_brake_input * max_engine_force * reverse_speed_multiplier
	else:
		engine_force = 0.0
		brake = 0.0

func _apply_stability_forces(_delta: float) -> void:
	if _handbrake_input > 0.0:
		return
	if linear_velocity.length() < stability_min_speed:
		return

	var basis_x: Vector3 = global_transform.basis.x.normalized()
	var basis_y: Vector3 = global_transform.basis.y.normalized()
	var basis_z: Vector3 = global_transform.basis.z.normalized()

	var pitch_rate: float = angular_velocity.dot(basis_x)
	var yaw_rate: float = angular_velocity.dot(basis_y)
	var roll_rate: float = angular_velocity.dot(basis_z)

	var pitch_torque: float = clampf(-pitch_rate * roll_stabilization_torque, -stability_max_torque, stability_max_torque)
	var yaw_torque: float = clampf(-yaw_rate * yaw_damping_torque, -stability_max_torque, stability_max_torque)
	var roll_torque: float = clampf(-roll_rate * roll_stabilization_torque * 1.25, -stability_max_torque, stability_max_torque)

	apply_torque(basis_x * pitch_torque + basis_y * yaw_torque + basis_z * roll_torque)

func _current_speed_forward() -> float:
	return linear_velocity.dot(-global_transform.basis.z)

func _print_tuning_snapshot() -> void:
	var speed_mps: float = linear_velocity.length()
	var speed_mph: float = speed_mps / MPH_TO_MPS
	print("Tug | mph=%.1f mps=%.2f steer=%.2f eng=%.1f brk=%.1f" % [
		speed_mph, speed_mps, steering, engine_force, brake
	])