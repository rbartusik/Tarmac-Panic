class_name FlightOrder
extends Resource

enum FuelType { AVGAS, JET_A }
enum State {
	INBOUND,
	TAXIING,
	WAITING_FOR_TOW,
	BEING_TOWED,
	SERVICING,
	PUSHING_OUT,
	DEPARTED,
	OVERDUE,
}

@export var flight_id: String = "TP-000"
@export var fuel_type: FuelType = FuelType.AVGAS
@export var target_fuel_liters: float = 0.0
@export var airframe_class: String = "prop_small"
@export var assigned_hangar: int = 1
@export var deadline_seconds: float = 120.0
@export var spawn_point: Vector3 = Vector3.ZERO
@export var taxi_path: PackedVector3Array = PackedVector3Array()
@export var initial_faults: Array[Resource] = []

var state: State = State.INBOUND
var fuel_loaded: float = 0.0
var faults_repaired: int = 0
