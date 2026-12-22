extends Node
## Screenshots the shop and the arena with a die's hover card open.
##
##   LIBGL_ALWAYS_SOFTWARE=1 godot --display-driver x11 \
##     --rendering-driver opengl3 res://tools/shot_ui.tscn
##
## The hover card only exists while the mouse is over a die, so a normal
## screenshot can never show it. This forces it open on a chosen die and
## saves the frame, which is the only way to actually LOOK at the thing.
##
## It is a checking tool, not part of the game. It runs as a SCENE rather
## than a --script, because --script does not register the autoloads and
## the shop needs a real RunState.

const ShopScene := preload("res://shop.tscn")
const WorldScene := preload("res://World.tscn")
const MenuScene := preload("res://main_menu.tscn")

const SHOT_DIR := "/tmp/dice_shots"

## Which die to open the card on, per screen.
const SHOP_DIE := "harmony"
const WORLD_DIE := "marble"


func _ready() -> void:
	# The root is still busy setting up its own children while _ready runs,
	# so adding to it here fails. Wait a frame first.
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	RunState.reset_progress()

	# --- the shop, with a real economy behind it so the screen is full ---
	RunState.coins = 420
	RunState.level_index = 2
	RunState.owned = {
		"classic": 6, "bone": 1, "obsidian": 2, "marble": 2, "gold": 1,
	}
	RunState.loadout = [
		"marble", "marble", "obsidian", "obsidian", "bone", "classic",
	]
	RunState.save_game()

	var shop = ShopScene.instantiate()
	get_tree().root.add_child(shop)
	await _settle()

	var card = shop.get("_die_card")
	if card != null and card.has_method("show_for"):
		var vp := get_viewport().get_visible_rect().size
		card.call("show_for", SHOP_DIE, Vector2(vp.x * 0.22, vp.y * 0.55))
	await _settle()
	await _shoot("shop_card")
	shop.queue_free()
	await _settle()

	# --- the arena, with the inventory strip and its card ---
	var world = WorldScene.instantiate()
	get_tree().root.add_child(world)
	await _settle()

	var world_card = world.get("_die_card")
	if world_card != null and world_card.has_method("show_for"):
		var vp := get_viewport().get_visible_rect().size
		world_card.call("show_for", WORLD_DIE, Vector2(vp.x * 0.45, vp.y * 0.45))
		print(
			"  visible=", world_card.visible,
			" pos=", world_card.position,
			" size=", world_card.size,
			" viewport=", vp
		)
	await _settle()
	await _shoot("arena_card")
	world.queue_free()
	await _settle()

	# --- the main menu, which is the third screen and the easiest to
	# forget to look at ---
	var menu = MenuScene.instantiate()
	get_tree().root.add_child(menu)
	await _settle()
	await _shoot("menu")
	menu.queue_free()

	get_tree().quit(0)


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
