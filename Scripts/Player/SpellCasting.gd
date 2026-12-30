
extends RefCounted

# Initialization variables
var player: CharacterBody3D
var cast_point: Node3D
var pivot: Node3D
var camera: Camera3D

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


func _init(player_reference: CharacterBody3D, player_cast_point: Node3D, player_camera: Camera3D) -> void:
	player = player_reference
	cast_point = player_cast_point
	camera = player_camera

func _process(delta: float) -> void:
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
			player.spell_visuals.clear_charges();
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

	var ray_end: Vector3 = ray_origin + (ray_direction * player.max_cast_distance)

	var query = PhysicsRayQueryParameters3D.new()
	query.from = ray_origin
	query.to = ray_end

	var space_state = player.get_world_3d().direct_space_state
	var result = space_state.intersect_ray(query)

	var target_position = ray_end

	if not result.is_empty():
		target_position = result["position"]

	var direction: Vector3 = (target_position - cast_point.global_position).normalized()

	player.projectile_manager.spawn_projectile(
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
		player.spell_visuals.consume_charge()

	if current_charge_count <= 0:
		print("Ran out of charges.")
		equipped_spell = null


func ice_spike() -> void:
	player.spell_visuals.initialize_charges(current_charge_count)
	print("Ice Spike!")


func fog_of_war() -> void:
	print("Fog of War")


func ice_ruin() -> void:
	print("Ice Ruin")

func dagger() -> void:
	var dagger_item: Node3D = equipped_spell.spell_projectile.instantiate()
	GameManager.player.held_item.add_child(dagger_item)

func levitate() -> void:
	GameManager.player.is_flying = true
	levitation_timer = LEVITATION_TIME
	pass
