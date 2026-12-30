extends Node3D

func spawn_projectile(
	projectile_scene: PackedScene,
	spawn_position: Vector3,
	direction: Vector3
) -> void:
	var projectile = projectile_scene.instantiate()
	add_child(projectile);
	projectile.launch(spawn_position, direction);
