class_name FlightOrder
extends Node

# --- Mission states for the pushback/tow objective ---
enum MissionState {
	IDLE,          # Not yet started; waiting to begin briefing or auto-start
	BRIEFING,      # Order shown/briefed, not yet active
	ACTIVE,        # Tug is attached and towing toward target
	COMPLETED,     # Aircraft reached target zone within time
	FAILED         # Failed due to timeout or too many warnings
}

# --- Order identity ---
@export_group("Order Identity")
@export var order_label: String = "TOW FLIGHT TP-000"
@export var flight_id: String = "TP-000"

# --- Objective targets ---
@export_group("Objective")
@export var towbar: Towbar
@export var target_zone: Node3D
@export var arrival_radius: float = 3.0

# --- Constraints ---
@export_group("Constraints")
@export var time_limit_sec: float = 180.0
@export var max_warnings_before_fail: int = 3

# --- Runtime state ---
var state: MissionState = MissionState.IDLE
var elapsed_time: float = 0.0
var remaining_time: float = 0.0
var warning_count: int = 0
var attached_target: Node3D = null

# --- HUD signals (for future UI binding) ---
signal order_started(label: String)
signal order_updated(state: MissionState, time_left: float, warnings: int)
signal order_completed(label: String, time_used: float)
signal order_failed(label: String, reason: String)

func _ready() -> void:
	_connect_towbar_signals()
	reset_order()

func _process(delta: float) -> void:
	if state != MissionState.ACTIVE:
		return
	
	elapsed_time += delta
	remaining_time = maxf(time_limit_sec - elapsed_time, 0.0)
	
	_check_arrival()
	_check_time_limit()
	
	order_updated.emit(state, remaining_time, warning_count)

func _check_arrival() -> void:
	if target_zone == null or attached_target == null:
		return
	
	var distance := attached_target.global_position.distance_to(target_zone.global_position)
	if distance <= arrival_radius:
		_complete_order()

func _check_time_limit() -> void:
	if remaining_time <= 0.0:
		_fail_order("Time limit exceeded")

# --- Public API ---
func start_order() -> void:
	if state != MissionState.IDLE and state != MissionState.BRIEFING:
		push_warning("FlightOrder: start_order() called from invalid state %d" % state)
		return
	
	state = MissionState.BRIEFING
	order_started.emit(order_label)
	state = MissionState.ACTIVE

func reset_order() -> void:
	state = MissionState.IDLE
	elapsed_time = 0.0
	remaining_time = time_limit_sec
	warning_count = 0
	attached_target = null
	order_updated.emit(state, remaining_time, warning_count)

func abort_order(reason: String) -> void:
	if state != MissionState.ACTIVE:
		return
	_fail_order(reason)

# --- Internal logic ---
func _connect_towbar_signals() -> void:
	if towbar == null:
		push_warning("FlightOrder: towbar not assigned")
		return
	
	if not towbar.attached.is_connected(_on_towbar_attached):
		towbar.attached.connect(_on_towbar_attached)
	if not towbar.detached.is_connected(_on_towbar_detached):
		towbar.detached.connect(_on_towbar_detached)
	if not towbar.tow_warning.is_connected(_on_towbar_warning):
		towbar.tow_warning.connect(_on_towbar_warning)

func _on_towbar_attached(target: Node3D) -> void:
	attached_target = target

func _on_towbar_detached(target: Node3D) -> void:
	attached_target = null

func _on_towbar_warning(message: String) -> void:
	if state != MissionState.ACTIVE:
		return
	
	warning_count += 1
	print("[FlightOrder] Warning %d/%d: %s" % [warning_count, max_warnings_before_fail, message])
	
	if warning_count >= max_warnings_before_fail:
		_fail_order("Too many tow warnings: " + message)

func _complete_order() -> void:
	if state != MissionState.ACTIVE:
		return
	
	state = MissionState.COMPLETED
	order_completed.emit(order_label, elapsed_time)

func _fail_order(reason: String) -> void:
	if state != MissionState.ACTIVE:
		return
	
	state = MissionState.FAILED
	order_failed.emit(order_label, reason)
