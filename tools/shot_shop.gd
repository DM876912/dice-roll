extends Node
## Screenshots the shop and measures whether it fits on one screen.
##
##   LIBGL_ALWAYS_SOFTWARE=1 godot --display-driver x11 \
##     --rendering-driver opengl3 res://tools/shot_shop.tscn
##
## Writes to /tmp/shop_shots/. It reports the shop's total content height
## against the viewport's, so an overflow shows up in the log as well as in
## the picture.
##
## It is a checking tool, not part of the game.

const ShopScene := preload("res://shop.tscn")

const SHOT_DIR := "/tmp/shop_shots"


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
	get_tree().root.add_child(shop)
	await _settle(8)

	_report_layout(shop)
	await _shoot("shop_top")

	# --- the hover states ---------------------------------------------------
	# The reactive treatment (the pop, the glow, the shine sweep) only
	# exists while the mouse is over a control, so it has to be forced.
	var sale_card := _find_sale_card(shop)
	if sale_card != null:
		sale_card.mouse_entered.emit()
		await _settle(12)
		await _shoot("hover_sale_card")
		sale_card.mouse_exited.emit()
		await _settle(6)

	var chip := _find_owned_chip(shop)
	if chip != null:
		chip.mouse_entered.emit()
		await _settle(12)
		await _shoot("hover_owned_chip")
		chip.mouse_exited.emit()
		await _settle(6)

	var slot := _find_slot_card(shop)
	if slot != null:
		slot.mouse_entered.emit()
		await _settle(12)
		await _shoot("hover_slot")
		slot.mouse_exited.emit()
		await _settle(6)

	var start := _find_button(shop, "START")
	if start != null:
		start.mouse_entered.emit()
		await _settle(14)
		await _shoot("hover_start")
		start.mouse_exited.emit()
		await _settle(6)

	# The bottom of the scroll, for comparison.
	var scroll := _find_scroll(shop)
	if scroll != null:
		scroll.scroll_vertical = 100000
		await _settle(4)
		await _shoot("shop_bottom")

	shop.queue_free()
	await _settle(2)
	get_tree().quit(0)


func _report_layout(shop: Node) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var root := _find_root_vbox(shop)
	if root == null:
		print("no root vbox found")
		return
	var content := root.get_combined_minimum_size()
	print("shop content %dx%d  viewport %dx%d  %s" % [
		content.x, content.y, viewport_size.x, viewport_size.y,
		"FITS" if content.y <= viewport_size.y else "OVERFLOWS",
	])
	print("shop content width %d vs viewport %d  %s" % [
		content.x, viewport_size.x,
		"FITS" if content.x <= viewport_size.x else "OVERFLOWS",
	])


func _find_scroll(node: Node) -> ScrollContainer:
	if node is ScrollContainer:
		return node as ScrollContainer
	for child in node.get_children():
		var found := _find_scroll(child)
		if found != null:
			return found
	return null


# The shop's outermost vbox -- the one holding the header, the columns,
# the hand band and the footer.
func _find_root_vbox(node: Node) -> VBoxContainer:
	var margin := node.get_node_or_null("MarginContainer") as Control
	if margin == null:
		for child in node.get_children():
			if child is MarginContainer:
				margin = child
				break
	if margin == null:
		return null
	for child in margin.get_children():
		if child is VBoxContainer:
			return child
	return null


func _find_vbox(node: Node) -> VBoxContainer:
	if node is VBoxContainer:
		return node as VBoxContainer
	for child in node.get_children():
		var found := _find_vbox(child)
		if found != null:
			return found
	return null


func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


# The first card on the FOR SALE shelf: a reactive card with a plain
# numeric price button on it.
func _find_sale_card(node: Node) -> Control:
	for child in node.get_children():
		if child is ReactiveCard and _has_price_button(child):
			return child
		var found := _find_sale_card(child)
		if found != null:
			return found
	return null


# The first chip in YOUR DICE: a reactive card whose main button carries
# the die's name and a count.
func _find_owned_chip(node: Node) -> Control:
	for child in node.get_children():
		if child is ReactiveCard and _has_count_button(child):
			return child
		var found := _find_owned_chip(child)
		if found != null:
			return found
	return null


func _has_price_button(node: Node) -> bool:
	for child in node.get_children():
		if child is Button:
			var text := (child as Button).text
			if text.is_valid_int():
				return true
		if _has_price_button(child):
			return true
	return false


func _has_count_button(node: Node) -> bool:
	for child in node.get_children():
		if child is Button:
			var text := (child as Button).text
			if text.contains("×"):
				return true
		if _has_count_button(child):
			return true
	return false


# The first loadout card.
func _find_slot_card(node: Node) -> Control:
	for child in node.get_children():
		if child is Button and (child as Button).tooltip_text.find("back") >= 0:
			return child
		var found := _find_slot_card(child)
		if found != null:
			return found
	return null


# A button by its label, wherever it is in the scene.
func _find_button(node: Node, text: String) -> Button:
	for child in node.get_children():
		if child is Button and (child as Button).text.begins_with(text):
			return child as Button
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
