extends Node
## Screenshots the main menu -- the new 3D one -- and its hover states.
##
##   LIBGL_ALWAYS_SOFTWARE=1 godot --display-driver x11 \
##     --rendering-driver opengl3 res://tools/shot_menu.tscn
##
## It writes to /tmp/menu_shots/. It runs as a SCENE rather than a
## --script, because --script does not register the autoloads and the
## menu reads the run's progress from RunState.
##
## The hover shots matter: the button's whole treatment (the scale pop,
## the glow, the shine sweep) only exists while the mouse is over it, and
## a normal screenshot can never show it. This forces each button into
## its hover state and saves the frame.
##
## It is a checking tool, not part of the game.

const MenuScene := preload("res://main_menu.tscn")

const SHOT_DIR := "/tmp/menu_shots"

## The dice rain is animated, so each shot waits a different number of
## frames -- otherwise every shot would catch the dice in the same place
## and a frozen-looking background could hide a mistake.
const SETTLE_FRAMES := 30


func _ready() -> void:
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	RunState.reset_progress()
	# A run with some progress in it, so the menu shows a real state
	# rather than a fresh save.
	RunState.coins = 12
	RunState.level_index = 2
	RunState.owned = {
		"classic": 6, "bone": 1, "obsidian": 2, "marble": 2, "gold": 1,
	}
	RunState.loadout = [
		"marble", "marble", "obsidian", "gold", "bone", "crimson",
	]
	RunState.save_game()

	var menu = MenuScene.instantiate()
	get_tree().root.add_child(menu)
	await _settle(SETTLE_FRAMES)

	# How much of the screen the menu actually takes, and whether it
	# fits. A menu that is one pixel too tall scrolls, and the footer
	# falls off the bottom.
	_report_layout(menu)
	await _shoot("menu")

	# --- the hover states ---------------------------------------------------
	# Force each button into its hover treatment and shoot it. The order
	# matters: each shot leaves the previous button hovered, so they are
	# cleared between shots.
	for label in ["PLAY", "OPTIONS", "QUIT"]:
		var button := _find_button(menu, label)
		if button == null:
			print("could not find the %s button" % label)
			continue
		button.mouse_entered.emit()
		await _settle(14)
		await _shoot("hover_%s" % label.to_lower())
		button.mouse_exited.emit()
		await _settle(6)

	# --- the options panel --------------------------------------------------
	var options_button := _find_button(menu, "OPTIONS")
	if options_button:
		options_button.pressed.emit()
		await _settle(SETTLE_FRAMES)
		await _shoot("options")

	menu.queue_free()
	await _settle(2)

	get_tree().quit(0)


# Print the menu's height against the screen's, so an overflow shows up
# in the log instead of only in a screenshot.
func _report_layout(menu: Node) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var vbox := _find_vbox(menu)
	if vbox == null:
		return
	var content := vbox.get_combined_minimum_size()
	print("menu content %dx%d  viewport %dx%d  %s" % [
		content.x, content.y, viewport_size.x, viewport_size.y,
		"FITS" if content.y <= viewport_size.y else "OVERFLOWS",
	])


# Find the main menu's vbox -- the Control whose children are the
# title, the buttons and the footer.
func _find_vbox(node: Node) -> Control:
	if node is VBoxContainer:
		var vbox := node as VBoxContainer
		for child in vbox.get_children():
			if child is Button:
				return vbox
	for child in node.get_children():
		var found := _find_vbox(child)
		if found != null:
			return found
	return null


# Wait for a number of frames so the UI has actually laid out, and so
# the dice rain has moved on.
func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


# Find a button by its label, wherever it is in the scene.
func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node as Button
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


func _shoot(shot_name: String) -> void:
	var image := get_viewport().get_texture().get_image()
	if image == null:
		push_error("no viewport image")
		return
	var path := "%s/%s.png" % [SHOT_DIR, shot_name]
	image.save_png(path)
	print("wrote %s" % path)
