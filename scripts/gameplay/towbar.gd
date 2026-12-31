class_name Towbar
extends Node3D

signal coupled_changed(is_coupled: bool, target: Node3D)
signal jackknife_warning(angle_deg: float)
signal jackknife_broken(angle_deg: float)

@export_group("Coupling Nodes")
@export var tug_hitch: Node3D
@export var tug_body: RigidBody3D
@export var hitch_joint: PinJoint3D

@export_group("Limits")
@export var max_couple_distance: float = 3.5
@export var jackknife_warn_deg: float = 48.0
@export var jackknife_break_deg: float = 60.0

var coupled_aircraft: RigidBody3D = null
var current_angle_deg: float = 0.0

func _is_authoritative() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return true
	return multiplayer.is_server()

func _physics_process(_delta: float) -> void:
	if not _is_authoritative():
		return
	if coupled_aircraft == null or tug_body == null:
		current_angle_deg = 0.0
		return

	current_angle_deg = _compute_pivot_angle_deg()
	if current_angle_deg >= jackknife_break_deg:
		var break_angle := current_angle_deg
		_uncouple_internal()
		jackknife_broken.emit(break_angle)
	elif current_angle_deg >= jackknife_warn_deg:
		jackknife_warning.emit(current_angle_deg)

@rpc("any_peer", "call_local", "reliable")
func request_couple_towbar(aircraft_path: NodePath) -> void:
	if not _is_authoritative():
		return
	if coupled_aircraft != null:
		return

	var target := get_node_or_null(aircraft_path)
	if target == null or not (target is RigidBody3D):
		return

	var hitch_pos := tug_hitch.global_position if tug_hitch != null else global_position
	if hitch_pos.distance_to(target.global_position) > max_couple_distance:
		return

	coupled_aircraft = target as RigidBody3D
	if hitch_joint != null and tug_body != null:
		hitch_joint.node_a = tug_body.get_path()
		hitch_joint.node_b = coupled_aircraft.get_path()

	coupled_changed.emit(true, coupled_aircraft)

@rpc("any_peer", "call_local", "reliable")
func request_uncouple_towbar() -> void:
	if not _is_authoritative():
		return
	_uncouple_internal()

func _uncouple_internal() -> void:
	if coupled_aircraft == null:
		return
	var previous := coupled_aircraft
	coupled_aircraft = null
	current_angle_deg = 0.0
	if hitch_joint != null:
		hitch_joint.node_a = NodePath()
		hitch_joint.node_b = NodePath()
	coupled_changed.emit(false, previous)

func _compute_pivot_angle_deg() -> float:
	var tug_fwd := -tug_body.global_transform.basis.z
	tug_fwd.y = 0.0
	var craft_fwd := -coupled_aircraft.global_transform.basis.z
	craft_fwd.y = 0.0
	if tug_fwd.length_squared() < 0.0001 or craft_fwd.length_squared() < 0.0001:
		return 0.0
	return rad_to_deg(tug_fwd.normalized().angle_to(craft_fwd.normalized()))