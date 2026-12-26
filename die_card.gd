extends PanelContainer
## The hover card that explains a die.
##
## The native tooltip is too small for a rule with three clauses in it, and
## it cannot show what the die is worth in the player's ACTUAL loadout
## against the blind they are about to play. This card can: it says what the
## die does, how many you are bringing, what that is currently paying it,
## and what a landing of it averages.
##
## One card is built per screen and shared by every die on it — the card is
## populated on hover, so it always shows the CURRENT state rather than
## whatever was true when the screen was built.
##
## It is a PanelContainer rather than a Control wrapping one, on purpose. A
## Control that is not inside a container never gets a size, and a card with
## no size draws nothing — which is exactly what happened when the card was
## parented to the arena's CanvasLayer.
##
## The card reads RunState directly, because everything it shows (your
## loadout, the blind you are about to play) lives there.

const DiceStats = preload("res://dice_stats.gd")
const DiceVariants = preload("res://dice_variants.gd")
const UITheme = preload("res://ui_theme.gd")

const CARD_WIDTH := 340

var _title: Label
var _stat: Label
var _rule: Label
var _context: Label
var _value: Label
var _icon: TextureRect


func _ready() -> void:
	# The card is a picture, not a control — it must never eat a click.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	z_index = 100
	custom_minimum_size = Vector2(CARD_WIDTH, 0)

	# The card is a cream card in a gold frame — the Balatro look. Its
	# text is therefore DARK, not white: white-on-cream is unreadable.
	#
	# No drop shadow: StyleBoxTexture does not carry the shadow properties
	# that StyleBoxFlat does, and assigning them is a runtime error. The
	# gold frame does the job of separating the card from the table.
	var style := UITheme.panel("cream", 12)
	add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	add_child(box)

	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)

	# The die's own icon, so the card shows the thing it is describing.
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2(36, 36)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# Pixel art must not be blurred.
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	head.add_child(icon)
	_icon = icon

	var head_text := VBoxContainer.new()
	head_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head_text.add_theme_constant_override("separation", 0)
	head.add_child(head_text)

	_title = _make_label(head_text, 19, UITheme.TEXT_DARK)
	_stat = _make_label(head_text, 13, Color(0.086, 0.078, 0.133, 0.62))
	_rule = _make_label(box, 14, UITheme.TEXT_DARK)
	_rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rule.custom_minimum_size = Vector2(CARD_WIDTH - 24, 0)

	var rule := HSeparator.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rule)

	_context = _make_label(box, 13, Color(0.086, 0.078, 0.133, 0.62))
	_context.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_context.custom_minimum_size = Vector2(CARD_WIDTH - 24, 0)
	_value = _make_label(box, 13, Color(0.086, 0.078, 0.133, 0.62))


func _make_label(parent: Control, size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	var loaded := UITheme.font(false)
	if loaded:
		label.add_theme_font_override("font", loaded)
	parent.add_child(label)
	return label


## Fill the card in for a die and show it near a point on screen.
##
## `at` is in the card's parent's coordinates — usually the centre of the
## control that was hovered.
func show_for(variant_id: String, at: Vector2) -> void:
	_populate(variant_id)
	visible = true
	_place(at)


## Hide the card.
func hide_card() -> void:
	visible = false


## Populate every line from the current run state.
func _populate(variant_id: String) -> void:
	var accent := DiceVariants.get_accent(variant_id)
	_title.text = DiceVariants.get_display_name(variant_id)
	# The name wears the die's accent, but darkened — a saturated accent
	# on a cream card is unreadable.
	_title.add_theme_color_override("font_color", accent.darkened(0.35))
	_stat.text = DiceStats.get_stat_name(variant_id)
	_rule.text = DiceStats.get_stat_text(variant_id)
	if _icon:
		_icon.texture = DiceVariants.get_icon(variant_id)

	var context := RunState.round_context(variant_id)
	var counts: Dictionary = context.get("loadout_counts", {})
	var mine := int(counts.get(variant_id, 0))
	var bonus := DiceStats.current_loadout_bonus(variant_id, context)

	var lines: Array[String] = []
	if mine > 0:
		lines.append("You bring %d of them." % mine)
	else:
		lines.append("You are not bringing any.")
	if bonus != 0:
		lines.append("Your loadout is paying it %s right now." % _signed(bonus))
	_context.text = "\n".join(lines)

	_value.text = "Average landing: %.1f" % DiceStats.expected_value(variant_id)


## Put the card near the hovered control, but never off the edge.
func _place(at: Vector2) -> void:
	# The bounds are the VIEWPORT's, not the parent's. The card lives on a
	# CanvasLayer in the arena, and a CanvasLayer is not a Control — so
	# asking the parent for a size would hand back nothing. Hardcoding
	# 1920x1080 instead would be worse: on a smaller window the card would
	# hang off the bottom of the screen.
	var bounds := get_viewport_rect().size
	if bounds.x < 1.0 or bounds.y < 1.0:
		bounds = Vector2(1920, 1080)
	var card_size := get_combined_minimum_size()

	# Prefer just below and to the right of whatever was hovered.
	var pos := at + Vector2(16, 14)
	# If it would fall off the bottom, put it above instead.
	if pos.y + card_size.y > bounds.y - 8:
		pos.y = at.y - card_size.y - 14
	pos.x = clampf(pos.x, 8, maxf(8.0, bounds.x - card_size.x - 8))
	pos.y = clampf(pos.y, 8, maxf(8.0, bounds.y - card_size.y - 8))
	position = pos


static func _signed(value: int) -> String:
	return ("+" if value >= 0 else "") + str(value)


## Attach a hover card to a control.
##
## The card is populated at hover time, so it always describes the die as it
## is NOW rather than as it was when the screen was built.
static func attach(control: Control, card: Control, variant_id: String) -> void:
	if card == null or control == null:
		return
	# A Label ignores mouse events by default in some themes, which would
	# mean mouse_entered never fires and the card would never appear.
	#
	# PASS rather than STOP: the label still gets the enter/exit events it
	# needs to show this card, and the event goes on to the label's
	# PARENT as well -- which is how the card underneath it knows to
	# light up when the mouse lands on the name.
	if control is Label:
		control.mouse_filter = Control.MOUSE_FILTER_PASS
	control.mouse_entered.connect(func() -> void:
		if card.has_method("show_for"):
			card.call("show_for", variant_id, control.get_global_rect().get_center())
	)
	control.mouse_exited.connect(func() -> void:
		if card.has_method("hide_card"):
			card.call("hide_card")
	)
