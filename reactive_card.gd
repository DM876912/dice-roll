extends Control
class_name ReactiveCard
## A card that reacts when the mouse lands on it.
##
## The shop is a wall of panels. Without a reaction they all shout at the
## same volume, and the eye has nothing to grab. A card that lifts and
## grows a halo in its die's own colour is the cheapest way to say
## "this one, right now" — and it works for the die cards, the
## collection chips and the loadout slots alike.
##
## The card is a plain Control rather than a PanelContainer, because a
## PanelContainer lays EVERY child into the same rect, so a halo drawn as
## a child would land on top of the content instead of around it.
##
## The three parts, in drawing order:
##
##   _face    the card's own background and rim
##   _halo    the glow, a few pixels BIGGER than the card
##   content  whatever the caller puts in the middle
##
## The card's minimum size comes from its content, so a card is always
## exactly as tall as what is in it.

const UITheme = preload("res://ui_theme.gd")

## How far the card grows on hover. Small on purpose: the shop has cards
## side by side, and a big pop would overlap the neighbour.
@export_range(1.0, 1.15, 0.005) var lift: float = 1.035

## The colour of the halo. Set it to the die's own accent so a hovered
## card is also a colour-coded one.
@export var accent: Color = Color(1, 1, 1, 1)

## The card's background colour, before the hover brightening.
@export var base_colour: Color = Color(0.08, 0.08, 0.12)

## How much brighter the card gets on hover.
@export_range(0.0, 0.5, 0.01) var brighten: float = 0.12

## How far the halo sits outside the card.
const HALO := 5

var _face: Panel
var _halo: Panel
var _hovered := false
var _tween: Tween


func _init() -> void:
	# The face and the halo are made FIRST, so the caller's content is
	# added after them and draws on top.
	_face = Panel.new()
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_face)

	_halo = Panel.new()
	_halo.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Pushed out past the card's edges, so it reads as a glow AROUND the
	# card rather than a border ON it.
	_halo.offset_left = -HALO
	_halo.offset_top = -HALO
	_halo.offset_right = HALO
	_halo.offset_bottom = HALO
	_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_halo.modulate = Color(1, 1, 1, 0)
	add_child(_halo)


## Put the card's content in the middle, filling the card.
##
## The content is added last so it draws over the face and the halo, and
## it is anchored to the card's edges so it fills it.
func set_content(control: Control) -> void:
	add_child(control)
	control.set_anchors_preset(Control.PRESET_FULL_RECT)
	control.offset_left = 5
	control.offset_top = 4
	control.offset_right = -5
	control.offset_bottom = -4


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	resized.connect(_update_pivot)
	_apply_style(false)
	_update_pivot()


## The card is as big as its content, plus a little padding.
func _get_minimum_size() -> Vector2:
	var content := Vector2.ZERO
	for child in get_children():
		if child == _face or child == _halo:
			continue
		content = content.max(child.get_combined_minimum_size())
	return content + Vector2(10, 8)


func _update_pivot() -> void:
	# The card scales around its centre, so the pivot has to BE the
	# centre -- otherwise it grows towards one corner.
	pivot_offset = size * 0.5


func _on_mouse_entered() -> void:
	if _hovered:
		return
	_hovered = true
	_apply_style(true)
	_pop(lift)


func _on_mouse_exited() -> void:
	if not _hovered:
		return
	_hovered = false
	_apply_style(false)
	_pop(1.0)


func _pop(target: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "scale", Vector2(target, target), 0.16)


## Swap between the resting style and the hovered one.
##
## The rim is the card's own accent colour, so a card that lights up on
## hover also tells you which die it is -- the colour is information, not
## just decoration.
func _apply_style(hovered: bool) -> void:
	var bg := base_colour
	var border := accent.darkened(0.62) if not hovered else accent
	if hovered:
		bg = base_colour.lightened(brighten)

	var style := UITheme.card(bg, border, 6, 5)
	if hovered:
		style.set_border_width_all(2)
	_face.add_theme_stylebox_override("panel", style)

	var halo_style := StyleBoxFlat.new()
	halo_style.bg_color = Color(0, 0, 0, 0)
	halo_style.border_color = accent
	halo_style.set_border_width_all(3)
	halo_style.set_corner_radius_all(10)
	_halo.add_theme_stylebox_override("panel", halo_style)
	_halo.modulate = Color(1, 1, 1, 0.85 if hovered else 0.0)
