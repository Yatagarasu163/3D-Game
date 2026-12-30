extends Area3D

@export_group("PROJECTILE PROPERTIES")
@export var projectile_speed: float = 20.0;
@export var damage: float = 10.0;
@export var max_projectile_lifetime: float = 5.0;

var projectile_direction: Vector3 = Vector3.ZERO;
var elapsed_lifetime: float = 0.0;

func _ready() -> void: 
	body_entered.connect(on_hit);

func _physics_process(delta: float) -> void:
	global_position += projectile_direction * projectile_speed * delta;
	elapsed_lifetime += delta;
	if elapsed_lifetime >= max_projectile_lifetime: 
		queue_free();

func launch(spawn_position: Vector3, direction: Vector3) -> void:
	global_position = spawn_position;
	projectile_direction = direction.normalized();
	look_at(projectile_direction, Vector3.UP);

func on_hit(body: Node3D) -> void: 
	if body.is_in_group("Enemy"):
		#body.take_damage(damage);
		queue_free();
	if body.is_in_group("Wall"):
		queue_free();
