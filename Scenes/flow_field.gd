extends Node

@export_group("FLOWFIELD PARAMETERS")
@export var range: int = 100;
@export var chunk_size: int = 20;

var cost_field: Array = []
var integration_field: Array = []
var flow_field: Array = []
var start_pos: Vector2 = Vector2.ZERO;
var end_pos: Vector2 = Vector2.ZERO;

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	pass

func initialize_chunks() -> void:
	var x1 = GameManager.player.global_position.x - range;
	var x2 = GameManager.player.global_position.x + range;
	var distance_x = abs(x2 - x1);
	
	var y1 = GameManager.player.global_position.y - range;
	var y2 = GameManager.player.global_position.y + range;
	var distance_y = abs (y2 - y1);
	
	var inf = INT32_MAX;
	for row in range(0, distance_x, chunk_size):
		var row_arr: Array = [];
		for col in range(0, distance_y, chunk_size): 
			row_arr.append(inf);
		flow_field.append(row_arr);
		

func calculate_flow_field(target_pos: Vector3) -> void:
	pass;
