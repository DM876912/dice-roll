extends Control
## The shop — the hub between rounds.
##
## Three things happen here:
##
##   1. The round that just ended gets reported (score vs target, payout).
##   2. Coins buy new dice.
##   3. The player picks which six dice to bring into the arena next round.
##
## (3) is the actual point of the whole economy. Owning a great die is
## worthless if you can't bring it — so the loadout is the strategic choice,
## and the shop is where you make it.

const DiceShop = preload("res://dice_shop.gd")
const DiceStats = preload("res://dice_stats.gd")
const DiceVariants = preload("res://dice_variants.gd")
const DieCard = preload("res://die_card.gd")

const GAME_SCENE := "res://World.tscn"
const SHOP_TITLE := "SHOP"

# Layout constants — the shop is built in code, same as the main menu.
const PANEL_BG := Color(0.08, 0.08, 0.12, 0.85)
const PANEL_CORNER_RADIUS := 8
const PANEL_PADDING := 16
const COLUMN_WIDTH := 380
const GOLD := Color(1, 0.85, 0.2)
const DIM := Color(1, 1, 1, 0.55)

var _coins_label: Label
var _round_label: Label
var _blind_label: Label
var _result_label: Label
var _catalog_box: VBoxContainer
var _collection_box: VBoxContainer
var _loadout_box: VBoxContainer
var _loadout_summary: Label
var _start_btn: Button
## The one hover card, shared by every die on this screen.
var _die_card: Control
## The VBox inside the section panel that was built last. A PanelContainer is
## a Container, so it lays every child out into the SAME rect — adding a
## second child to it draws the two on top of each other. Content therefore
## goes into the panel's own VBox, not into the panel.
var _section_content: VBoxContainer


func _ready() -> void:
	_build_background()
	_build_shop()


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.06, 0.10, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)


# Rebuild the whole shop. Called on _ready and after every purchase or
# loadout change, so the displayed numbers are never stale.
func _build_shop() -> void:
	for child in get_children():
		if child is ColorRect:
			continue
		child.queue_free()

	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)

	# One hover card, shared by every die on this screen. It is populated
	# on hover, so it always describes the die as it is right now.
	_die_card = DieCard.new()
	add_child(_die_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)

	# --- Header -------------------------------------------------------------
	var title := Label.new()
	title.text = SHOP_TITLE
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 26)
	_coins_label.add_theme_color_override("font_color", GOLD)
	_coins_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_coins_label)

	_round_label = Label.new()
	_round_label.add_theme_font_size_override("font_size", 18)
	_round_label.add_theme_color_override("font_color", DIM)
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_round_label)

	# The blind you are about to play, and what its rule does to a
	# landing. This is the most important line in the shop: the rule is
	# what decides which dice are worth buying, so the player has to know
	# what is coming before they spend.
	_blind_label = Label.new()
	_blind_label.add_theme_font_size_override("font_size", 18)
	_blind_label.add_theme_color_override("font_color", Color(1, 0.72, 0.35))
	_blind_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_blind_label)

	_result_label = Label.new()
	_result_label.add_theme_font_size_override("font_size", 20)
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_result_label)

	# --- Two columns: what's for sale | what you own & bring ---------------
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(columns)

	# Column 1 — the catalog.
	var catalog_panel := _make_section_panel("FOR SALE")
	columns.add_child(catalog_panel)
	_catalog_box = VBoxContainer.new()
	_catalog_box.add_theme_constant_override("separation", 8)
	_section_content.add_child(_catalog_box)

	# Column 2 — collection + loadout.
	var right_column := VBoxContainer.new()
	right_column.add_theme_constant_override("separation", 20)
	right_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right_column)

	var collection_panel := _make_section_panel("YOUR DICE")
	right_column.add_child(collection_panel)
	_collection_box = VBoxContainer.new()
	_collection_box.add_theme_constant_override("separation", 8)
	_section_content.add_child(_collection_box)

	var loadout_panel := _make_section_panel("BRING THESE SIX")
	right_column.add_child(loadout_panel)
	_loadout_box = VBoxContainer.new()
	_loadout_box.add_theme_constant_override("separation", 6)
	_section_content.add_child(_loadout_box)

	_loadout_summary = Label.new()
	_loadout_summary.add_theme_font_size_override("font_size", 14)
	_loadout_summary.add_theme_color_override("font_color", DIM)
	_section_content.add_child(_loadout_summary)

	# --- Footer: upgrades + start button ------------------------------------
	var upgrades := _make_section_panel("UPGRADES")
	vbox.add_child(upgrades)
	_build_upgrades(upgrades)

	var start_row := HBoxContainer.new()
	start_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(start_row)

	var start_btn := Button.new()
	_start_btn = start_btn
	start_btn.text = "START BLIND %d / %d" % [RunState.blind_number(), RunState.total_blinds()]
	start_btn.custom_minimum_size = Vector2(320, 56)
	start_btn.add_theme_font_size_override("font_size", 26)
	start_btn.add_theme_color_override("font_color", Color.WHITE)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.2, 0.45, 0.7, 0.9)
	normal.set_corner_radius_all(10)
	normal.set_content_margin_all(12)
	start_btn.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.35, 0.6, 0.85, 0.9)
	start_btn.add_theme_stylebox_override("hover", hover)
	start_btn.pressed.connect(_on_start_round)
	start_row.add_child(start_btn)

	var reset_btn := Button.new()
	reset_btn.text = "RESET PROGRESS"
	reset_btn.custom_minimum_size = Vector2(180, 56)
	reset_btn.add_theme_font_size_override("font_size", 14)
	reset_btn.add_theme_color_override("font_color", DIM)
	reset_btn.pressed.connect(_on_reset_progress)
	start_row.add_child(reset_btn)

	_refresh()


# --- Section panel helper -----------------------------------------------------

func _make_section_panel(title_text: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(COLUMN_WIDTH, 0)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.set_corner_radius_all(PANEL_CORNER_RADIUS)
	style.set_content_margin_all(PANEL_PADDING)
	panel.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = title_text
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", GOLD)
	vbox.add_child(title)

	_section_content = vbox
	return panel


# --- Refresh: redraw every list from RunState ---------------------------------

func _refresh() -> void:
	_coins_label.text = "Coins: %d" % RunState.coins
	_round_label.text = "%s  ·  Blind %d / %d  ·  target %d  ·  %d re-throws" % [
		RunState.current_level_name(),
		RunState.blind_number(),
		RunState.total_blinds(),
		RunState.current_target(),
		RunState.retries_per_round(),
	]
	_refresh_blind()
	_refresh_result()
	_refresh_catalog()
	_refresh_collection()
	_refresh_loadout()


## The "what's next" line. Without the blind's rule in front of the player,
## buying a die is a coin-flip rather than a decision.
func _refresh_blind() -> void:
	if RunState.run_complete:
		_blind_label.text = "TABLE CLEARED — every blind beaten. Start a new run below."
		_blind_label.add_theme_color_override("font_color", GOLD)
		if _start_btn:
			_start_btn.text = "START A NEW RUN"
		return
	if _start_btn:
		_start_btn.text = "START BLIND %d / %d" % [RunState.blind_number(), RunState.total_blinds()]
	_blind_label.text = "NEXT: %s — %s\n%s" % [
		RunState.current_level_name(),
		RunState.current_blind_name(),
		RunState.current_blind_summary(),
	]
	_blind_label.add_theme_color_override("font_color", Color(1, 0.72, 0.35))


func _refresh_result() -> void:
	# The arena writes the last round's outcome onto RunState when the
	# round ends. A brand-new run has nothing to report.
	if RunState.last_round_target <= 0:
		_result_label.text = "Your first blind. Good luck."
		_result_label.add_theme_color_override("font_color", DIM)
		return
	var cleared := RunState.last_round_cleared
	if cleared:
		_result_label.text = "Cleared %s: %d / %d   (+%d coins)" % [
			RunState.last_blind_name,
			RunState.last_round_score,
			RunState.last_round_target,
			RunState.last_round_payout,
		]
		_result_label.add_theme_color_override("font_color", GOLD)
	else:
		_result_label.text = (
			"Short by %d on %s — no payout. Same blind: spend what you have and try again."
			% [RunState.last_round_target - RunState.last_round_score, RunState.last_blind_name]
		)
		_result_label.add_theme_color_override("font_color", Color(1, 0.6, 0.3))


func _refresh_catalog() -> void:
	for child in _catalog_box.get_children():
		child.queue_free()

	for variant_id in DiceShop.stock_for_level(RunState.level_index):
		_catalog_box.add_child(_make_catalog_row(variant_id))


## A die's pixel-art icon for a row.
##
## Returns null if the artwork is missing, so a missing file leaves a gap in
## the row rather than breaking it. The icon takes mouse events so hovering
## it opens the same card as hovering the name.
func _die_icon(variant_id: String, size_px: int = 32) -> TextureRect:
	var texture := DiceVariants.get_icon(variant_id)
	if texture == null:
		return null
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = Vector2(size_px, size_px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# Pixel art must not be blurred.
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	DieCard.attach(rect, _die_card, variant_id)
	return rect


func _make_catalog_row(variant_id: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var icon := _die_icon(variant_id)
	if icon:
		row.add_child(icon)

	var name_label := Label.new()
	name_label.text = DiceVariants.get_display_name(variant_id)
	name_label.custom_minimum_size = Vector2(78, 0)
	name_label.add_theme_font_size_override("font_size", 16)
	name_label.add_theme_color_override("font_color", DiceVariants.get_accent(variant_id))
	row.add_child(name_label)
	DieCard.attach(name_label, _die_card, variant_id)

	# Show what the die actually does and what it's worth. The EV is the
	# number the player is really shopping on — a die that can score a 0
	# isn't worth its face-value average.
	#
	# The build dice are named after their own ability (a Quorum die is a
	# "Quorum"), so repeating the name twice is just noise — the hover card
	# has the full rule.
	var display_name := DiceVariants.get_display_name(variant_id)
	var stat_name := DiceStats.get_stat_name(variant_id)
	var detail_text := "avg %.1f" % DiceStats.expected_value(variant_id)
	if stat_name.to_lower() != display_name.to_lower():
		detail_text = "%s  ·  %s" % [stat_name, detail_text]
	var detail := Label.new()
	detail.text = detail_text
	detail.custom_minimum_size = Vector2(150, 0)
	detail.add_theme_font_size_override("font_size", 13)
	detail.add_theme_color_override("font_color", DIM)
	detail.tooltip_text = DiceStats.get_stat_text(variant_id)
	row.add_child(detail)
	DieCard.attach(detail, _die_card, variant_id)

	var cost := RunState.next_cost(variant_id)
	var buy_btn := Button.new()
	buy_btn.text = "%d" % cost
	buy_btn.custom_minimum_size = Vector2(70, 34)
	buy_btn.add_theme_font_size_override("font_size", 15)
	buy_btn.disabled = RunState.coins < cost
	buy_btn.tooltip_text = "Buy a %s" % DiceVariants.get_display_name(variant_id)
	buy_btn.pressed.connect(_on_buy.bind(variant_id))
	row.add_child(buy_btn)
	DieCard.attach(buy_btn, _die_card, variant_id)

	return row


func _refresh_collection() -> void:
	for child in _collection_box.get_children():
		child.queue_free()

	var owned_ids: Array[String] = []
	for key in RunState.owned.keys():
		owned_ids.append(str(key))
	owned_ids.sort()

	if owned_ids.is_empty():
		var empty := Label.new()
		empty.text = "You don't own any dice yet."
		empty.add_theme_font_size_override("font_size", 14)
		empty.add_theme_color_override("font_color", DIM)
		_collection_box.add_child(empty)
		return

	for variant_id in owned_ids:
		_collection_box.add_child(_make_collection_row(variant_id))


func _make_collection_row(variant_id: String) -> Control:
	var count := int(RunState.owned.get(variant_id, 0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var icon := _die_icon(variant_id)
	if icon:
		row.add_child(icon)

	var name_label := Label.new()
	name_label.text = "%s  ×%d" % [
		DiceVariants.get_display_name(variant_id), count
	]
	name_label.custom_minimum_size = Vector2(130, 0)
	name_label.add_theme_font_size_override("font_size", 16)
	name_label.add_theme_color_override("font_color", DiceVariants.get_accent(variant_id))
	row.add_child(name_label)
	DieCard.attach(name_label, _die_card, variant_id)

	var spare := RunState.spare_count(variant_id)
	var add_btn := Button.new()
	add_btn.text = "BRING"
	add_btn.custom_minimum_size = Vector2(80, 30)
	add_btn.add_theme_font_size_override("font_size", 13)
	add_btn.disabled = spare <= 0 or RunState.loadout.size() >= RunState.LOADOUT_SIZE
	add_btn.tooltip_text = "Add a %s to your loadout" % DiceVariants.get_display_name(variant_id)
	add_btn.pressed.connect(_on_add_to_loadout.bind(variant_id))
	row.add_child(add_btn)
	DieCard.attach(add_btn, _die_card, variant_id)

	return row


func _refresh_loadout() -> void:
	for child in _loadout_box.get_children():
		child.queue_free()

	for i in RunState.LOADOUT_SIZE:
		_loadout_box.add_child(_make_loadout_row(i))

	var ev := RunState.loadout_expected_value()
	_loadout_summary.text = "Expected round score: %.1f  (target %d)" % [
		ev, RunState.current_target()
	]


func _make_loadout_row(index: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var slot_label := Label.new()
	slot_label.text = "Slot %d" % (index + 1)
	slot_label.custom_minimum_size = Vector2(50, 0)
	slot_label.add_theme_font_size_override("font_size", 14)
	slot_label.add_theme_color_override("font_color", DIM)
	row.add_child(slot_label)

	var variant_id := ""
	if index < RunState.loadout.size():
		variant_id = RunState.loadout[index]

	var die_label := Label.new()
	if variant_id == "":
		die_label.text = "— empty —"
		die_label.add_theme_color_override("font_color", DIM)
	else:
		die_label.text = "%s  (%s)" % [
			DiceVariants.get_display_name(variant_id),
			DiceStats.get_stat_name(variant_id),
		]
		die_label.add_theme_color_override("font_color", DiceVariants.get_accent(variant_id))
	die_label.custom_minimum_size = Vector2(168, 0)
	die_label.add_theme_font_size_override("font_size", 16)
	row.add_child(die_label)
	if variant_id != "":
		DieCard.attach(die_label, _die_card, variant_id)
		var icon := _die_icon(variant_id)
		if icon:
			row.move_child(icon, 1)

	var remove_btn := Button.new()
	remove_btn.text = "REMOVE"
	remove_btn.custom_minimum_size = Vector2(90, 30)
	remove_btn.add_theme_font_size_override("font_size", 13)
	remove_btn.disabled = variant_id == ""
	remove_btn.pressed.connect(_on_remove_from_loadout.bind(index))
	row.add_child(remove_btn)

	return row


func _build_upgrades(panel: PanelContainer) -> void:
	var vbox := panel.get_child(0) as VBoxContainer

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)

	var label := Label.new()
	if RunState.extra_retries > 0:
		label.text = "Refined hands: +1 re-throw per round (owned)"
	else:
		label.text = "Refined hands: +1 re-throw per round"
	label.custom_minimum_size = Vector2(260, 0)
	label.add_theme_font_size_override("font_size", 16)
	row.add_child(label)

	var buy_btn := Button.new()
	buy_btn.text = "%d" % RunState.REFINED_HANDS_COST
	buy_btn.custom_minimum_size = Vector2(90, 34)
	buy_btn.add_theme_font_size_override("font_size", 15)
	buy_btn.disabled = not RunState.can_buy_refined_hands()
	buy_btn.tooltip_text = "One extra re-throw each round, forever"
	buy_btn.pressed.connect(_on_buy_refined_hands)
	row.add_child(buy_btn)


# --- Handlers ------------------------------------------------------------------

func _on_buy(variant_id: String) -> void:
	if RunState.buy_die(variant_id):
		RunState.save_game()
	_refresh()


func _on_buy_refined_hands() -> void:
	if RunState.buy_refined_hands():
		RunState.save_game()
	_refresh()


func _on_add_to_loadout(variant_id: String) -> void:
	if RunState.add_to_loadout(variant_id):
		RunState.save_game()
	_refresh()


func _on_remove_from_loadout(index: int) -> void:
	if RunState.remove_from_loadout(index):
		RunState.save_game()
	_refresh()


func _on_start_round() -> void:
	# A finished run starts over rather than replaying the last blind.
	if RunState.run_complete:
		RunState.reset_progress()
	else:
		RunState.save_game()
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_reset_progress() -> void:
	RunState.reset_progress()
	_refresh()
