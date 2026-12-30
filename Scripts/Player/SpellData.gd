extends RefCounted
class_name SpellData;

var spell_name: String;
var spell_sequence: Array[int];
var spell_function: Callable;
var spell_max_count: int;
var spell_projectile: PackedScene = null;

func _init(name: String, sequence: Array[int], function: Callable, max_count: int, projectile: PackedScene):
	spell_name = name;
	spell_sequence = sequence;
	spell_function = function;
	spell_max_count = max_count;
	spell_projectile = projectile;
