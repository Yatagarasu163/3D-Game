extends Node

func get_enemy_direction(enemy_position: Vector3) -> Vector2:
	if FlowField.flow_field.is_empty():
		FlowField.create_fields(GameManager.player.global_position);
	
	#if not is_position_in_flow_field(enemy_position):
		#return Vector2.ZERO;
	
	var relative_position = Vector2(
		enemy_position.x - FlowField.start_pos.x,
		enemy_position.z - FlowField.start_pos.y
	)

	var x = floori(relative_position.x / FlowField.chunk_size);
	var y = floori(relative_position.y / FlowField.chunk_size);

	var field: Array = FlowField.flow_field;

	if x < 0 or x >= field.size():
		return Vector2.ZERO

	if y < 0 or y >= field[x].size():
		return Vector2.ZERO
	
	return field[x][y]

func is_position_in_flow_field(enemy_position: Vector3) -> bool:
	var end_pos = Vector2(FlowField.start_pos.x * FlowField.flow_field[0].size() * FlowField.chunk_size, FlowField.start_pos.y * FlowField.flow_field.size() * FlowField.chunk_size);
	var enemy_pos_v2 = Vector2(enemy_position.x, enemy_position.y);
	if enemy_pos_v2 >= FlowField.start_pos and enemy_pos_v2 <= end_pos:
		#print("FlowField Manager: Enemy is in flow_field");
		return true;
	return false;
