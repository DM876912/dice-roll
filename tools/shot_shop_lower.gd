extends Node
## Screenshots the shop scrolled down to the VOUCHERS and THE HANDS panels,
## which sit below the fold of the FOR SALE column.
##
##   LIBGL_ALWAYS_SOFTWARE=1 godot --display-driver x11 \
##     --rendering-driver opengl3 res://tools/shot_shop_lower.tscn
##
## The shop is a tall scroll view, so the interesting new panels — the
## vouchers you can buy once for the whole run, and the ladder of hands
## and what each is worth — are off the bottom of the screen in a normal
## screenshot. This scrolls to them and saves the frame.
##
## It is a checking tool, not part of the game.

const ShopScene := preload("res://shop.tscn")

const SHOT_DIR := "/tmp/dice_shots"


func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)

	# A shop with a real economy behind it: money to spend, dice owned, and
	# a blind deep enough that the vouchers matter.
	RunState.reset_progress()
	RunState.coins = 40
	RunState.level_index = 2
	RunState.owned = {
		"classic": 6, "bone": 1, "obsidian": 2, "marble": 2, "gold": 1,
	}
	RunState.loadout = [
		"marble", "marble", "obsidian", "obsidian", "bone", "classic",
	]

	var shop = ShopScene.instantiate()
	add_child(shop)
	await get_tree().process_frame
	await get_tree().process_frame

	# Scroll to the bottom, where the vouchers and the hand ladder are.
	var scroll := _find_scroll(shop)
	if scroll != null:
		scroll.scroll_vertical = 100000
		await get_tree().process_frame
		await get_tree().process_frame

	await get_tree().process_frame
	await get_tree().process_frame

	var image := get_viewport().get_texture().get_image()
	if image == null:
		push_error("no viewport image")
		get_tree().quit(1)
		return
	var path := "%s/shop_lower.png" % SHOT_DIR
	image.save_png(path)
	print("wrote ", path)
	get_tree().quit(0)


## Find the shop's scroll container by walking the tree for one.
func _find_scroll(node: Node) -> ScrollContainer:
	if node is ScrollContainer:
		return node as ScrollContainer
	for child in node.get_children():
		var found := _find_scroll(child)
		if found != null:
			return found
	return null
