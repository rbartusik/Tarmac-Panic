@tool
class_name ApronGreyboxBuilder
extends Node3D

## Procedural greybox apron layout builder (PLAN.md §2.2 / Milestone 0-1).
##
## Builds, at runtime (and in-editor when @tool), the painted apron ground markings without any
## external art assets:
##
##   * Painted yellow/dashed apron boundary (the inbound stop line, §1.2 step 1)
##   * Numbered hangar slots — Hangar 1 built now, clean empty hooks for Hangars 2-3
##   * Taxiway centreline + edge markings + hold-short bars
##   * A shared material library (.tres) so glossy/matte contrast is consistent (§5.4)
##
## Everything is additive: disable a group in the Inspector and gameplay is unaffected.
## Physics/collision contracts (Tug, Towbar, AttachJoint, FlightOrder, FlightOrderTarget) are
## untouched — this node only adds visual geometry under itself.

# --- Layout ---
@export_group("Layout")
## Half-extent of the apron slab in metres. Match ApronGround PlaneMesh size / 2.
@export_range(10.0, 300.0, 5.0) var apron_half_size: float = 60.0
## Height above the ground plane for painted geometry (avoids z-fighting).
@export_range(0.005, 0.5, 0.005) var paint_y_offset: float = 0.02
## Painted stroke width for boundary/centreline, in metres.
@export_range(0.05, 1.0, 0.05) var marking_width: float = 0.35

# --- Apron boundary ---
@export_group("Apron Boundary")
## Whether to paint the yellow dashed apron boundary.
@export var show_apron_boundary: bool = true
## Dash length along the boundary, in metres.
@export_range(0.5, 10.0, 0.25) var boundary_dash_length: float = 3.0
## Gap between dashes, in metres.
@export_range(0.25, 10.0, 0.25) var boundary_dash_gap: float = 2.0
## Inset of the boundary from the apron edge, in metres.
@export_range(0.0, 50.0, 0.5) var boundary_inset: float = 6.0

# --- Hangar slots ---
@export_group("Hangar Slots")
## Number of hangar slots to lay out (1 for now; 2-3 are clean hooks for M3).
@export_range(0, 3, 1) var hangar_slot_count: int = 1
## Width of each hangar slot (along X), in metres.
@export_range(4.0, 40.0, 0.5) var hangar_slot_width: float = 12.0
## Depth of each hangar slot (along Z), in metres.
@export_range(4.0, 40.0, 0.5) var hangar_slot_depth: float = 16.0
## Gap between adjacent hangar slots, in metres.
@export_range(0.0, 20.0, 0.5) var hangar_slot_gap: float = 4.0
## Z position of the hangar row (negative Z = north side of the apron).
@export var hangar_row_z: float = -42.0
## Paint the slot number on the apron in front of each slot.
@export var show_slot_numbers: bool = true
## Font size for the painted slot numbers.
@export_range(16, 256, 8) var slot_number_font_size: int = 96

# --- Taxiway ---
@export_group("Taxiway")
## Paint the taxiway centreline (white dashes) running east-west.
@export var show_taxiway_centerline: bool = true
## Paint hold-short bars where taxiway meets the apron boundary.
@export var show_hold_short_bars: bool = true
## Z position of the taxiway centreline.
@export var taxiway_z: float = 0.0

# --- Material library ---
@export_group("Material Library")
## Shared material library. If assigned, painted geometry samples from it (no ad-hoc materials).
## If null, a default library is generated so the apron still reads correctly.
@export var material_library: MaterialLibrary

# --- Runtime state ---
var _root: Node3D
var _paint_root: Node3D
var _slot_hook_root: Node3D
var _library: MaterialLibrary

func _ready() -> void:
	_root = Node3D.new()
	_root.name = "ApronLayout"
	add_child(_root)

	_paint_root = Node3D.new()
	_paint_root.name = "PaintedMarkings"
	_root.add_child(_paint_root)

	# Library must exist before anything samples a material from it.
	_ensure_library()

	# Clean hooks for Hangars 2-3: empty Node3Ds the level designer drops Hangar_2.tscn /
	# Hangar_3.tscn into. Positions are computed so adding a hangar never moves the others.
	_slot_hook_root = Node3D.new()
	_slot_hook_root.name = "HangarSlotHooks"
	_root.add_child(_slot_hook_root)
	_build_slot_hooks()

	_rebuild()

func _process(_delta: float) -> void:
	# @tool editor preview support: rebuild if the layout signature changed.
	if Engine.is_editor_hint():
		_rebuild_if_dirty()

# --- Slot hooks (clean expansion points for Hangars 2-3) -----------------#

func _build_slot_hooks() -> void:
	for child in _slot_hook_root.get_children():
		child.queue_free()
	for i in range(3):
		var hook := Node3D.new()
		hook.name = "Hangar%dSlot" % (i + 1)
		hook.position = _slot_center(i)
		# Visual-only marker so designers can see where the hangar goes in the viewport.
		var marker := MeshInstance3D.new()
		marker.name = "SlotOutline"
		var outline := BoxMesh.new()
		outline.size = Vector3(hangar_slot_width, 0.02, hangar_slot_depth)
		marker.mesh = outline
		marker.position = Vector3(0.0, paint_y_offset, 0.0)
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var outline_material := _library.get_material(&"paint_yellow") as StandardMaterial3D
		if outline_material != null:
			marker.material_override = outline_material
		hook.add_child(marker)
		_slot_hook_root.add_child(hook)

func _slot_center(index: int) -> Vector3:
	var pitch := hangar_slot_width + hangar_slot_gap
	var total_width := pitch * 3.0 - hangar_slot_gap
	var start_x := -total_width * 0.5 + hangar_slot_width * 0.5
	return Vector3(start_x + float(index) * pitch, 0.0, hangar_row_z)

# --- Material library ------------------------------------------------------#

func _ensure_library() -> void:
	if material_library != null:
		_library = material_library
		return
	_library = _create_default_library()
	material_library = _library

func _create_default_library() -> MaterialLibrary:
	var library := MaterialLibrary.new()

	library.matte_concrete = _flat_material(Color(0.42, 0.43, 0.45), 0.95)
	library.matte_rubber = _flat_material(Color(0.08, 0.08, 0.09), 1.0)

	library.paint_yellow = _flat_material(Color(0.98, 0.80, 0.08), 0.55)
	library.paint_white = _flat_material(Color(0.92, 0.93, 0.95), 0.55)
	library.paint_red = _flat_material(Color(0.85, 0.10, 0.10), 0.55)

	library.prop_yellow = _flat_material(Color(0.99, 0.78, 0.05), 0.45)
	library.fuel_nozzle_green = _flat_material(Color(0.10, 0.75, 0.25), 0.35)
	library.fuel_nozzle_blue = _flat_material(Color(0.10, 0.35, 0.85), 0.35)

	library.hangar_metal = _flat_material(Color(0.55, 0.57, 0.60), 0.6)
	library.tug_paint = _flat_material(Color(0.90, 0.55, 0.05), 0.4)

	return library

func _flat_material(colour: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = roughness
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CullMode.CULL_DISABLED
	return material

## Unshaded flat paint so markings stay legible under every lighting preset.
func _paint_material(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CullMode.CULL_DISABLED
	return material

func _paint_colour(role: StringName, fallback: Color) -> Color:
	var material := _library.get_material(role) as StandardMaterial3D
	if material != null:
		return material.albedo_color
	return fallback

# --- Rebuild ---------------------------------------------------------------#

var _last_signature: String = ""

func _rebuild_if_dirty() -> void:
	var signature := _signature()
	if signature != _last_signature:
		_rebuild()

func _signature() -> String:
	return "%0.2f|%0.2f|%0.2f|%d|%0.2f|%0.2f|%0.2f|%0.2f|%d|%0.2f|%d|%0.2f|%d|%d" % [
		apron_half_size, paint_y_offset, marking_width,
		int(show_apron_boundary), boundary_dash_length, boundary_dash_gap, boundary_inset,
		hangar_row_z, hangar_slot_count, hangar_slot_width, hangar_slot_depth, hangar_slot_gap,
		int(show_taxiway_centerline), int(show_hold_short_bars),
	]

func _rebuild() -> void:
	_last_signature = _signature()
	for child in _paint_root.get_children():
		child.queue_free()

	if show_apron_boundary:
		_build_apron_boundary()
	_build_hangar_slots()
	if show_taxiway_centerline:
		_build_taxiway_centerline()
	if show_hold_short_bars:
		_build_hold_short_bars()

func _build_apron_boundary() -> void:
	var half := apron_half_size - boundary_inset
	var y := paint_y_offset
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colour := _paint_colour(&"paint_yellow", Color(0.98, 0.80, 0.08))

	# Dashed rectangle boundary, four sides.
	_build_dashed_line(st, Vector3(-half, y, -half), Vector3(half, y, -half), colour)
	_build_dashed_line(st, Vector3(half, y, -half), Vector3(half, y, half), colour)
	_build_dashed_line(st, Vector3(half, y, half), Vector3(-half, y, half), colour)
	_build_dashed_line(st, Vector3(-half, y, half), Vector3(-half, y, -half), colour)

	# Solid inbound stop line just inside the boundary on the south side (where planes stop, §1.2).
	_build_solid_line(st, Vector3(-half + 2.0, y, half - 4.0), Vector3(half - 2.0, y, half - 4.0), marking_width * 1.5, colour)

	var mesh := st.commit()
	if mesh != null:
		var instance := MeshInstance3D.new()
		instance.name = "ApronBoundaryPaint"
		instance.mesh = mesh
		instance.material_override = _paint_material(colour)
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_paint_root.add_child(instance)

func _build_hangar_slots() -> void:
	if hangar_slot_count <= 0:
		return
	var y := paint_y_offset
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colour := _paint_colour(&"paint_yellow", Color(0.98, 0.80, 0.08))
	var number_colour := _paint_colour(&"paint_white", Color(0.92, 0.93, 0.95))

	for i in range(hangar_slot_count):
		var center := _slot_center(i)
		var half_w := hangar_slot_width * 0.5
		var half_d := hangar_slot_depth * 0.5
		# Solid slot outline (open at the apron-facing side so the plane can roll in).
		_build_solid_line(st, Vector3(center.x - half_w, y, center.z - half_d), Vector3(center.x + half_w, y, center.z - half_d), marking_width, colour)
		_build_solid_line(st, Vector3(center.x - half_w, y, center.z - half_d), Vector3(center.x - half_w, y, center.z + half_d), marking_width, colour)
		_build_solid_line(st, Vector3(center.x + half_w, y, center.z - half_d), Vector3(center.x + half_w, y, center.z + half_d), marking_width, colour)
		# Lead-in dashed line from the boundary toward the slot mouth.
		_build_dashed_line(st, Vector3(center.x, y, center.z + half_d), Vector3(center.x, y, hangar_row_z + hangar_slot_depth * 0.5 + 18.0), colour)

		if show_slot_numbers:
			_add_slot_number_label(center + Vector3(0.0, paint_y_offset + 0.05, hangar_slot_depth * 0.5 + 2.5), str(i + 1), number_colour)

	var mesh := st.commit()
	if mesh != null:
		var instance := MeshInstance3D.new()
		instance.name = "HangarSlotPaint"
		instance.mesh = mesh
		instance.material_override = _paint_material(colour)
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_paint_root.add_child(instance)

func _build_taxiway_centerline() -> void:
	var half := apron_half_size - boundary_inset
	var y := paint_y_offset
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colour := _paint_colour(&"paint_white", Color(0.92, 0.93, 0.95))
	_build_dashed_line(st, Vector3(-half, y, taxiway_z), Vector3(half, y, taxiway_z), colour)

	var mesh := st.commit()
	if mesh != null:
		var instance := MeshInstance3D.new()
		instance.name = "TaxiwayCenterline"
		instance.mesh = mesh
		instance.material_override = _paint_material(colour)
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_paint_root.add_child(instance)

func _build_hold_short_bars() -> void:
	var half := apron_half_size - boundary_inset
	var y := paint_y_offset
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colour := _paint_colour(&"paint_yellow", Color(0.98, 0.80, 0.08))

	# Double hold-short bars where the taxiway crosses into each hangar lead-in.
	for i in range(maxi(hangar_slot_count, 1)):
		var center := _slot_center(i)
		_build_solid_line(st, Vector3(center.x - 2.0, y, taxiway_z + 1.0), Vector3(center.x + 2.0, y, taxiway_z + 1.0), marking_width, colour)
		_build_solid_line(st, Vector3(center.x - 2.0, y, taxiway_z + 2.0), Vector3(center.x + 2.0, y, taxiway_z + 2.0), marking_width, colour)

	var mesh := st.commit()
	if mesh != null:
		var instance := MeshInstance3D.new()
		instance.name = "HoldShortBars"
		instance.mesh = mesh
		instance.material_override = _paint_material(colour)
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_paint_root.add_child(instance)

# --- Primitive painters ----------------------------------------------------#

func _build_dashed_line(st: SurfaceTool, start: Vector3, end: Vector3, colour: Color) -> void:
	var direction := end - start
	var length := direction.length()
	if length < 0.001:
		return
	var unit := direction.normalized()
	var travelled := 0.0
	while travelled < length:
		var dash_end := minf(travelled + boundary_dash_length, length)
		_build_solid_line(st, start + unit * travelled, start + unit * dash_end, marking_width, colour)
		travelled = dash_end + boundary_dash_gap

func _build_solid_line(st: SurfaceTool, start: Vector3, end: Vector3, width: float, colour: Color) -> void:
	var direction := end - start
	direction.y = 0.0
	if direction.length_squared() < 0.000001:
		return
	var unit := direction.normalized()
	var side := Vector3.UP.cross(unit).normalized()
	var offset := side * (width * 0.5)
	_add_triangle(st, start + offset, end + offset, end - offset, colour)
	_add_triangle(st, start + offset, end - offset, start - offset, colour)

func _add_triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, colour: Color) -> void:
	st.set_color(colour)
	st.add_vertex(a)
	st.set_color(colour)
	st.add_vertex(b)
	st.set_color(colour)
	st.add_vertex(c)

func _add_slot_number_label(world_position: Vector3, text: String, colour: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = slot_number_font_size
	label.pixel_size = 0.02
	label.outline_size = 8
	label.modulate = colour
	label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	label.position = world_position
	label.no_depth_test = false
	_paint_root.add_child(label)