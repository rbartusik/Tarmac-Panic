class_name Towbar
extends Node3D

enum TowState {
	DETACHED,
	READY_TO_ATTACH,
	ATTACHED,
}

signal attached(target: Node3D)
signal detached(target: Node3D)
signal tow_warning(message: String)

@export_group("Tow Targets")
@export var tow_targets: Array[Node3D] = []
@export var attach_range: float = 4.0
const TUG_MAX_SPEED_MPH := 20.0
const TUG_MAX_SPEED_MPS: float = TUG_MAX_SPEED_MPH * 0.44704 # ~8.94 m/s (matches TugController top speed)
@export var max_safe_speed: float = 8.0 # m/s
@export var max_safe_angle_deg: float = 45.0

@export_group("Nodes")
@export_node_path("RigidBody3D") var fallback_target_path: NodePath
@export var tug_rigid_body: RigidBody3D
@export var attach_joint: Generic6DOFJoint3D

@export_group("Input")
@export var attach_action: StringName = &"ui_interact"

@export_group("Debug")
@export var debug_tow_warnings: bool = false

var tow_state: TowState = TowState.DETACHED
var current_target: Node3D = null
var _attach_distance: float = INF
var _pivot_angle_deg: float = 0.0
var _action_warning_emitted: bool = false

func _ready() -> void:
	_attach_distance = INF

	# Runtime fallback: if no scene-assigned tow targets, try the optional export or sibling FlightOrderTarget.
	# This avoids storing NodePaths in the typed Array[Node3D] scene property (which causes conversion errors).
	if tow_targets.is_empty():
		# First try the fallback path if set
		if not fallback_target_path.is_empty():
			var fallback_node := get_node_or_null(fallback_target_path)
			if fallback_node is Node3D:
				tow_targets.append(fallback_node)
				# Ensure the target can move (not frozen) when towed
				if fallback_node is RigidBody3D:
					var rb := fallback_node as RigidBody3D
					if rb.freeze:
						rb.freeze = false
						rb.gravity_scale = 0.0
						print("Towbar: Unfroze fallback target for towing")
		# If still empty, try the sibling FlightOrderTarget
		if tow_targets.is_empty():
			var sibling := get_node_or_null(^"../FlightOrderTarget")
			if sibling is Node3D:
				tow_targets.append(sibling)
				# Ensure the target can move (not frozen) when towed
				if sibling is RigidBody3D:
					var rb := sibling as RigidBody3D
					if rb.freeze:
						rb.freeze = false
						rb.gravity_scale = 0.0
						print("Towbar: Unfroze FlightOrderTarget for towing")

func _physics_process(_delta: float) -> void:
	if tug_rigid_body == null:
		_emit_warning("Tug rigid body not assigned")
		return

	if tow_state == TowState.DETACHED or tow_state == TowState.READY_TO_ATTACH:
		_update_ready_to_attach()
	elif tow_state == TowState.ATTACHED:
		_validate_tow()

	_handle_attach_input()

func _update_ready_to_attach() -> void:
	var closest_target := _find_closest_target_in_range()
	if closest_target != null:
		if tow_state != TowState.READY_TO_ATTACH:
			tow_state = TowState.READY_TO_ATTACH
			current_target = closest_target
	else:
		if tow_state == TowState.READY_TO_ATTACH:
			tow_state = TowState.DETACHED
			current_target = null

func _find_closest_target_in_range() -> Node3D:
	var closest: Node3D = null
	var closest_distance := attach_range

	for target in tow_targets:
		if target == null or not is_instance_valid(target):
			continue

		var distance := global_position.distance_to(target.global_position)
		if distance <= attach_range and distance < closest_distance:
			closest = target
			closest_distance = distance

	return closest

func _handle_attach_input() -> void:
	if not InputMap.has_action(attach_action):
		if not _action_warning_emitted:
			push_warning("Towbar: Input Map action '%s' is not mapped. Attach/detach will not work until it is added in Project Settings." % String(attach_action))
			_action_warning_emitted = true
		return

	_action_warning_emitted = false

	if not Input.is_action_just_pressed(attach_action):
		return

	if tow_state == TowState.READY_TO_ATTACH and current_target != null and current_target is RigidBody3D:
		_attach_to_target(current_target as RigidBody3D)
	elif tow_state == TowState.ATTACHED:
		_detach_from_target()

func _attach_to_target(target: RigidBody3D) -> void:
	if target == null or not is_instance_valid(target):
		_emit_warning("Attach target is invalid")
		return

	if attach_joint == null:
		_emit_warning("Attach joint not assigned")
		return

	if tug_rigid_body == null:
		_emit_warning("Tug rigid body not assigned")
		return

	if attach_joint.node_a.is_empty():
		# Keep the tug as the permanent joint parent endpoint unless explicitly reassigned.
		attach_joint.node_a = tug_rigid_body.get_path()
	attach_joint.node_b = target.get_path()

	var joint_frame: Transform3D = target.global_transform
	# Put the joint frame where the tug tow point meets the aircraft tow point.
	joint_frame.origin = tug_rigid_body.global_position
	attach_joint.global_transform = joint_frame

	current_target = target
	tow_state = TowState.ATTACHED

	attached.emit(target)

func _detach_from_target() -> void:
	var previous_target := current_target

	if attach_joint != null and is_instance_valid(attach_joint):
		# Preserve node_a for the tug; only clear the towed aircraft endpoint.
		if not attach_joint.node_b.is_empty():
			attach_joint.node_b = NodePath()

	if current_target != null and not is_instance_valid(current_target):
		current_target = null
		_emit_warning("Target became invalid before detach")

	current_target = null
	tow_state = TowState.DETACHED

	if previous_target != null:
		detached.emit(previous_target)

func _validate_tow() -> void:
	if current_target == null or not is_instance_valid(current_target):
		_emit_warning("Target became invalid during tow")
		_detach_from_target()
		return

	var speed := _get_current_speed()
	var angle := _compute_pivot_angle_deg()
	_pivot_angle_deg = angle

	if speed > max_safe_speed:
		_emit_warning("Tow speed %.1f m/s exceeds safe limit %.1f m/s" % [speed, max_safe_speed])

	if absf(angle) > max_safe_angle_deg:
		_emit_warning("Tow angle %.1f° exceeds safe limit %.1f°" % [angle, max_safe_angle_deg])

func _get_current_speed() -> float:
	if tug_rigid_body == null:
		return 0.0
	return tug_rigid_body.linear_velocity.length()

func _compute_pivot_angle_deg() -> float:
	if tug_rigid_body == null or current_target == null:
		return 0.0

	var tug_forward := -tug_rigid_body.global_transform.basis.z
	tug_forward.y = 0.0

	var target_forward := -current_target.global_transform.basis.z
	target_forward.y = 0.0

	if tug_forward.length_squared() < 0.0001 or target_forward.length_squared() < 0.0001:
		return 0.0

	var angle_rad := tug_forward.normalized().signed_angle_to(target_forward.normalized(), Vector3.UP)
	return rad_to_deg(angle_rad)

func _emit_warning(message: String) -> void:
	if debug_tow_warnings:
		print("[Towbar WARNING] ", message)
	push_warning("Towbar: " + message)
	tow_warning.emit(message)