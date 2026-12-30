extends RefCounted

var heap: Array = [];

func push(position: Vector2i, cost: int) -> void:
	var entry = {
		"position": position,
		"cost": cost
	}
	
	heap.append(entry);
	
	var index = heap.size() - 1;
	
	while index > 0:
		var parent_index = floori((index - 1) / 2.0);
		
		if heap[parent_index]["cost"] <= heap[index]["cost"]:
			break;
		
		var temp = heap[parent_index];
		heap[parent_index] = heap[index];
		heap[index] = temp;
		
		index = parent_index;

func pop():
	if heap.is_empty():
		return null;
	
	var result = heap[0];
	
	if heap.size() == 1:
		heap.pop_back();
		return result;
	
	heap[0] = heap.pop_back();
	
	var index = 0;
	
	while true:
		var left_child = (2 * index) + 1;
		var right_child = (2 * index) + 2;
		var smallest = index;
		
		if left_child < heap.size():
			if heap[left_child]["cost"] < heap[smallest]["cost"]:
				smallest = left_child;
		
		if right_child < heap.size():
			if heap[right_child]["cost"] < heap[smallest]["cost"]:
				smallest = right_child;
		
		if smallest == index:
			break;
		
		var temp = heap[index];
		heap[index] = heap[smallest];
		heap[smallest] = temp;
		
		index = smallest;
	
	return result;

func is_empty() -> bool:
	return heap.is_empty();
