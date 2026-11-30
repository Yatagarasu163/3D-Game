extends Node3D

@export_group("FLOWFIELD PARAMETERS")
@export var search_range: int = 100;
@export var chunk_size: int = 1;
@export var cost_raycast_height: float = 2.0;
@export var wall_collision_mask: int = 1;

@export_group("DEBUG VISUALIZATION")
@export var show_debug_visualization: bool = true;
@export var debug_height: float = 0.5;
@export var arrow_length: float = 0.35;
@export var show_grid: bool = true;
@export var show_blocked_cells: bool = true;

var debug_mesh_instance: MeshInstance3D;

# Store traversal cost of each cell
var cost_field: Array = []
# Store accumulated cost of reaching destination
var integration_field: Array = []
# Store direction an agent should travel
var flow_field: Array = []
var start_pos: Vector2 = Vector2.ZERO;
var end_pos: Vector2 = Vector2.ZERO;
var q: Array = [];
var visited: Array = [];

var initialized = false;
const PriorityQueue = preload("res://Scripts/PriorityQueue.gd");

#func _physics_process(delta: float) -> void:
	#if !initialized:
		#initialized = true;
		#create_fields(GameManager.player.global_position);

func initialize_chunks(target_pos: Vector3) -> void:
	
	# Calculates the x and y distance of the range around the target position, either the player or the last known position (Results in a rectangle area).
	var chunk_count = ceili((2 * search_range) / chunk_size);
	
	if chunk_count % 2 == 0: 
		chunk_count += 1
	
	var half_grid_size: float = (chunk_count * chunk_size) / 2.0;
	
	var x1 = target_pos.x - half_grid_size;
	var x2 = target_pos.x + search_range;
	var distance_x = abs(x2 - x1);
	
	var y1 = target_pos.z - half_grid_size;
	var y2 = target_pos.z + search_range;
	var distance_y = abs (y2 - y1);

	# Saves the start and end position of the actual coordinates of the integration field
	start_pos = Vector2(x1, y1);
	end_pos = start_pos + Vector2(chunk_count * chunk_size, chunk_count * chunk_size);
	
	# Initializes the array with infinity range as the cost to the target is not yet known 
	integration_field = [];
	q = [];
	visited = [];
	cost_field = [];
	flow_field = [];
	var inf = INT32_MAX;
	for row in range(chunk_count):
		var row_arr: Array = [];
		var visited_row_arr: Array = [];
		var cost_row_arr: Array = []
		for col in range(chunk_count): 
			row_arr.append(inf);
			visited_row_arr.append(false);
			cost_row_arr.append(0);
		integration_field.append(row_arr);
		visited.append(visited_row_arr);
		cost_field.append(cost_row_arr);

func create_fields(target_pos: Vector3) -> void:
	# Creates the initial integration field around the player
	initialize_chunks(target_pos);
	generate_cost_field();
	
	# -------------------------------------------------------------
	# Convert target's position to a chunk in the integration field array
	# -------------------------------------------------------------
	# Gets the target's location relative to the integration field's start point
	var target_relative_location: Vector2 = Vector2(target_pos.x, target_pos.z) - start_pos;
	var target_row = floori(target_relative_location.x/chunk_size);
	var target_col = floori(target_relative_location.y/chunk_size);
	var target_cell = Vector2i(target_row, target_col);
	dijkstra(integration_field, target_cell);
	generate_flow_field();
	FlowFieldManager.register_flow_field(flow_field, start_pos, chunk_size, target_pos);
	
	update_debug_visualization(target_pos);


func update_debug_visualization(target_pos: Vector3) -> void:
	
	if is_instance_valid(debug_mesh_instance):
		debug_mesh_instance.queue_free();
		debug_mesh_instance = null
	
	if not show_debug_visualization:
		return
	
	debug_mesh_instance = MeshInstance3D.new();
	debug_mesh_instance.name = "FlowFieldDebug";
	add_child(debug_mesh_instance);
	
	var immediate_mesh = ImmediateMesh.new()

	# Create a material that supports vertex colours.
	var material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.no_depth_test = true

	immediate_mesh.surface_begin(
		Mesh.PRIMITIVE_LINES,
		material
	)

	# --------------------------------------------------
	# GRID VISUALIZATION
	# --------------------------------------------------
	if show_grid:
		for x in range(flow_field.size() + 1):
			var world_x = start_pos.x + (x * chunk_size)

			var from = Vector3(
				world_x,
				debug_height,
				start_pos.y
			)

			var to = Vector3(
				world_x,
				debug_height,
				end_pos.y
			)

			add_debug_line(immediate_mesh, from, to, Color(0.4, 0.4, 0.4))

		for y in range(flow_field[0].size() + 1):
			var world_z = start_pos.y + (y * chunk_size)

			var from = Vector3(
				start_pos.x,
				debug_height,
				world_z
			)

			var to = Vector3(
				end_pos.x,
				debug_height,
				world_z
			)

			add_debug_line(immediate_mesh, from, to, Color(0.4, 0.4, 0.4))

	# --------------------------------------------------
	# FLOW FIELD VISUALIZATION
	# --------------------------------------------------
	for x in range(flow_field.size()):
		for y in range(flow_field[x].size()):

			var cell_center = Vector3(
				start_pos.x + (x * chunk_size) + (chunk_size / 2.0),
				debug_height,
				start_pos.y + (y * chunk_size) + (chunk_size / 2.0)
			)

			# Display blocked cells as red crosses.
			if cost_field[x][y] == INT32_MAX:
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

			var direction: Vector2 = flow_field[x][y]

			# The target cell has no movement direction.
			if direction == Vector2.ZERO:
				continue

			# Convert the 2D flow direction into a 3D direction.
			var direction_3d = Vector3(
				direction.x,
				0.0,
				direction.y
			)

			var arrow_tip = cell_center + (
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
			var perpendicular = Vector3(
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
	var target_marker = Vector3(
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


func dijkstra(adjacency_matrix:Array, source:Vector2i) -> Array: 
	var pq = PriorityQueue.new();
	var inf:int = INT32_MAX;
	
	for x in range(adjacency_matrix.size()):
		for y in range(adjacency_matrix[x].size()):
			adjacency_matrix[x][y] = inf;
	
	adjacency_matrix[source.x][source.y] = 0;
	pq.push(source, 0);
	
	while !pq.is_empty():
		var cell = pq.pop();
		
		for x in range(-1, 2):
			for y in range(-1, 2):
				var neighbour_cell: Vector2i = cell["position"];
				var movement_cost = 1.0;
				neighbour_cell.x += x;
				neighbour_cell.y += y;
				if neighbour_cell.x < 0 or neighbour_cell.x >= adjacency_matrix.size():
					continue;
				if neighbour_cell.y < 0 or neighbour_cell.y >= adjacency_matrix[0].size():
					continue
				if cost_field[neighbour_cell.x][neighbour_cell.y] == inf:
					continue;
				if x == 0 and y == 0:
					continue;
				if x != 0 and y != 0: 
					movement_cost = sqrt(2.0);
				if cell["cost"] + (cost_field[neighbour_cell.x][neighbour_cell.y] \
				* movement_cost) < adjacency_matrix[neighbour_cell.x][neighbour_cell.y]:
					var best_cost = cell["cost"] + \
					(cost_field[neighbour_cell.x][neighbour_cell.y] * movement_cost);
					adjacency_matrix[neighbour_cell.x][neighbour_cell.y] = best_cost;
					pq.push(neighbour_cell, best_cost);
	
	#var reachable_cells = 0
	#var unreachable_cell = 0
	#
	#for x in range(adjacency_matrix.size()):
		#for y in range(adjacency_matrix[x].size()):
			#if adjacency_matrix[x][y] == INT32_MAX:
				#unreachable_cell += 1;
			#else: 
				#reachable_cells += 1;
	#print("Integration Field: ");
	#for row in integration_field:
		#print(row);
	return adjacency_matrix;
	pass

func generate_cost_field() -> void:
	for x in range(cost_field.size()):
		for y in range(cost_field[x].size()):

			var x_pos = start_pos.x + (x * chunk_size) + (chunk_size / 2.0)
			var y_pos = start_pos.y + (y * chunk_size) + (chunk_size / 2.0)

			var box = BoxShape3D.new()
			box.size = Vector3(chunk_size / 2.0, cost_raycast_height, chunk_size / 2.0)

			var query = PhysicsShapeQueryParameters3D.new()
			query.shape = box
			query.transform = Transform3D(
				Basis.IDENTITY,
				Vector3(x_pos, 1.0, y_pos)
			)
			query.collision_mask = wall_collision_mask
			query.collide_with_areas = true
			query.collide_with_bodies = true

			var space_state = get_world_3d().direct_space_state
			var result = space_state.intersect_shape(query)

			var is_wall = false

			for instance in result:
				var collider = instance["collider"]

				if collider.is_in_group("Wall"):
					is_wall = true
					break

			if is_wall:
				cost_field[x][y] = INT32_MAX
			else:
				cost_field[x][y] = 1

				
func generate_flow_field() -> void:
	flow_field.clear();
	for x in range(integration_field.size()):
		var arr = [];
		for y in range(integration_field[x].size()):
			arr.append(Vector2.ZERO);
		flow_field.append(arr);
	
	for x in range(0, flow_field.size()):
		for y in range(0, flow_field[x].size()):
			var current_cost = integration_field[x][y];
			var best_cost_neighbour: Vector2i = Vector2i(x, y);
			
			if current_cost == INT32_MAX:
				continue;
			
			if current_cost == 0:
				continue;
			for x_offset in range(-1, 2):
				for y_offset in range(-1, 2):
					var neighbour_coord = Vector2i(x + x_offset, y + y_offset);
					if neighbour_coord.x < 0 or neighbour_coord.x >= integration_field.size():
						continue;
					if neighbour_coord.y < 0 or neighbour_coord.y >= integration_field[0].size():
						continue
					if cost_field[neighbour_coord.x][neighbour_coord.y] == INT32_MAX:
						continue;
					if integration_field[neighbour_coord.x][neighbour_coord.y] < current_cost:
						current_cost = integration_field[neighbour_coord.x][neighbour_coord.y];
						best_cost_neighbour = neighbour_coord;
			
			var direction: Vector2 = Vector2(
				best_cost_neighbour.x - x,
				best_cost_neighbour.y - y
			).normalized();
			
			flow_field[x][y] = direction;
			
	#print("Flow Field: ")
	#for row in flow_field:
		#print(row);
