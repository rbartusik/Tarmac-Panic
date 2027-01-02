@tool
class_name ApronVisualGuides
extends Node3D

## Procedural visual reference helper for the greybox apron.
##
## Builds high-contrast painted ground markings plus toggleable gameplay markers at runtime,
## with no external art assets, so speed / yaw / puddle boundaries read clearly from CabCamera:
##
##   * Background grid + taxiway axis lines  -> heading and drift reference
##   * Distance ladder (minor/major rungs)   -> speed reference while driving/towing
##   * Optional painted metre numbers        -> absolute position reference
##   * Arrival radius ring, attach-range rings, tow link line, target beacon
##
## Everything is additive: disable any group in the Inspector and gameplay is unaffected.
## The script is @tool so markings can be judged in the editor viewport, not just on F5.

const _GRID_COLOR: Color = Color(0.13, 0.22, 0.26)
const _AXIS_COLOR: Color = Color(0.98, 0.84, 0.10)
const _TICK_MINOR_COLOR: Color = Color(0.72, 0.78, 0.84)
const _TICK_MAJOR_COLOR: Color = Color(0.05, 0.92, 0.95)
const _ARRIVAL_COLOR: Color = Color(0.20, 1.00, 0.45)
const _ATTACH_COLOR: Color = Color(0.95, 0.55, 0.10)
const _LINK_COLOR: Color = Color(0.85, 0.85, 0.30)
## Diegetic marshalling-wand beacon colours (PLAN.md 5.2). Replaces the old
## placeholder magenta so the tow target reads as real airside lighting.
const _BEACON_COLOR: Color = Color(1.00, 0.86, 0.35)      # steady amber column
const _BEACON_FLASH_COLOR: Color = Color(1.00, 0.22, 0.18) # flashing red, warning state
const _BEACON_CAP_COLOR: Color = Color(0.20, 0.95, 0.55)   # green cap = ready to tow

# --- Ground markings ---
@export_group("Ground Markings")
## Master toggle for the painted reference set.
@export var show_markings: bool = true
## Half-extent of the marked area. Match this to the ground PlaneMesh (60 for a 120x120 apron).
@export_range(5.0, 400.0, 5.0) var apron_half_size: float = 60.0
## Spacing of the faint background grid, in metres.
@export_range(1.0, 20.0, 0.5) var grid_spacing: float = 5.0
## Painted stroke width for grid and axis lines, in metres.
@export_range(0.02, 1.0, 0.02) var marking_width: float = 0.18
## Spacing between distance ladder rungs, in metres.
@export_range(0.25, 10.0, 0.25) var tick_spacing: float = 1.0
## Draw a longer, brighter rung every N minor rungs.
@export_range(2, 50, 1) var major_tick_step: int = 10
## Total span of a minor rung across the axis line, in metres.
@export_range(0.2, 6.0, 0.1) var minor_tick_length: float = 1.6
## Total span of a major rung, in metres.
@export_range(0.4, 12.0, 0.1) var major_tick_length: float = 3.4
## Height above the ground plane; small enough to avoid shadow acne, large enough to beat z-fighting.
@export_range(0.005, 0.5, 0.005) var markings_y_offset: float = 0.03

# --- Painted distance numbers ---
@export_group("Painted Distance Numbers")
## Paint metre counts along both axis lines (opt-in: spawns Label3D nodes).
@export var show_distance_numbers: bool = false
## Spacing between painted numbers, in metres.
@export_range(5.0, 100.0, 5.0) var number_spacing: float = 20.0

# --- Gameplay markers ---
@export_group("Gameplay Markers")
## Ring + beacon over the aircraft the order is currently towing.
@export var show_target_marker: bool = true
## Ring at each tow target showing Towbar.attach_range, plus a link line back to the tug.
@export var show_attach_range: bool = true
## Ring at FlightOrder.target_zone with radius FlightOrder.arrival_radius.
@export var show_arrival_radius: bool = true

# --- Marker references ---
@export_group("Marker References")
## Supplies target_zone and arrival_radius. Markers stay hidden while unassigned.
@export var flight_order: FlightOrder
## Supplies attach_range, tow_targets, current_target and tug_rigid_body.
@export var towbar: Towbar
## Optional tug override; falls back to Towbar.tug_rigid_body when left empty.
@export var tug: Node3D

# --- Marker style ---
@export_group("Marker Style")
@export_range(16, 256, 8) var ring_segments: int = 96
@export_range(0.02, 0.5, 0.02) var ring_width: float = 0.16
## Height of the beacon column above the tow target.
@export_range(0.5, 20.0, 0.5) var beacon_height: float = 6.0

var _markings_instance: MeshInstance3D
var _numbers_root: Node3D
var _marker_root: Node3D
var _arrival_ring: MeshInstance3D
var _attach_rings: Array[MeshInstance3D] = []
var _tow_link: MeshInstance3D
var _beacon: MeshInstance3D
var _beacon_cap: MeshInstance3D
var _marking_material: StandardMaterial3D
var _link_material: StandardMaterial3D
var _beacon_material: StandardMaterial3D

var _marking_signature: String = ""
var _numbers_signature: String = ""
var _beacon_height_built: float = -1.0
var _arrival_ring_radius: float = -1.0
var _attach_ring_radii: Array[float] = []

func _ready() -> void:
	_markings_instance = MeshInstance3D.new()
	_markings_instance.name = "VisualGuidesMarkings"
	_numbers_root = Node3D.new()
	_numbers_root.name = "VisualGuidesNumbers"
	_marker_root = Node3D.new()
	_marker_root.name = "VisualGuidesMarkers"
	add_child(_markings_instance)
	add_child(_numbers_root)
	add_child(_marker_root)

	_marking_material = _create_flat_material()
	_markings_instance.material_override = _marking_material
	_markings_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_arrival_ring = _create_ring_node("ArrivalRadiusRing")
	_tow_link = MeshInstance3D.new()
	_tow_link.name = "TowLinkLine"
	_marker_root.add_child(_tow_link)
	_tow_link.material_override = _marking_material
	_tow_link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beacon = MeshInstance3D.new()
	_beacon.name = "TargetBeacon"
	_marker_root.add_child(_beacon)
	_beacon.material_override = _marking_material
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Small lamp head on top of the column so the beacon reads as a real
	# airside light rather than a debug box.
	_beacon_cap = MeshInstance3D.new()
	_beacon_cap.name = "TargetBeaconLamp"
	_marker_root.add_child(_beacon_cap)
	_beacon_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_link_material = _create_solid_material(_LINK_COLOR)
	_beacon_material = _create_solid_material(_BEACON_COLOR)
	_beacon_material.albedo_color = _BEACON_COLOR
	_beacon_material.emission_enabled = true
	_beacon_material.emission = _BEACON_COLOR
	_beacon_material.emission_energy_multiplier = 1.6
	_beacon_cap.material_override = _create_solid_material(_BEACON_CAP_COLOR)
	_tow_link.material_override = _link_material
	_beacon.material_override = _beacon_material

	# Unit-length segment along local +Z so it can be stretched with scale.z.
	var link_mesh := BoxMesh.new()
	link_mesh.size = Vector3(1.0, 1.0, 1.0)
	_tow_link.mesh = link_mesh

	_markings_instance.visible = show_markings
	_rebuild_markings()
	_rebuild_numbers()

func _create_flat_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CullMode.CULL_DISABLED
	return material

func _create_solid_material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CullMode.CULL_DISABLED
	return material

func _create_ring_node(node_name: StringName) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = node_name
	_marker_root.add_child(ring)
	ring.material_override = _marking_material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return ring

func _process(_delta: float) -> void:
	_rebuild_if_dirty()
	_update_markers()

# --- Static ground markings ---------------------------------------------#

func _rebuild_if_dirty() -> void:
	var signature := _marking_signature_string()
	if signature != _marking_signature:
		_markings_instance.visible = show_markings
		_rebuild_markings()

	var numbers_signature := "%s|%0.2f" % [str(show_distance_numbers), number_spacing]
	if numbers_signature != _numbers_signature:
		_rebuild_numbers()

func _marking_signature_string() -> String:
	return "%0.2f|%0.2f|%0.2f|%d|%0.2f|%0.2f|%0.2f" % [
		apron_half_size,
		grid_spacing,
		marking_width,
		tick_spacing,
		major_tick_step,
		minor_tick_length,
		major_tick_length,
	]

func _rebuild_markings() -> void:
	var half := apron_half_size
	var spacing := maxf(grid_spacing, 0.5)
	var y := markings_y_offset
	var half_width := marking_width * 0.5

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Background grid, parallel to Z.
	var line_count := int(floor((half * 2.0) / spacing)) + 1
	for i in line_count:
		var x := -half + float(i) * spacing
		if absf(x) < half_width:
			continue # The centre axis line already covers it.
		_push_strip(st, Vector3(x, y, -half), Vector3(x, y, half), marking_width, _GRID_COLOR)

	# Background grid, parallel to X.
	for i in line_count:
		var z := -half + float(i) * spacing
		if absf(z) < half_width:
			continue
		_push_strip(st, Vector3(-half, y, z), Vector3(half, y, z), marking_width, _GRID_COLOR)

	# Taxiway axis lines (the primary heading reference from the cab camera).
	_push_strip(st, Vector3(0.0, y, -half), Vector3(0.0, y, half), marking_width, _AXIS_COLOR)
	_push_strip(st, Vector3(-half, y, 0.0), Vector3(half, y, 0.0), marking_width, _AXIS_COLOR)

	# Distance ladder on both axes: passing rungs sells speed, rung spacing sells yaw.
	var rung_count := int(floor((half * 2.0) / maxf(tick_spacing, 0.05)))
	for i in rung_count:
		var offset := -half + float(i) * tick_spacing
		var is_major := (i % major_tick_step) == 0
		var span := major_tick_length if is_major else minor_tick_length
		var width := marking_width * (1.75 if is_major else 1.0)
		var colour := _TICK_MAJOR_COLOR if is_major else _TICK_MINOR_COLOR
		_push_strip(st, Vector3(-span * 0.5, y + 0.002, offset), Vector3(span * 0.5, y + 0.002, offset), width, colour)
		_push_strip(st, Vector3(offset, y + 0.004, -span * 0.5), Vector3(offset, y + 0.004, span * 0.5), width, colour)

	_marking_signature = _marking_signature_string()

	if show_markings:
		_markings_instance.mesh = st.commit()
	else:
		_markings_instance.mesh = null

func _push_strip(st: SurfaceTool, start: Vector3, end: Vector3, width: float, colour: Color) -> void:
	var direction := end - start
	direction.y = 0.0
	if direction.length_squared() < 0.000001:
		return
	var unit := direction.normalized()
	var side := Vector3.UP.cross(unit).normalized()
	var offset := side * (width * 0.5)
	var a := start + offset
	var b := end + offset
	var c := end - offset
	var d := start - offset
	_add_triangle(st, a, b, c, colour)
	_add_triangle(st, a, c, d, colour)

func _add_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, colour: Color) -> void:
	st.set_color(colour)
	st.add_vertex(a)
	st.set_color(colour)
	st.add_vertex(b)
	st.set_color(colour)
	st.add_vertex(c)

# --- Painted distance numbers -------------------------------------------#

func _rebuild_numbers() -> void:
	for child in _numbers_root.get_children():
		child.queue_free()

	_numbers_signature = "%s|%0.2f" % [str(show_distance_numbers), number_spacing]

	if not show_distance_numbers:
		return

	var step := maxf(number_spacing, 1.0)
	var half := apron_half_size
	var count := int(floor((half * 2.0) / step))
	for i in range(count + 1):
		var value := int(round((-half + float(i) * step)))
		_add_number_label(Vector3(2.4, markings_y_offset + 0.05, -half + float(i) * step), str(value) + " m")
		if value != 0:
			_add_number_label(Vector3(-half + float(i) * step, markings_y_offset + 0.05, 2.4), str(value) + " m")

func _add_number_label(world_position: Vector3, text: String) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.pixel_size = 0.005
	label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	label.position = world_position
	_numbers_root.add_child(label)

# --- Dynamic markers ---------------------------------------------------#

func _update_markers() -> void:
	var order := flight_order
	var bar := towbar

	_update_arrival_ring(order)
	_update_attach_markers(bar)
	_update_beacon(bar)

func _update_arrival_ring(order: FlightOrder) -> void:
	var zone: Node3D = null
	if order != null and is_instance_valid(order.target_zone):
		zone = order.target_zone

	if not show_arrival_radius or zone == null:
		_arrival_ring.visible = false
		return

	var radius := maxf(order.arrival_radius, 0.2)
	_arrival_ring.global_position = Vector3(zone.global_position.x, markings_y_offset + 0.02, zone.global_position.z)
	_arrival_ring.visible = true
	if absf(radius - _arrival_ring_radius) > 0.02:
		_arrival_ring_radius = radius
		_arrival_ring.mesh = _build_ring_mesh(radius, _ARRIVAL_COLOR)

func _update_attach_markers(bar: Towbar) -> void:
	var targets := _collect_targets(bar)
	_ensure_ring_pool(targets.size())

	for i in _attach_rings.size():
		var ring := _attach_rings[i]
		if i >= targets.size() or not show_attach_range:
			ring.visible = false
			continue

		var target: Node3D = targets[i]
		if target == null or not is_instance_valid(target):
			ring.visible = false
			continue

		var radius := maxf(bar.attach_range, 0.2) if bar != null else 4.0
		ring.global_position = Vector3(target.global_position.x, markings_y_offset + 0.03, target.global_position.z)
		ring.visible = true
		if i >= _attach_ring_radii.size() or absf(radius - _attach_ring_radii[i]) > 0.02:
			while _attach_ring_radii.size() <= i:
				_attach_ring_radii.append(-1.0)
			_attach_ring_radii[i] = radius
			ring.mesh = _build_ring_mesh(radius, _ATTACH_COLOR)

	_update_tow_link(bar)

func _ensure_ring_pool(count: int) -> void:
	while _attach_rings.size() < count:
		var index := _attach_rings.size()
		_attach_rings.append(_create_ring_node("AttachRangeRing%d" % index))
		_attach_ring_radii.append(-1.0)

## Safe accessor for the attached/current tow target. Returns null if the bar is null or doesn't have the property.
func _get_current_target(bar: Node3D) -> Node3D:
	if bar == null or not bar.has_method("get"):
		return null
	# Try to get the current_target property safely
	var obj: Variant = bar.get("current_target")
	if obj != null and obj is Node3D:
		return obj as Node3D
	return null

func _collect_targets(bar: Node3D) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if bar == null:
		return result

	# Get current_target safely
	var current: Node3D = _get_current_target(bar)
	if current != null and is_instance_valid(current):
		result.append(current)
		return result

	# Get tow_targets safely
	var targets_obj: Variant = bar.get("tow_targets")
	if targets_obj != null and targets_obj is Array:
		var targets: Array = targets_obj
		for target in targets:
			if target != null and target is Node3D and is_instance_valid(target):
				result.append(target)

	return result

func _update_tow_link(bar: Node3D) -> void:
	var tug_node: Node3D = _resolve_tug(bar)

	var link_target: Node3D = null
	if bar != null:
		var current := _get_current_target(bar)
		if current != null and is_instance_valid(current):
			link_target = current

	if not show_attach_range or tug_node == null or link_target == null:
		_tow_link.visible = false
		return

	var start := Vector3(tug_node.global_position.x, markings_y_offset + 0.05, tug_node.global_position.z)
	var destination := Vector3(link_target.global_position.x, markings_y_offset + 0.05, link_target.global_position.z)
	_tow_link.visible = true
	_apply_segment_transform(_tow_link, start, destination, marking_width * 1.25)

func _resolve_tug(bar: Node3D) -> Node3D:
	if tug != null and is_instance_valid(tug):
		return tug
	if bar != null:
		var tug_rb_obj: Variant = bar.get("tug_rigid_body")
		if tug_rb_obj != null and tug_rb_obj is Node3D and is_instance_valid(tug_rb_obj):
			return tug_rb_obj as Node3D
	return null

## Stretches a unit-length (local +Z) BoxMesh between two flat points using only
## position/rotation/scale, so no basis-matrix ordering assumptions are involved.
func _apply_segment_transform(instance: MeshInstance3D, start: Vector3, destination: Vector3, width: float) -> void:
	var direction := destination - start
	direction.y = 0.0
	var length := direction.length()
	if length < 0.01:
		instance.visible = false
		return

	instance.global_position = (start + destination) * 0.5
	instance.rotation_degrees = Vector3(0.0, rad_to_deg(atan2(direction.x, direction.z)), 0.0)
	instance.scale = Vector3(width, width, length)

func _update_beacon(bar: Node3D) -> void:
	var target: Node3D = null
	var is_attached := false
	if bar != null:
		var current: Node3D = _get_current_target(bar)
		if current != null and is_instance_valid(current):
			# Attached (or READY_TO_ATTACH) target.
			target = current
			is_attached = bool(bar.get("tow_state") == Towbar.TowState.ATTACHED)
		else:
			# Not attached yet: fall back to the nearest in-range tow target so the
			# beacon/ring still reads while the player lines up the attach.
			target = _closest_valid_target(bar)

	if not show_target_marker or target == null:
		_beacon.visible = false
		_beacon_cap.visible = false
		return

	var height := maxf(beacon_height, 0.1)
	if absf(height - _beacon_height_built) > 0.01:
		var box := BoxMesh.new()
		box.size = Vector3(0.18, height, 0.18)
		_beacon.mesh = box
		var cap := BoxMesh.new()
		cap.size = Vector3(0.42, 0.42, 0.42)
		_beacon_cap.mesh = cap
		_beacon_height_built = height

	# Amber once the aircraft is moving under tow; steady green cap means
	# "hooked up and good to go". Red flash is reserved for tow warnings.
	var flashing := bar != null and _towbar_warning_active(bar)
	var column_colour := _BEACON_FLASH_COLOR if flashing else _BEACON_COLOR
	_beacon_material.albedo_color = column_colour
	_beacon_material.emission = column_colour
	_beacon_cap.visible = true

	var top := target.global_position + Vector3(0.0, height, 0.0)
	_beacon.global_position = target.global_position + Vector3(0.0, height * 0.5, 0.0)
	_beacon_cap.global_position = top + Vector3(0.0, 0.21, 0.0)
	_beacon.visible = true

func _towbar_warning_active(bar: Node3D) -> bool:
	if bar == null:
		return false
	var recent: Variant = bar.get("tow_warning_active")
	if recent != null and recent is bool:
		return recent as bool
	return false

## Nearest valid entry from Towbar.tow_targets, regardless of attach state.
## Prefers a target within Towbar.attach_range (attach-ready), otherwise any target.
func _closest_valid_target(bar: Node3D) -> Node3D:
	var tug_node: Node3D = _resolve_tug(bar)
	if tug_node == null:
		# Get tow_targets safely
		var fallback_targets: Variant = bar.get("tow_targets")
		if fallback_targets != null and fallback_targets is Array:
			var targets: Array = fallback_targets
			for candidate in targets:
				if candidate != null and candidate is Node3D and is_instance_valid(candidate):
					return candidate as Node3D
		return null

	# Get attach_range safely
	var attach_range: float = 4.0
	var attach_range_obj: Variant = bar.get("attach_range")
	if attach_range_obj != null and attach_range_obj is float:
		attach_range = attach_range_obj

	var in_range: Node3D = null
	var in_range_distance := INF
	var any_target: Node3D = null
	var any_distance := INF
	
	# Get tow_targets safely
	var listed_targets: Variant = bar.get("tow_targets")
	if listed_targets != null and listed_targets is Array:
		var targets: Array = listed_targets
		for candidate in targets:
			if candidate == null or not (candidate is Node3D) or not is_instance_valid(candidate):
				continue
			var distance: float = tug_node.global_position.distance_to(candidate.global_position)
			if distance < any_distance:
				any_target = candidate
				any_distance = distance
			if distance <= attach_range and distance < in_range_distance:
				in_range = candidate
				in_range_distance = distance

	return in_range if in_range != null else any_target

func _build_ring_mesh(radius: float, colour: Color) -> ArrayMesh:
	var segments := maxi(ring_segments, 8)
	var inner := maxf(radius - ring_width * 0.5, 0.01)
	var outer := radius + ring_width * 0.5

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in segments:
		var angle_a := (float(i) / float(segments)) * (PI * 2.0)
		var angle_b := ((float(i) + 1.0) / float(segments)) * (PI * 2.0)
		var p0 := Vector3(cos(angle_a) * inner, 0.0, sin(angle_a) * inner)
		var p1 := Vector3(cos(angle_b) * inner, 0.0, sin(angle_b) * inner)
		var p2 := Vector3(cos(angle_b) * outer, 0.0, sin(angle_b) * outer)
		var p3 := Vector3(cos(angle_a) * outer, 0.0, sin(angle_a) * outer)

		st.set_color(colour)
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(p2)
		st.set_color(colour)
		st.add_vertex(p0)
		st.add_vertex(p2)
		st.add_vertex(p3)

	return st.commit()
