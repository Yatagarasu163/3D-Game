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
	
func set_target(pos = target.position):
	agent.set_target_position(pos);
	if !is_attacking:
		current_enemy_state = ENEMY_STATE.RUN;
	
func move_to_agent(delta:float, speed: float = SPEED):
	update_timer -= delta;
	if update_timer <= 0.0:
		update_timer = UPDATE_TIME;
		if target: 
			set_target(target.position);
	if not is_on_floor():
		velocity += get_gravity() * delta;
		move_and_slide();
		return;
	if agent.is_navigation_finished():
		current_enemy_state = ENEMY_STATE.IDLE;
		return;
		
	var next_pos = agent.get_next_path_position();
	var dir = (next_pos - global_position).normalized();
	dir.y = 0;
	
	var current_facing = -global_transform.basis.z;
	var new_dir = current_facing.slerp(dir, SMOOTHING_FACTOR).normalized();
	look_at(global_position + new_dir, Vector3.UP);
	
	velocity = velocity.lerp(dir * speed * delta, SMOOTHING_FACTOR);
	if !is_attacking: 
		move_and_slide();

func _process(_delta: float) -> void:
	manage_animations();
	manage_detection();
	manage_attack();

		
func _physics_process(delta: float) -> void:
	move_to_agent(delta);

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
			# print("Enemy detected suspicious movement...");
			if last_known_position != GameManager.player.position and !is_investigating_player_pos:
				last_known_position = GameManager.player.position;
				set_target(last_known_position);
				is_investigating_player_pos = true;
		elif detection_meter >= alert_threshold:
			target = GameManager.player;
		if detection_meter < 100:
			detection_meter += 10 * vision_detection_coefficient * get_process_delta_time();
		elif detection_meter > 100:
			detection_meter = 100;
	else:
		if detection_meter > 0 && detection_meter < alert_threshold:
			detection_meter -= 10 * vision_detection_coefficient * get_process_delta_time();
		elif detection_meter < 0:
			detection_meter = 0;
	
	# print("Is player detected: ", is_detecting_player);

func manage_attack() -> void:
	if is_hostile:
		attack_timer -= get_process_delta_time();
		if attack_timer < 0 and !is_attacking:
			is_attacking = true;
			current_enemy_state = ENEMY_STATE.ATTACKING;
			# print("Attacking player!");
			GameManager.player.take_damage(base_damage);
			attack_timer = ATTACK_TIME;

func calculate_dot_product() -> void:
	var direction_to_player = (GameManager.player.global_position - global_position).normalized();
	var forward = -global_transform.basis.z;
	
	var dot = forward.dot(direction_to_player);
	
	var threshold: float = cos(deg_to_rad(detection_fov/2));
	
	var squared_distance = global_position.distance_squared_to(GameManager.player.global_position);
	if squared_distance < detection_distance * detection_distance:
		if dot >= threshold: 
			if player_vision_raycast_detected():
				is_detecting_player = true;
	else:
		is_detecting_player = false;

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
