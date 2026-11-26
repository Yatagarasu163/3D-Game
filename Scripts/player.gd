extends CharacterBody3D;

@export_group("Movement")
@export var base_speed:float = 5.0;
@export var base_run_speed:float = 7.0;
@export var movement_penalty:float = 50;
@export var jump_velocity:float = 4.5;
@export var slide_velocity:float = 2.0;
@export var anim_smooth:float = 0.5;

@export_group("Camera Settings")
@export var mouse_sensitivity_horizontal:float = 0.25;
@export var mouse_sensitivity_vertical:float = 0.25;
@export var walk_fov:float = 60;
@export var run_fov:float = 75;
@export var zoom_fov:float = 40;
@export var slide_fov:float = 45;
@export var crouch_fov:float = 50;
@export var min_height_clamp_degrees:float = -15;
@export var max_height_clamp_degrees:float = 15;

# Get animation player
@onready var anim:AnimationPlayer = $Visuals/AnimationPlayer;
@onready var anim_tree:AnimationTree = $AnimationTree;
var anim_dir: Vector2
@onready var playback = anim_tree.get("parameters/playback");

# Check if player is moving
var is_moving:bool = false;
var is_jumping:bool = false;
var is_zooming:bool = false;
var is_sliding:bool = false;
var is_crouching:bool = false;
var is_movement_impaired:bool = false;
var speed:float = 5.0;
var run_speed:float = 7.0;

# Get player visuals
@onready var visuals:Node3D = $Visuals;

# Get camera pivot point
@onready var pivot:Node3D = %Pivot;
@onready var camera:Camera3D = %Camera3D;

# Get look direction node
@onready var look_dir:Node3D = $LookDirection;

# Gets the default gravity value
var gravity = ProjectSettings.get_setting("physics/3d/default_gravity");


# Player properties
var health: int = 100;

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED;
	anim_tree.active = true;
	playback.travel("Movement");
	
	GameManager.player = self;
	
func _input(event):
	if event is InputEventMouseMotion:
		rotate_y(deg_to_rad(event.relative.x * mouse_sensitivity_horizontal) * -1);
		if not is_moving:
			visuals.rotate_y(deg_to_rad(event.relative.x * mouse_sensitivity_horizontal));
		pivot.rotate_x(deg_to_rad(event.relative.y * mouse_sensitivity_vertical));
		pivot.rotation.x = clampf(pivot.rotation.x, deg_to_rad(min_height_clamp_degrees), deg_to_rad(max_height_clamp_degrees));
	if event is InputEventMouseButton:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED;
		


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE;
	if Input.is_action_pressed("zoom"):
		is_zooming = true;
		camera.fov = lerp(camera.fov, zoom_fov, anim_smooth);
	else:
		is_zooming = false;


func _physics_process(delta: float) -> void:
	anim.speed_scale = 1;

	#Add gravity 
	if not is_on_floor():
		velocity.y -= gravity * delta;
	else:
		if is_jumping:
			anim_tree.set("parameters/conditions/jumping", false);
			is_jumping = false;
			playback.travel("Movement");
	
	
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity;
		is_jumping = true;
		anim_tree.set("parameters/conditions/jumping", true);
		playback.travel("Jump");
	
	if Input.is_action_just_pressed("crouch"):
		is_crouching = !is_crouching;
		anim_tree.set("parameters/conditions/crouching", is_crouching);
		if is_crouching:
			if playback.get_current_node() != "Crouch":
				playback.travel("Crouch");
		else:
			if playback.get_current_node() != "Movement":
				playback.travel("Movement");
			
		
	# Get input direction and handle movement
	var move_dir:Vector2 = Input.get_vector("move_right", "move_left", "move_back", "move_front");
	var forward: Vector3 = pivot.global_transform.basis.z;
	var right: Vector3 = pivot.global_transform.basis.x;
	forward = forward.normalized();
	right = right.normalized();
	
	var direction: Vector3 = (right * move_dir.x + forward * move_dir.y).normalized()
	if direction:
		is_moving = true;
		
		var facing_direction: Vector3 = visuals.global_transform.basis.z
		facing_direction.y = 0
		facing_direction = facing_direction.normalized()
		look_dir.global_position = global_position + facing_direction * 5.0
		

		
		if Input.is_action_pressed("run"):
			
			look_dir.position = visuals.position + Vector3(move_dir.x, visuals.position.y, move_dir.y) * 3;
			var forward_vector = visuals.position - Vector3.FORWARD;
			var target_angle = forward_vector.signed_angle_to(look_dir.position, Vector3.UP);
			visuals.rotation.y = lerp_angle(visuals.rotation.y, target_angle, anim_smooth);

			is_crouching = false;

			if playback.get_current_node() != "Movement":
				playback.travel("Movement");
				
			if Input.is_action_just_pressed("crouch") && \
			playback.get_current_node() == "Movement":
				is_sliding = true;
				anim_tree.set("parameters/conditions/sliding", true);
				playback.travel("Slide");
			
			if is_sliding:
				velocity.z = lerpf(velocity.z, 0, anim_smooth);
				camera.fov = lerp(camera.fov, slide_fov, anim_smooth);
			
			#print("Camera FOV: ", camera.fov)
			if !is_sliding:
				anim_dir = lerp(anim_dir, Vector2(0, 2), anim_smooth);
				anim_tree.set("parameters/Movement/blend_position", anim_dir);
				anim_tree.set("parameters/Crouch/blend_position", anim_dir);
				
			
			if !is_zooming && !is_sliding:
				camera.fov = lerp(camera.fov, run_fov, anim_smooth);
			
			velocity.x = direction.x * run_speed;
			velocity.z = direction.z * run_speed;
		else:
			anim_dir = lerp(anim_dir, move_dir, anim_smooth);
			anim_tree.set("parameters/Movement/blend_position", anim_dir);
			anim_tree.set("parameters/Crouch/blend_position", anim_dir);
			visuals.rotation.y = lerp_angle(visuals.rotation.y, 0, anim_smooth);
			
			if !is_zooming && !is_sliding:
				camera.fov = lerp(camera.fov, walk_fov, anim_smooth);
			
			velocity.x = direction.x * speed;
			velocity.z = direction.z * speed;
	
	else:
		is_moving = false;
		forward.y = 0;
		var local_direction: Vector3 = look_dir.global_transform.basis.inverse() * forward;
		look_dir.position = local_direction * 5;
		anim_dir = lerp(anim_dir, Vector2.ZERO, anim_smooth);
		anim_tree.set("parameters/Movement/blend_position", anim_dir);
		anim_tree.set("parameters/Crouch/blend_position", anim_dir);
		
		if !is_zooming && !is_sliding:
			camera.fov = lerp(camera.fov, walk_fov, anim_smooth);
		
		velocity.x = move_toward(velocity.x, 0, speed);
		velocity.z = move_toward(velocity.z, 0, speed);
	
	if is_crouching:
		if !is_zooming:
			camera.fov = lerp(camera.fov, crouch_fov, anim_smooth);
		min_height_clamp_degrees = -3;
		max_height_clamp_degrees = 30;
	else:
		if !is_zooming:
			camera.fov = lerp(camera.fov, walk_fov, anim_smooth);
		min_height_clamp_degrees = -15;
		max_height_clamp_degrees = 15;
	move_and_slide();


func _on_animation_tree_animation_finished(anim_name: StringName) -> void:
	if anim_name == "Player/Running_Slide":
		anim_tree.set("parameters/conditions/sliding", false);
		playback.travel("Movement");
		camera.fov = lerp(camera.fov, run_fov, anim_smooth);
		velocity.z = lerpf(velocity.z, run_speed, anim_smooth);
		is_sliding = false;
	pass

func _in_enemy_range():
	if not is_movement_impaired:
		speed = (speed/movement_penalty);
		run_speed = (run_speed/movement_penalty);
	is_movement_impaired = true;

func _not_in_enemy_range():
	is_movement_impaired = false;
	speed = base_speed;
	run_speed = base_run_speed;
	
func take_damage(damage: int):
	health -= damage;
	print("Player health: ", health);
