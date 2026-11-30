
extends Node

var flow_field_data: Dictionary = {}

func register_flow_field(
	generated_flow_field: Array,
	generated_start_pos: Vector2,
	generated_chunk_size: int,
	generated_target: Vector3
) -> void:
	flow_field_data = {
		"flow_field": generated_flow_field,
		"start_pos": generated_start_pos,
		"chunk_size": generated_chunk_size,
		"target_position": generated_target
	}
	
	#print("Flow field: ");
	#for row in flow_field_data["flow_field"]:
		#print(row);
	#


func get_enemy_direction(enemy_position: Vector3) -> Vector2:
	if flow_field_data.is_empty():
		return Vector2.ZERO

	var relative_position = Vector2(
		enemy_position.x - flow_field_data["start_pos"].x,
		enemy_position.z - flow_field_data["start_pos"].y
	)
	
	
	var x = floori(relative_position.x / flow_field_data["chunk_size"])
	var y = floori(relative_position.y / flow_field_data["chunk_size"])

	var field: Array = flow_field_data["flow_field"]

	if x < 0 or x >= field.size():
		return Vector2.ZERO

	if y < 0 or y >= field[x].size():
		return Vector2.ZERO
	
	#print("Flow field location: (", x, ", ", y);
	#print("Flow field direction: ", field[x][y]);
	
	print("Enemy position: ", enemy_position);
	print("Start position: ", flow_field_data["start_pos"]);
	print("Relative_position: ", relative_position);
	print("Target position: ", flow_field_data["target_position"]);
	print("Chunk size: ", flow_field_data["chunk_size"]);
	
	return field[x][y]
