extends CharacterBody3D

@onready var anim:AnimationPlayer = $Visuals/AnimationPlayer;
@onready var agent:NavigationAgent3D = $NavigationAgent3D; 
@onready var hitbox:Area3D = $"HitBox Area";
@onready var detection: ShapeCast3D = $ShapeCast3D;

@export var UPDATE_TIME:float = 0.2;
@export var SPEED:float = 150
@export var SMOOTHING_FACTOR:float = 0.1;

@export_group("Combat Mechanics")
@export var ATTACK_TIME: float = 1;
@export var base_damage: int = 5;


@export_group("Detection Mechanics")
@export var vision_layer: int = 2;
@export var raycast_height: float = 1.2;
@export var detection_fov: int = 100;
@export var detection_distance: float = 5;
@export var vision_detection_coefficient:float = 0.3; 
@export var suspicious_threshold: float = 50.0;
@export var alert_threshold: float = 80.0;
@export var flow_field_update_distance: float = 5.0;

@export_group("FLOW FIELD GENERATION")
@export var chunk_size: int = 1.0;
@export var search_range: int = 200;

var detection_polling_timer: float = UPDATE_TIME;
var detection_meter: float = 0.0;
var last_known_position: Vector3;
var target:CharacterBody3D = null;
var update_timer:float = 0.0;
var vision_ray: RayCast3D;
var is_detecting_player: bool = false;
var is_investigating_player_pos: bool = false;
var current_enemy_state: ENEMY_STATE = ENEMY_STATE.IDLE;
var is_hostile: bool = false;
var is_attacking: bool = false;
var attack_timer: float = 0.0;
var last_flow_field_target = Vector3.ZERO;

enum ENEMY_STATE {
	IDLE,
	ATTACKING,
	RUN
}

func _ready() -> void:
	current_enemy_state = ENEMY_STATE.IDLE;
	
	vision_ray = RayCast3D.new();
	vision_ray.name = "VisionRay";
	
	# Configuring raycast
	vision_ray.enabled = true;
	vision_ray.collision_mask = vision_layer;
	
	add_child(vision_ray);

func _process(_delta: float) -> void:
	manage_animations();
	manage_detection();
	manage_attack();

func _physics_process(delta: float) -> void:
	var direction = FlowFieldManager.get_enemy_direction(global_position);
	
	var movement_direction = Vector3(
		direction.x,
		0.0,
		direction.y
	);

	
	if !is_attacking:
		if movement_direction.length_squared() > 0.0:
			current_enemy_state = ENEMY_STATE.RUN;
		else:
			current_enemy_state = ENEMY_STATE.IDLE;
	
	if not is_on_floor():
		velocity.y += get_gravity().y * delta;
	
	velocity.x = movement_direction.x * SPEED;
	velocity.z = movement_direction.z * SPEED;
	
	#print("Enemy direction: ", FlowFieldManager.get_enemy_direction(global_position));
	
	move_and_slide();

func manage_animations() -> void:
	match current_enemy_state:
		ENEMY_STATE.IDLE:
			anim.play("Enemy/Idle");
		ENEMY_STATE.ATTACKING:
			anim.play("Enemy/Attack");
		ENEMY_STATE.RUN:
			anim.play("Enemy/Run");

func manage_detection() -> void:
	detection_polling_timer -= get_process_delta_time();
	if detection_polling_timer <= 0.0:
		calculate_dot_product();
		detection_polling_timer = UPDATE_TIME;
	
	if is_detecting_player:
		if detection_meter >= suspicious_threshold and detection_meter < alert_threshold:
			#print("Enemy detected suspicious movement...");
			if last_known_position != GameManager.player.position and !is_investigating_player_pos:
				last_known_position = GameManager.player.position;
				is_investigating_player_pos = true;
				if last_flow_field_target.distance_to(GameManager.player.global_position) >= flow_field_update_distance:
					FlowField.search_range = search_range;
					FlowField.chunk_size = chunk_size;
					last_flow_field_target = last_known_position;
					FlowField.create_fields(last_flow_field_target);
		elif detection_meter >= alert_threshold:
			#print("Enemy is alerted!");
			if last_flow_field_target.distance_to(GameManager.player.global_position) >= flow_field_update_distance:
				FlowField.search_range = search_range;
				FlowField.chunk_size = chunk_size;
				last_flow_field_target = GameManager.player.global_position;
				FlowField.create_fields(last_flow_field_target);
		if detection_meter < 100:
			detection_meter += 10 * vision_detection_coefficient * get_process_delta_time();
		elif detection_meter > 100:
			detection_meter = 100;
	else:
		if detection_meter > 0 && detection_meter < alert_threshold:
			detection_meter -= 10 * vision_detection_coefficient * get_process_delta_time();
		elif detection_meter < 0:
			detection_meter = 0;

func manage_attack() -> void:
	if is_hostile:
		attack_timer -= get_process_delta_time();
		if attack_timer < 0 and !is_attacking:
			is_attacking = true;
			current_enemy_state = ENEMY_STATE.ATTACKING;
			GameManager.player.take_damage(base_damage);
			attack_timer = ATTACK_TIME;

func calculate_dot_product() -> void:
	is_detecting_player = false;
	
	var direction_to_player = (GameManager.player.global_position - global_position).normalized();
	var forward = -global_transform.basis.z;
	
	var dot = forward.dot(direction_to_player);
	
	var threshold: float = cos(deg_to_rad(detection_fov/2));
	
	var squared_distance = global_position.distance_squared_to(GameManager.player.global_position);
	if squared_distance < detection_distance * detection_distance:
		if dot >= threshold: 
			if player_vision_raycast_detected():
				is_detecting_player = true;

func player_vision_raycast_detected() -> bool:
	vision_ray.target_position = vision_ray.to_local(
		GameManager.player.global_position + Vector3.UP * raycast_height
	);
	
	vision_ray.force_raycast_update();
	
	if vision_ray.is_colliding():
		return vision_ray.get_collider() == GameManager.player;
	return false;

func _on_hit_box_area_body_entered(body: CharacterBody3D) -> void:
	if body.is_in_group("Player") and target != null:
		var player: CharacterBody3D = body;
		player._in_enemy_range();
		target = null;
		is_attacking = true;
		is_hostile = true;
		current_enemy_state = ENEMY_STATE.ATTACKING;
		# print("Attacking player!");
		player.take_damage(base_damage);

func _on_hit_box_area_body_exited(body: CharacterBody3D) -> void:
	body._not_in_enemy_range();
	is_hostile = false;

func _on_animation_player_animation_finished(anim_name: StringName) -> void:
	if anim_name == "Enemy/Attack":
		is_attacking = false;
