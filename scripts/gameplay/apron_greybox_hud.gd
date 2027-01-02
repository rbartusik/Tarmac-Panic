class_name ApronGreyboxHud
extends CanvasLayer

## Test-loop driver for the attach -> tow -> arrive loop.
##
## DIEGETIC RULE (PLAN.md 5.1): crew-facing information is never rendered as
## non-diegetic HUD text. This node therefore draws NOTHING by default. It only
## drives the order lifecycle and logs transitions to the output console.
##
## `show_debug_hud` is a DEVELOPER switch. Enabling it is a build-time /
## testing affordance and must never be on in a crew-facing build.

@export_group("References")
@export var flight_order: FlightOrder
@export var towbar: Towbar
@export var tug: TugController

@export_group("Behavior")
@export var auto_start_order: bool = true
@export var debug_print_transitions: bool = true

@export_group("Developer Only")
## Off by default. When false, no on-screen text is created at all.
@export var show_debug_hud: bool = false :
	set(value):
		show_debug_hud = value
		if is_node_ready():
			_apply_hud_visibility()

## Developer-only node path for an existing Label, if you want a custom one.
@export var label_node_path: NodePath = NodePath("DebugLabel")
@export var debug_font_size: int = 16

var _label: Label
var _last_state: int = -1
var _last_tow_state: int = -1
var _last_warning_count: int = -1

func _ready() -> void:
	_ensure_label()
	_apply_hud_visibility()
	_connect_signals()

	if auto_start_order and flight_order != null:
		# Defer one frame so scene references are stable before starting.
		call_deferred("_start_order_deferred")

	_update_display()

func _process(_delta: float) -> void:
	_update_display()

func _apply_hud_visibility() -> void:
	## No on-screen manifest data is ever shown. Kill the label entirely
	## unless the developer explicitly opted in.
	if _label != null:
		_label.visible = show_debug_hud

func _start_order_deferred() -> void:
	if flight_order != null:
		flight_order.start_order()

func _ensure_label() -> void:
	if not show_debug_hud:
		# Developer debug surface disabled: make sure no label lingers.
		var stale := get_node_or_null(label_node_path)
		if stale is Label:
			stale.hide()
		return

	# Try to find an existing Label at the exported path.
	var existing := get_node_or_null(label_node_path)
	if existing is Label:
		_label = existing as Label
	elif existing != null:
		push_warning("ApronGreyboxHud: label_node_path '%s' is %s, expected Label." % [String(label_node_path), existing.get_class()])
		existing.queue_free()
		_label = _create_label()
	else:
		_label = _create_label()

	if _label == null:
		return

	_label.position = Vector2(10.0, 10.0)
	_label.add_theme_font_size_override("font_size", debug_font_size)
	_label.text = "Apron Greybox HUD initializing..."

func _create_label() -> Label:
	var label := Label.new()
	label.name = "DebugLabel"
	add_child(label)
	return label

func _connect_signals() -> void:
	if flight_order != null:
		if not flight_order.order_started.is_connected(_on_order_started):
			flight_order.order_started.connect(_on_order_started)
		if not flight_order.order_updated.is_connected(_on_order_updated):
			flight_order.order_updated.connect(_on_order_updated)
		if not flight_order.order_completed.is_connected(_on_order_completed):
			flight_order.order_completed.connect(_on_order_completed)
		if not flight_order.order_failed.is_connected(_on_order_failed):
			flight_order.order_failed.connect(_on_order_failed)
	
	if towbar != null:
		if not towbar.attached.is_connected(_on_towbar_attached):
			towbar.attached.connect(_on_towbar_attached)
		if not towbar.detached.is_connected(_on_towbar_detached):
			towbar.detached.connect(_on_towbar_detached)
		if not towbar.tow_warning.is_connected(_on_towbar_warning):
			towbar.tow_warning.connect(_on_towbar_warning)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if key_event.keycode == KEY_R:
			_restart_order()

func _restart_order() -> void:
	if flight_order == null:
		push_warning("ApronGreyboxHud: flight_order not assigned")
		return

	# Clear any active tow first so reset_order() and start_order() do not inherit stale joint state.
	if towbar != null and towbar.tow_state == Towbar.TowState.ATTACHED:
		towbar._detach_from_target()
		print("[ApronGreyboxHud] Cleared active tow before order restart")

	flight_order.reset_order()
	flight_order.start_order()
	print("[ApronGreyboxHud] Order restarted")

func _update_display() -> void:
	## No on-screen manifest / state / timing text. See PLAN.md 5.1.
	## The loop is driven entirely by world-space diegetic cues
	## (ApronVisualGuides rings + beacon) and the DelayMeter.
	return

func _get_mission_state_name(state: FlightOrder.MissionState) -> String:
	match state:
		FlightOrder.MissionState.IDLE:
			return "IDLE"
		FlightOrder.MissionState.BRIEFING:
			return "BRIEFING"
		FlightOrder.MissionState.ACTIVE:
			return "ACTIVE"
		FlightOrder.MissionState.COMPLETED:
			return "COMPLETED"
		FlightOrder.MissionState.FAILED:
			return "FAILED"
	return "UNKNOWN"

func _get_tow_state_name(state: Towbar.TowState) -> String:
	match state:
		Towbar.TowState.DETACHED:
			return "DETACHED"
		Towbar.TowState.READY_TO_ATTACH:
			return "READY"
		Towbar.TowState.ATTACHED:
			return "ATTACHED"
	return "UNKNOWN"

# --- Signal handlers ---

func _on_order_started(label: String) -> void:
	print("[ApronGreyboxHud] Order started: %s" % label)
	_last_state = -1  # Force state update

func _on_order_updated(state: FlightOrder.MissionState, time_left: float, warnings: int) -> void:
	if debug_print_transitions and state != _last_state:
		print("[ApronGreyboxHud] State change: %s (time: %.1f s, warnings: %d)" % [
			_get_mission_state_name(state),
			time_left,
			warnings
		])
		_last_state = state

func _on_order_completed(label: String, time_used: float) -> void:
	print("[ApronGreyboxHud] Order COMPLETED: %s (time: %.1f s)" % [label, time_used])

func _on_order_failed(label: String, reason: String) -> void:
	print("[ApronGreyboxHud] Order FAILED: %s - %s" % [label, reason])

func _on_towbar_attached(target: Node3D) -> void:
	print("[ApronGreyboxHud] Towbar attached to: %s" % target.name)
	_last_tow_state = -1  # Force state update

func _on_towbar_detached(target: Node3D) -> void:
	print("[ApronGreyboxHud] Towbar detached from: %s" % target.name)
	_last_tow_state = -1  # Force state update

func _on_towbar_warning(message: String) -> void:
	# Warnings are already printed by FlightOrder, just track count for display
	_last_warning_count = flight_order.warning_count if flight_order != null else 0