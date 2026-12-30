extends CharacterBody3D;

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
@export var min_height_clamp_degrees:float = -90;
@export var max_height_clamp_degrees:float = 90;

@export_group("Spells")
@export var max_cast_distance: float = 100.0;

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
var is_flying: bool = false
var speed:float = 5.0;
var run_speed:float = 7.0;

# Get player visuals
@onready var visuals:Node3D = $Visuals;

# Get camera pivot point
@onready var pivot:Node3D = %Pivot;
@onready var spring_arm: SpringArm3D = $Pivot/SpringArm3D
@onready var camera:Camera3D = %Camera3D;

# Camera variables
var final_spring_arm_position: Vector3 = Vector3.ZERO
var can_swap_shoulder: bool = false

# Get look direction node
@onready var look_dir:Node3D = $LookDirection;

# Gets the default gravity value
var gravity = ProjectSettings.get_setting("physics/3d/default_gravity");

# Get CastPoint for the spell casting script
@onready var cast_point:Node3D = $CastPoint;
@onready var projectile_manager:Node3D = ProjectileManager;
@onready var spell_visuals: Node3D = $Visuals/SpellVisuals;
@onready var held_item: Node3D = $Visuals/Skeleton3D/BoneAttachment3D/HeldItem;

# Player properties
var health: int = 100;

# Spell Management
var input_buffer_queue: Array = []

var spell_dictionary: Array[SpellData] = [
	SpellData.new("Ice Spike", [1, 4, 2], ice_spike, 5, preload("res://Prefabs/Projectile.tscn")),
	SpellData.new("Fog of War", [1, 1, 4, 2], fog_of_war, 1, preload("res://Prefabs/Projectile.tscn")),
	SpellData.new("Ice Ruin", [1, 2, 4, 3, 2, 1], ice_ruin, 1, preload("res://Prefabs/Projectile.tscn")),
	SpellData.new("Dagger", [1, 4, 3, 2, 1, 4, 1], dagger, 1, preload("res://Prefabs/Dagger.tscn")),
	SpellData.new("Levitate", [2, 1, 4, 3, 2], levitate, 1, null)
]

var spell_inputs: Dictionary = {
	"Cast1": 1,
	"Cast2": 2,
	"Cast3": 3,
	"Cast4": 4
}

# Timers
var update_time: float = 2.0
const UPDATE_TIME: float = 2.0

var cast_time: float = 5.0
const CAST_TIME: float = 5.0

# Spell Casting
var current_charge_count: int = 0
var equipped_spell: SpellData
var wall_collision_layer: int = 1
var enemy_collision_layer: int = 3

# Levitation stuff
var levitation_timer: float = 0.0
const LEVITATION_TIME: float = 5.0
func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED;
	anim_tree.active = true;
	playback.travel("Movement");
	
	GameManager.player = self;
	
	final_spring_arm_position = spring_arm.position
	
func _input(event):
	handle_input(event);
	if event is InputEventMouseMotion:
		rotate_y(deg_to_rad(event.relative.x * mouse_sensitivity_horizontal) * -1);
		if not is_moving:
			visuals.rotate_y(deg_to_rad(event.relative.x) * mouse_sensitivity_horizontal);
		pivot.rotate_x(deg_to_rad(event.relative.y) * mouse_sensitivity_vertical);
		pivot.rotation.x = clampf(pivot.rotation.x, deg_to_rad(min_height_clamp_degrees), deg_to_rad(max_height_clamp_degrees));
	if event is InputEventMouseButton:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED;
		


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE;
	if Input.is_action_pressed("zoom"):
		is_zooming = true;
		camera.fov = lerp(camera.fov, zoom_fov, anim_smooth);
	else:
		is_zooming = false;

	if Input.is_action_just_pressed("swap_shoulder"):
		spring_arm.position = final_spring_arm_position;
		final_spring_arm_position = spring_arm.position
		final_spring_arm_position *= -1

	if abs(spring_arm.position.x - final_spring_arm_position.x) > 0.001:
		spring_arm.position.x = lerp(spring_arm.position.x, final_spring_arm_position.x, anim_smooth)
	else:
		spring_arm.position.x = final_spring_arm_position.x

	process(delta);




func _physics_process(delta: float) -> void:
	anim.speed_scale = 1;

	#Add gravity 
	if not is_on_floor():
		if is_flying:
			if !is_jumping:
				velocity.y = 0;
		else:
			velocity.y -= gravity * delta;
	else:
		if is_jumping:
			anim_tree.set("parameters/conditions/jumping", false);
			is_jumping = false;
			playback.travel("Movement");
	
	
	if Input.is_action_just_pressed("jump") and (is_on_floor() or is_flying):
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
		# min_height_clamp_degrees = -3;
		# max_height_clamp_degrees = 30;
	else:
		if !is_zooming:
			camera.fov = lerp(camera.fov, walk_fov, anim_smooth);
		# min_height_clamp_degrees = -15;
		# max_height_clamp_degrees = 15;
	move_and_slide();


func _on_animation_tree_animation_finished(anim_name: StringName) -> void:
	if anim_name == "Player/Running_Slide":
		anim_tree.set("parameters/conditions/sliding", false);
		playback.travel("Movement");
		camera.fov = lerp(camera.fov, run_fov, anim_smooth);
		velocity.z = lerpf(velocity.z, run_speed, anim_smooth);
		is_sliding = false;
	if anim_name == "Player/Jump":
		anim_tree.set("parameters/conditions/jumping", false);
		playback.travel("Movement");
		is_jumping = false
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


func process(delta: float) -> void:
	if input_buffer_queue.size() > 0:
		update_time -= delta

		if update_time <= 0:
			reset_update_timer()
			input_buffer_queue.clear()
			print("Spell input has fizzled due to time expiration!")

	levitation_timer -= delta
	if levitation_timer <= 0:
		GameManager.player.is_flying = false

	if equipped_spell != null:
		cast_time -= delta

		if cast_time <= 0:
			print(equipped_spell.spell_name, " has expired!")
			equipped_spell = null
			current_charge_count = 0
			spell_visuals.clear_charges();
			reset_spell_timer()


func handle_input(event: InputEvent) -> void:
	for action in spell_inputs:
		if event.is_action_pressed(action) and not event.is_echo():
			var spell_input = spell_inputs[action]
			input_buffer_queue.append(spell_input)

			print("Spell input received: ", spell_input)
			print("Current spell input buffer: ", input_buffer_queue)

			check_spell()
			reset_update_timer()
			return

	if event.is_action_pressed("shoot") and not event.is_echo() and equipped_spell != null:
		launch_spell()


func check_spell() -> void:
	var valid_prefix = false

	for spell in spell_dictionary:
		if input_buffer_queue == spell.spell_sequence:
			input_buffer_queue.clear()

			print("Casting: ", spell.spell_name)

			equipped_spell = spell
			current_charge_count = spell.spell_max_count
			cast_time = CAST_TIME

			spell.spell_function.call()
			return

		var spell_slice = spell.spell_sequence.slice(0, input_buffer_queue.size())

		if spell_slice == input_buffer_queue:
			valid_prefix = true

	if not valid_prefix:
		input_buffer_queue.clear()
		print("The spell doesn't exist!")


func reset_update_timer() -> void:
	update_time = UPDATE_TIME


func reset_spell_timer() -> void:
	cast_time = CAST_TIME


# Fires the equipped spell
func launch_spell() -> void:
	if equipped_spell == null:
		return

	if current_charge_count <= 0:
		return

	var viewport_size: Vector2 = camera.get_viewport().get_visible_rect().size
	var viewport_center: Vector2 = viewport_size / 2.0

	var ray_origin: Vector3 = camera.project_ray_origin(viewport_center)
	var ray_direction: Vector3 = camera.project_ray_normal(viewport_center)

	var ray_end: Vector3 = ray_origin + (ray_direction * max_cast_distance)

	var query = PhysicsRayQueryParameters3D.new()
	query.from = ray_origin
	query.to = ray_end

	var space_state = get_world_3d().direct_space_state
	var result = space_state.intersect_ray(query)

	var target_position = ray_end

	if not result.is_empty():
		target_position = result["position"]

	var direction: Vector3 = (target_position - cast_point.global_position).normalized()

	projectile_manager.spawn_projectile(
		equipped_spell.spell_projectile,
		cast_point.global_position,
		direction
	)

	# Consume one charge.
	current_charge_count -= 1

	print(
		"Fired 1 charge of ",
		equipped_spell.spell_name,
		". Charges left: ",
		current_charge_count
	)

	# Update the visual formation.
	if equipped_spell.spell_name == "Ice Spike":
		spell_visuals.consume_charge()

	if current_charge_count <= 0:
		print("Ran out of charges.")
		equipped_spell = null


func ice_spike() -> void:
	spell_visuals.initialize_charges(current_charge_count)
	print("Ice Spike!")


func fog_of_war() -> void:
	print("Fog of War")


func ice_ruin() -> void:
	print("Ice Ruin")

func dagger() -> void:
	var dagger_item: Node3D = equipped_spell.spell_projectile.instantiate()
	GameManager.player.held_item.add_child(dagger_item)

func levitate() -> void:
	is_flying = true
	levitation_timer = LEVITATION_TIME
	pass
