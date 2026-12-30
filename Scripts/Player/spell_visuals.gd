extends Node3D

@export var visual_scene: PackedScene

@export_group("FORMATION PARAMETERS")
@export var formation_radius: float = 0.8
@export var arc_angle: float = 120.0
@export var formation_offset: Vector3 = Vector3(0, 0.3, -0.5)

@export_group("FLOATING PARAMETERS")
@export var floating_amplitude: float = 0.08
@export var floating_frequency: float = 2.0

var elapsed_time: float = 0.0
var charge_phases: Array[float] = []
var target_positions: Array[Vector3] = []

var charges: Array[Node3D] = []


func _process(delta: float) -> void:
	elapsed_time += delta

	for i in range(charges.size()):
		if i >= target_positions.size() or i >= charge_phases.size():
			continue

		var floating_offset = sin(
			elapsed_time * floating_frequency + charge_phases[i]
		) * floating_amplitude

		var desired_position = target_positions[i]
		desired_position.y += floating_offset

		charges[i].position = desired_position


func initialize_charges(initial_charges: int) -> void:
	clear_charges()

	for i in range(initial_charges):
		var charge: Node3D = visual_scene.instantiate()
		add_child(charge)

		charges.append(charge)
		charge_phases.append(randf_range(0.0, TAU))

	reposition_charges()


func clear_charges() -> void:
	for charge in charges:
		charge.queue_free()

	charges.clear()
	charge_phases.clear()
	target_positions.clear()


func calculate_formation_position() -> Array[Vector3]:
	var charge_positions: Array[Vector3] = []
	var charge_count: int = charges.size()

	if charge_count == 0:
		return charge_positions

	if charge_count == 1:
		charge_positions.append(formation_offset + Vector3(0, 0, -formation_radius))
		return charge_positions

	var angular_separation: float = deg_to_rad(arc_angle) / (charge_count - 1)

	for i in range(charge_count):
		var charge_angle: float = -(deg_to_rad(arc_angle) / 2.0) + i * angular_separation

		var x_pos: float = formation_radius * sin(charge_angle)
		var z_pos: float = -formation_radius * cos(charge_angle)

		var desired_position: Vector3 = formation_offset + Vector3(x_pos, 0, z_pos)

		charge_positions.append(desired_position)

	return charge_positions


func reposition_charges() -> void:
	target_positions = calculate_formation_position()


func consume_charge() -> void:
	if charges.is_empty():
		return

	charges[0].queue_free()

	charges.remove_at(0)
	charge_phases.remove_at(0)

	reposition_charges()
