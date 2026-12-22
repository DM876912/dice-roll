extends Node
## Screenshots the arena with its new felt-and-gold look.
##
##   LIBGL_ALWAYS_SOFTWARE=1 godot --display-driver x11 \
##     --rendering-driver opengl3 res://tools/shot_arena.tscn
##
## It writes to /tmp/arena_shots/ (the other screenshot tool owns
## /tmp/dice_shots/). It runs as a SCENE rather than a --script, because
## --script does not register the autoloads and the arena needs a real
## RunState.
##
## This is a checking tool, not part of the game.

const WorldScene := preload("res://World.tscn")
const DieScene := preload("res://die.tscn")

const SHOT_DIR := "/tmp/arena_shots"

## A spread of dice: light, dark, warm, cold and the two that could get
## lost against the cloth (harmony is teal, quorum is green).
const DICE := [
	["bone", Vector3(-4.2, 4.0, -2.0)],
	["obsidian", Vector3(-1.6, 5.0, 0.6)],
	["gold", Vector3(1.4, 4.5, -1.4)],
	["crimson", Vector3(4.2, 5.0, 1.2)],
	["ember", Vector3(-3.0, 6.0, 3.0)],
	["marble", Vector3(0.4, 5.5, 3.4)],
	["harmony", Vector3(3.0, 6.5, -3.0)],
	["quorum", Vector3(-5.0, 6.5, 2.0)],
]


func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	RunState.reset_progress()
	RunState.coins = 420
	RunState.level_index = 2
	RunState.owned = {
		"classic": 6, "bone": 1, "obsidian": 2, "marble": 2, "gold": 1,
	}
	RunState.loadout = [
		"marble", "marble", "obsidian", "obsidian", "bone", "classic",
	]
	RunState.save_game()

	var world = WorldScene.instantiate()
	get_tree().root.add_child(world)
	await _settle()

	# The bare table first, so the cloth and the rail can be judged on
	# their own.
	await _shoot("arena_table")

	var dice: Array[RigidBody3D] = []
	for entry in DICE:
		var die = DieScene.instantiate()
		die.set("variant_id", entry[0])
		world.add_child(die)
		die.global_position = entry[1]
		die.freeze = false
		die.sleeping = false
		die.angular_velocity = Vector3(
			randf_range(-3.0, 3.0), randf_range(-3.0, 3.0), randf_range(-3.0, 3.0)
		)
		dice.append(die)

	await _wait_for_settle(dice)
	await _settle()
	await _shoot("arena_dice")

	get_tree().quit(0)


## Wait for every die to stop moving, or give up after a while.
func _wait_for_settle(dice: Array[RigidBody3D]) -> void:
	for i in 300:
		var all_asleep := true
		for die in dice:
			if not die.sleeping:
				all_asleep = false
				break
		if all_asleep:
			return
		await get_tree().physics_frame


## Wait for a couple of frames so the UI has actually laid out.
func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func _shoot(shot_name: String) -> void:
	var image := get_viewport().get_texture().get_image()
	if image == null:
		push_error("no viewport image")
		return
	var path := "%s/%s.png" % [SHOT_DIR, shot_name]
	image.save_png(path)
	print("wrote %s" % path)
