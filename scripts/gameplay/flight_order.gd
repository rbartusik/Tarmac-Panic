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

@export_group("Warning Guards")
@export var require_attached_for_warnings: bool = true
@export var warning_grace_sec: float = 1.5
@export var warning_cooldown_sec: float = 0.75
@export var ignore_unassigned_tug_warnings: bool = true

# --- Runtime state ---
var state: MissionState = MissionState.IDLE
var elapsed_time: float = 0.0
var remaining_time: float = 0.0
var warning_count: int = 0
var attached_target: Node3D = null
var _active_elapsed: float = 0.0
var _last_warning_msec: int = -100000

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
	_active_elapsed += delta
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

	_active_elapsed = 0.0
	_last_warning_msec = -100000
	state = MissionState.BRIEFING
	order_started.emit(order_label)
	state = MissionState.ACTIVE
	order_updated.emit(state, remaining_time, warning_count)

func reset_order() -> void:
	state = MissionState.IDLE
	elapsed_time = 0.0
	_active_elapsed = 0.0
	remaining_time = time_limit_sec
	warning_count = 0
	attached_target = null
	_last_warning_msec = -100000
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

func _on_towbar_attached(_target: Node3D) -> void:
	attached_target = _target

func _on_towbar_detached(_target: Node3D) -> void:
	attached_target = null

func _on_towbar_warning(message: String) -> void:
	if state != MissionState.ACTIVE:
		return
	if _active_elapsed < warning_grace_sec:
		return
	if require_attached_for_warnings and attached_target == null:
		return
	if ignore_unassigned_tug_warnings and message.to_lower().contains("not assigned"):
		return

	var now_msec := Time.get_ticks_msec()
	if (now_msec - _last_warning_msec) < int(warning_cooldown_sec * 1000.0):
		return
	_last_warning_msec = now_msec

	warning_count += 1
	print("[FlightOrder] Warning %d/%d: %s" % [warning_count, max_warnings_before_fail, message])
	order_updated.emit(state, remaining_time, warning_count)

	if warning_count >= max_warnings_before_fail:
		_fail_order("Too many tow warnings: " + message)

func _complete_order() -> void:
	if state != MissionState.ACTIVE:
		return

	state = MissionState.COMPLETED
	order_completed.emit(order_label, elapsed_time)
	order_updated.emit(state, remaining_time, warning_count)

func _fail_order(reason: String) -> void:
	if state != MissionState.ACTIVE:
		return

	state = MissionState.FAILED
	order_failed.emit(order_label, reason)
	order_updated.emit(state, remaining_time, warning_count)