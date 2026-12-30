
extends Node3D

@export var world_start_position: Vector2
@export var world_end_position: Vector2
@export var chunk_size: int = 1
@export var wall_collision_mask: int = 1
@export var cost_raycast_height: float = 2.0
@export var start_pos_node: Node3D
@export var end_pos_node: Node3D

@export_group("DEBUG VISUALIZATION")
@export var show_debug_visualization: bool = true
@export var debug_height: float = 0.5
@export var arrow_length: float = 0.35
@export var show_grid: bool = true
@export var show_blocked_cells: bool = true

const PriorityQueue = preload("res://Scripts/Data Structure/PriorityQueue.gd")

var field_width: int
var field_height: int

var integration_field: Array = []
var flow_field: Array = []
var visited: Array = []
var cost_field: Array = []

var has_target: bool = false
var current_target_cell: Vector2i

var debug_mesh_instance: MeshInstance3D


func _ready() -> void:
	GameManager.flow_field = self
	
	world_start_position = Vector2(start_pos_node.global_position.x, start_pos_node.global_position.z)
	world_end_position = Vector2(end_pos_node.global_position.x, end_pos_node.global_position.z)
	
	initialize_chunks()

	if field_width <= 0 or field_height <= 0:
		return

	generate_cost_field()

	if is_instance_valid(GameManager.player):
		update_target(GameManager.player.global_position)


# --------------------------------------------------
# INITIALIZATION
# --------------------------------------------------

func initialize_chunks() -> void:
	calculate_field_dimensions()

	integration_field.clear()
	cost_field.clear()
	flow_field.clear()
	visited.clear()

	for x in range(field_width):
		integration_field.append([])
		cost_field.append([])
		flow_field.append([])
		visited.append([])

		for z in range(field_height):
			integration_field[x].append(INF)
			cost_field[x].append(0)
			flow_field[x].append(Vector2.ZERO)
			visited[x].append(false)


# --------------------------------------------------
# COST FIELD GENERATION
# --------------------------------------------------

func generate_cost_field() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(
		chunk_size,
		cost_raycast_height,
		chunk_size
	)

	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.collision_mask = wall_collision_mask
	query.collide_with_areas = true
	query.collide_with_bodies = true

	var space_state = get_world_3d().direct_space_state

	for x in range(field_width):
		for z in range(field_height):

			var cell_position: Vector2 = convert_chunk_to_world(
				Vector2i(x, z)
			)

			query.transform = Transform3D(
				Basis.IDENTITY,
				Vector3(cell_position.x, 1.0, cell_position.y)
			)

			var result = space_state.intersect_shape(query)

			var is_wall := false

			for instance in result:
				var collider = instance["collider"]

				if collider.is_in_group("Wall"):
					is_wall = true
					break

			cost_field[x][z] = INT32_MAX if is_wall else 1


# --------------------------------------------------
# INTEGRATION FIELD GENERATION
# --------------------------------------------------

func generate_integration_field(target_pos: Vector3) -> bool:

	# Reset the integration field and visited array.
	for x in range(field_width):
		for z in range(field_height):
			integration_field[x][z] = INF
			visited[x][z] = false

	# Convert the target position into a grid coordinate.
	var source: Vector2i = convert_world_to_chunk(target_pos)

	# Ensure the target is inside the grid.
	if source.x < 0 or source.x >= field_width:
		return false

	if source.y < 0 or source.y >= field_height:
		return false

	# Ensure the target isn't inside an obstacle.
	if cost_field[source.x][source.y] == INT32_MAX:
		return false

	var pq = PriorityQueue.new()

	integration_field[source.x][source.y] = 0.0
	pq.push(source, 0.0)

	while not pq.is_empty():

		var cell = pq.pop()

		var current_pos: Vector2i = cell["position"]
		var current_cost: float = cell["cost"]

		# Ignore outdated queue entries.
		if current_cost > integration_field[current_pos.x][current_pos.y]:
			continue

		if visited[current_pos.x][current_pos.y]:
			continue

		visited[current_pos.x][current_pos.y] = true

		# Explore all eight neighbouring cells.
		for x in range(-1, 2):
			for z in range(-1, 2):

				if x == 0 and z == 0:
					continue

				var neighbour := Vector2i(
					current_pos.x + x,
					current_pos.y + z
				)

				# Check grid boundaries.
				if neighbour.x < 0 or neighbour.x >= field_width:
					continue

				if neighbour.y < 0 or neighbour.y >= field_height:
					continue

				# Ignore impassable cells.
				var neighbour_cost = cost_field[neighbour.x][neighbour.y]

				if neighbour_cost == INT32_MAX:
					continue

				# Prevent diagonal movement through wall corners.
				if x != 0 and z != 0:

					if cost_field[current_pos.x + x][current_pos.y] == INT32_MAX:
						continue

					if cost_field[current_pos.x][current_pos.y + z] == INT32_MAX:
						continue

				# Calculate movement cost.
				var movement_cost: float = 1.0

				if x != 0 and z != 0:
					movement_cost = sqrt(2.0)

				# Calculate accumulated cost.
				var new_cost: float = current_cost + (
					neighbour_cost * movement_cost
				)

				# Update if a cheaper route is found.
				if new_cost < integration_field[neighbour.x][neighbour.y]:

					integration_field[neighbour.x][neighbour.y] = new_cost

					pq.push(neighbour, new_cost)

	return true


# --------------------------------------------------
# FLOW FIELD GENERATION
# --------------------------------------------------

func generate_flow_field() -> void:

	# Reset all movement directions.
	for x in range(field_width):
		for z in range(field_height):
			flow_field[x][z] = Vector2.ZERO

	# Calculate the direction for every traversable cell.
	for x in range(field_width):
		for z in range(field_height):

			# Ignore impassable cells.
			if cost_field[x][z] == INT32_MAX:
				continue

			# Ignore unreachable cells.
			if integration_field[x][z] == INF:
				continue

			var current_cost: float = integration_field[x][z]
			var best_cost: float = current_cost
			var best_direction: Vector2 = Vector2.ZERO

			# Examine all eight neighbouring cells.
			for offset_x in range(-1, 2):
				for offset_z in range(-1, 2):

					if offset_x == 0 and offset_z == 0:
						continue

					var neighbour := Vector2i(
						x + offset_x,
						z + offset_z
					)

					# Check grid boundaries.
					if neighbour.x < 0 or neighbour.x >= field_width:
						continue

					if neighbour.y < 0 or neighbour.y >= field_height:
						continue

					# Ignore impassable neighbours.
					if cost_field[neighbour.x][neighbour.y] == INT32_MAX:
						continue

					# Prevent diagonal movement through wall corners.
					if offset_x != 0 and offset_z != 0:

						if cost_field[x + offset_x][z] == INT32_MAX:
							continue

						if cost_field[x][z + offset_z] == INT32_MAX:
							continue

					var neighbour_cost: float = integration_field[
						neighbour.x
					][
						neighbour.y
					]

					# Ignore unreachable neighbours.
					if neighbour_cost == INF:
						continue

					# Select the neighbour with the lowest integration cost.
					if neighbour_cost < best_cost:

						best_cost = neighbour_cost

						best_direction = Vector2(
							offset_x,
							offset_z
						).normalized()

			flow_field[x][z] = best_direction


# --------------------------------------------------
# TARGET MANAGEMENT
# --------------------------------------------------

func update_target(target_position: Vector3) -> void:

	var new_target_cell: Vector2i = convert_world_to_chunk(
		target_position
	)

	# Ignore targets outside the grid.
	if new_target_cell.x < 0 or new_target_cell.x >= field_width:
		return

	if new_target_cell.y < 0 or new_target_cell.y >= field_height:
		return

	# Avoid regenerating the fields if the target hasn't changed cells.
	if has_target and new_target_cell == current_target_cell:
		return

	# Generate the integration field for the new target.
	var generation_successful = generate_integration_field(
		target_position
	)

	if not generation_successful:
		return

	# Update the current target only after successful generation.
	current_target_cell = new_target_cell
	has_target = true

	# Generate the movement directions.
	generate_flow_field()

	# Refresh the debug visualization.
	update_debug_visualization(target_position)


# --------------------------------------------------
# GRID DIMENSIONS
# --------------------------------------------------

func calculate_field_dimensions() -> Vector2i:

	if chunk_size <= 0:
		push_error("Chunk size must be greater than zero.")
		return Vector2i.ZERO

	if world_end_position.x <= world_start_position.x:
		push_error("Invalid world width.")
		return Vector2i.ZERO

	if world_end_position.y <= world_start_position.y:
		push_error("Invalid world height.")
		return Vector2i.ZERO

	field_width = ceili(
		(world_end_position.x - world_start_position.x) / chunk_size
	)

	field_height = ceili(
		(world_end_position.y - world_start_position.y) / chunk_size
	)

	return Vector2i(field_width, field_height)


# --------------------------------------------------
# COORDINATE CONVERSION
# --------------------------------------------------

func convert_world_to_chunk(input_pos: Vector3) -> Vector2i:

	var pos_x: int = floori(
		(input_pos.x - world_start_position.x) / chunk_size
	)

	var pos_z: int = floori(
		(input_pos.z - world_start_position.y) / chunk_size
	)

	return Vector2i(pos_x, pos_z)


func convert_chunk_to_world(input_chunk: Vector2i) -> Vector2:

	var pos_x: float = world_start_position.x + (
		input_chunk.x * chunk_size
	) + (chunk_size / 2.0)

	var pos_z: float = world_start_position.y + (
		input_chunk.y * chunk_size
	) + (chunk_size / 2.0)

	return Vector2(pos_x, pos_z)

func get_direction(world_position: Vector3) -> Vector2:
	# Ensure a valid flow field exists
	if not has_target:
		return Vector2.ZERO

	# Convert the enemy's world position into a grid coordinate
	var chunk_position: Vector2i = convert_world_to_chunk(world_position)

	# Ensure the coordinate is within the field
	if chunk_position.x < 0 or chunk_position.x >= field_width:
		return Vector2.ZERO

	if chunk_position.y < 0 or chunk_position.y >= field_height:
		return Vector2.ZERO

	# Return the direction stored in the flow field
	return flow_field[chunk_position.x][chunk_position.y]


# --------------------------------------------------
# DEBUG VISUALIZATION
# --------------------------------------------------

func update_debug_visualization(target_pos: Vector3) -> void:

	if is_instance_valid(debug_mesh_instance):
		debug_mesh_instance.queue_free()
		debug_mesh_instance = null

	if not show_debug_visualization:
		return

	if flow_field.is_empty():
		return

	debug_mesh_instance = MeshInstance3D.new()
	debug_mesh_instance.name = "FlowFieldDebug"
	add_child(debug_mesh_instance)

	var immediate_mesh := ImmediateMesh.new()

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.no_depth_test = true

	immediate_mesh.surface_begin(
		Mesh.PRIMITIVE_LINES,
		material
	)

	# Calculate the actual grid boundaries.
	var grid_end := world_start_position + Vector2(
		field_width * chunk_size,
		field_height * chunk_size
	)

	# --------------------------------------------------
	# GRID VISUALIZATION
	# --------------------------------------------------
	if show_grid:

		for x in range(field_width + 1):

			var world_x = world_start_position.x + (x * chunk_size)

			var from := Vector3(
				world_x,
				debug_height,
				world_start_position.y
			)

			var to := Vector3(
				world_x,
				debug_height,
				grid_end.y
			)

			add_debug_line(
				immediate_mesh,
				from,
				to,
				Color(0.4, 0.4, 0.4)
			)

		for z in range(field_height + 1):

			var world_z = world_start_position.y + (z * chunk_size)

			var from := Vector3(
				world_start_position.x,
				debug_height,
				world_z
			)

			var to := Vector3(
				grid_end.x,
				debug_height,
				world_z
			)

			add_debug_line(
				immediate_mesh,
				from,
				to,
				Color(0.4, 0.4, 0.4)
			)

	# --------------------------------------------------
	# FLOW FIELD VISUALIZATION
	# --------------------------------------------------
	for x in range(field_width):
		for z in range(field_height):

			var cell_position := convert_chunk_to_world(
				Vector2i(x, z)
			)

			var cell_center := Vector3(
				cell_position.x,
				debug_height,
				cell_position.y
			)

			# Display blocked cells.
			if cost_field[x][z] == INT32_MAX:

				if show_blocked_cells:

					var cross_size = chunk_size * 0.2

					add_debug_line(
						immediate_mesh,
						cell_center + Vector3(-cross_size, 0, -cross_size),
						cell_center + Vector3(cross_size, 0, cross_size),
						Color.RED
					)

					add_debug_line(
						immediate_mesh,
						cell_center + Vector3(-cross_size, 0, cross_size),
						cell_center + Vector3(cross_size, 0, -cross_size),
						Color.RED
					)

				continue

			var direction: Vector2 = flow_field[x][z]

			if direction == Vector2.ZERO:
				continue

			var direction_3d := Vector3(
				direction.x,
				0.0,
				direction.y
			)

			var arrow_tip := cell_center + (
				direction_3d * chunk_size * arrow_length
			)

			# Draw the main arrow.
			add_debug_line(
				immediate_mesh,
				cell_center,
				arrow_tip,
				Color.LIME_GREEN
			)

			# Calculate arrowhead directions.
			var perpendicular := Vector3(
				-direction_3d.z,
				0.0,
				direction_3d.x
			)

			var arrowhead_length = chunk_size * 0.12
			var arrowhead_width = chunk_size * 0.08

			var arrow_base = arrow_tip - (
				direction_3d * arrowhead_length
			)

			var left_tip = arrow_base + (
				perpendicular * arrowhead_width
			)

			var right_tip = arrow_base - (
				perpendicular * arrowhead_width
			)

			add_debug_line(
				immediate_mesh,
				arrow_tip,
				left_tip,
				Color.LIME_GREEN
			)

			add_debug_line(
				immediate_mesh,
				arrow_tip,
				right_tip,
				Color.LIME_GREEN
			)

	# --------------------------------------------------
	# TARGET POSITION MARKER
	# --------------------------------------------------
	var target_marker := Vector3(
		target_pos.x,
		debug_height + 0.1,
		target_pos.z
	)

	var marker_size = chunk_size * 0.25

	add_debug_line(
		immediate_mesh,
		target_marker + Vector3(-marker_size, 0, 0),
		target_marker + Vector3(marker_size, 0, 0),
		Color.YELLOW
	)

	add_debug_line(
		immediate_mesh,
		target_marker + Vector3(0, 0, -marker_size),
		target_marker + Vector3(0, 0, marker_size),
		Color.YELLOW
	)

	immediate_mesh.surface_end()

	debug_mesh_instance.mesh = immediate_mesh


func add_debug_line(
	mesh: ImmediateMesh,
	from: Vector3,
	to: Vector3,
	color: Color
) -> void:

	mesh.surface_set_color(color)
	mesh.surface_add_vertex(to_local(from))
	mesh.surface_add_vertex(to_local(to))
