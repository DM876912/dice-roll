extends Node
## Screenshots the arena once per level and blind, so every table colour can
## be checked at a glance.
##
##   LIBGL_ALWAYS_SOFTWARE=1 godot --display-driver x11 \
##     --rendering-driver opengl3 res://tools/shot_levels.tscn
##
## It writes to /tmp/level_shots/. It runs as a SCENE rather than a
## --script, because --script does not register the autoloads and the
## arena needs a real RunState.
##
## This is a checking tool, not part of the game.

const WorldScene := preload("res://World.tscn")
const Levels = preload("res://levels.gd")

const SHOT_DIR := "/tmp/level_shots"


func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	RunState.reset_progress()
	RunState.coins = 12
	RunState.owned = {"classic": 6}
	RunState.loadout = ["classic", "classic", "classic", "classic", "classic", "classic"]
	RunState.save_game()

	for level_index in range(Levels.level_count()):
		for blind_index in range(Levels.blind_count(level_index)):
			RunState.level_index = level_index
			RunState.blind_index = blind_index
			var world = WorldScene.instantiate()
			get_tree().root.add_child(world)
			await _settle()
			# The HUD is in the way of the room. Hide it for these shots.
			for child in world.get_children():
				if child is CanvasLayer:
					(child as CanvasLayer).visible = false
			await _settle()
			await _shoot("L%d_B%d_%s" % [
				level_index + 1,
				blind_index + 1,
				str(Levels.level_name(level_index)).to_lower().replace(" ", "_"),
			])
			world.queue_free()
			await _settle()

	get_tree().quit(0)


## Wait for a couple of frames so the scene has actually laid out.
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
