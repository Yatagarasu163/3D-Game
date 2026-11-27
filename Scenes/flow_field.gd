extends Node3D

@export_group("FLOWFIELD PARAMETERS")
@export var search_range: int = 200;
@export var chunk_size: int = 50;
@export var cost_raycast_height: float = 2.0;
@export var wall_collision_mask: int = 1;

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

func _physics_process(delta: float) -> void:
	if !initialized:
		initialized = true;
		BFS(GameManager.player.global_position);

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

func BFS(target_pos: Vector3) -> void:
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
	integration_field[target_row][target_col] = 0;
	q.append(target_cell);
	visited[target_cell.x][target_cell.y] = true;
	while q.size() > 0:
		# Gets the next cell in queue
		var cell = q.pop_front();
		
		# Creates a dummy neighbour cell and checks if it hits the boundaries. If it does, sets the value to the cell's coordinates. 
		# If the dummy neighbour cell's coordinates are in the visited matrix, dont add it to the queue, else, add it.
		for x in range(-1, 2):
			for y in range(-1, 2):
				var neighbour_cell: Vector2i = cell;
				neighbour_cell.x += x;
				neighbour_cell.y += y;
				if neighbour_cell.x < 0 or neighbour_cell.x >= integration_field.size():
					continue;
				if neighbour_cell.y < 0 or neighbour_cell.y >= integration_field[0].size():
					continue
				if !visited[neighbour_cell.x][neighbour_cell.y] and cost_field[neighbour_cell.x][neighbour_cell.y] < INT32_MAX:
					q.append(neighbour_cell);
					visited[neighbour_cell.x][neighbour_cell.y] = true;
					var current_cost = integration_field[cell.x][cell.y];
					integration_field[neighbour_cell.x][neighbour_cell.y] = current_cost + 1 + cost_field[neighbour_cell.x][neighbour_cell.y];
	
	print("Integration Field:");
	for row in integration_field:
		print(row);
	print("Start coordinates: ", start_pos.x, ", ", start_pos.y);
	print("End coordinates: ", end_pos.x, ", ", end_pos.y);
	
	print("Cost Field: ");
	for row in cost_field:
		print(row);

func generate_cost_field() -> void:
	# Loop through each coordinate in the field
	for x in range(0, cost_field.size()):
		for y in range(0, cost_field[0].size()):
			# Convert the array into the world's position
			var x_pos = start_pos.x + (x * chunk_size) + (chunk_size / 2);
			var y_pos = start_pos.y + (y * chunk_size) + (chunk_size / 2);
			# Create a raycast object above the coordinate
			var capsule = CapsuleShape3D.new();
			capsule.radius = 2.5;
			capsule.height = 2.0;
			
			var query = PhysicsShapeQueryParameters3D.new();
			query.shape = capsule;
			query.transform = Transform3D(
				Basis.IDENTITY,
				Vector3(x_pos, 1.0, y_pos)
			);
			query.collision_mask = wall_collision_mask;
			query.collide_with_bodies = true;
			query.collide_with_areas = true;
			var space_state = get_world_3d().direct_space_state;
			var result = space_state.intersect_shape(query);
			
			print("Objects detected: ", result.size());
			
			for hit in result:
				print("Detected: ", hit["collider"].name);
			
			if not result.is_empty():
				cost_field[x][y] = INT32_MAX;
			else:
				cost_field[x][y] = 1;
