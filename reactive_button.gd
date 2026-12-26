extends Button
class_name ReactiveButton
## A button that REACTS when the mouse lands on it.
##
## The stock buttons in this game swap a slightly brighter copy of the
## artwork when hovered, which is a nudge -- not a reaction. Every button
## the player can aim at gets the full treatment instead:
##
##   * a springy scale pop around the button's centre;
##   * a coloured outline glowing out from behind the button;
##   * a shine that sweeps across the face once, diagonally;
##   * a short click when pressed.
##
## The glow is a child with `show_behind_parent`, so it draws UNDER the
## button's own face -- a child normally draws on top, which would put a
## gold box over the artwork.
##
## The shine is a child too, with `clip_contents` on, so the band is cut
## off at the button's edges instead of sliding over the felt.
##
## Everything here is VISUAL PLUS ONE CLICK. It touches no game state.
##
## The knobs are exported, because the menu's big PLAY button wants a
## bold treatment while the shop's twenty small price buttons want a
## quieter one -- twenty buttons all popping and sweeping at once is
## noise, not excitement.

## How far the shine band is inset from the button's edges. It has to
## clear the nine-slice border AND the rounded corners, or the band shows
## up in the notches at the corners of the artwork.
const SHINE_INSET := 12

## How wide the shine band is, and how far it leans.
const SHINE_WIDTH := 90
const SHINE_TILT := 0.5

## The volume of the click. It is a UI tick, not a bang.
const CLICK_VOLUME_DB := -9.0

## How far the button grows on hover. 1.06 is a clear pop without the
## button crowding its neighbour.
@export_range(1.0, 1.2, 0.01) var pop_scale: float = 1.06

## Whether the shine sweeps across the face on hover.
@export var shine_enabled: bool = true

## The colour of the glow behind the button, and how bright it gets.
@export var glow_colour: Color = Color(1.0, 0.82, 0.36)
@export_range(0.0, 1.0, 0.01) var glow_strength: float = 0.85

## Whether the button plays a click when pressed.
@export var click_sound: bool = true

## Whether the glow breathes while the button is idle. Only one button on
## a screen should do this -- the main action.
@export var pulse_idle: bool = false

var _glow: Panel
var _shine_host: Control
var _shine: ShineBand
var _tween: Tween
var _shine_tween: Tween
var _hovered := false
var _pulse := 0.0
var _audio: AudioStreamPlayer


func _ready() -> void:
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	focus_entered.connect(_on_mouse_entered)
	focus_exited.connect(_on_mouse_exited)
	button_down.connect(_on_button_down)
	button_up.connect(_on_button_up)
	resized.connect(_update_pivot)

	_build_glow()
	_build_shine()
	_build_audio()
	_update_pivot()


# --- The pieces ---------------------------------------------------------------

# The glow behind the button: a coloured ring, a few pixels bigger than
# the button itself.
func _build_glow() -> void:
	_glow = Panel.new()
	# Behind the parent, so it does not paint over the button's artwork.
	_glow.show_behind_parent = true
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = glow_colour
	style.set_border_width_all(3)
	style.set_corner_radius_all(12)
	_glow.add_theme_stylebox_override("panel", style)
	_glow.modulate = Color(1, 1, 1, 0)
	add_child(_glow)


# The shine that sweeps across the face.
func _build_shine() -> void:
	_shine_host = Control.new()
	# Clips the band to the button's edges, so it stops at the artwork's
	# border instead of sliding out over the background.
	_shine_host.clip_contents = true
	_shine_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shine_host)

	_shine = ShineBand.new()
	_shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shine.modulate = Color(1, 1, 1, 0)
	_shine_host.add_child(_shine)


func _build_audio() -> void:
	if not click_sound:
		return
	_audio = AudioStreamPlayer.new()
	# Loaded at runtime so a missing wav leaves a silent button instead of
	# a broken one.
	var resource := load("res://sounds/select.wav")
	if resource is AudioStream:
		_audio.stream = resource
	_audio.volume_db = CLICK_VOLUME_DB
	add_child(_audio)


# The button scales around its centre, so the pivot has to BE the centre.
# This also keeps the glow and the shine lined up with the button.
func _update_pivot() -> void:
	pivot_offset = size * 0.5
	if _glow:
		_glow.position = Vector2(-6, -6)
		_glow.size = size + Vector2(12, 12)
	if _shine_host:
		_shine_host.position = Vector2(SHINE_INSET, SHINE_INSET)
		_shine_host.size = size - Vector2(SHINE_INSET * 2, SHINE_INSET * 2)


# --- Hover --------------------------------------------------------------------

func _on_mouse_entered() -> void:
	if _hovered:
		return
	_hovered = true
	_pop(pop_scale)
	_glow.modulate.a = glow_strength
	if shine_enabled:
		_run_shine()


func _on_mouse_exited() -> void:
	if not _hovered:
		return
	_hovered = false
	_pop(1.0)
	_glow.modulate.a = 0.0
	if _shine_tween:
		_shine_tween.kill()
	_shine.modulate.a = 0.0


func _on_button_down() -> void:
	# A small squash under the pointer, so the press feels like a press
	# and not like a click on a web page.
	scale = Vector2(0.97, 0.97)
	if _audio:
		_audio.play()


func _on_button_up() -> void:
	_pop(pop_scale if _hovered else 1.0)


# --- Motion ------------------------------------------------------------------

# Spring the button to a scale. The back ease overshoots a little, which
# is what makes it feel like it has weight.
func _pop(target: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "scale", Vector2(target, target), 0.18)


# Send the shine band across the face of the button, once.
func _run_shine() -> void:
	if _shine_tween:
		_shine_tween.kill()
	var host_width := _shine_host.size.x
	# The band starts entirely off the left edge and ends entirely off
	# the right edge, so the sweep is never half on screen.
	_shine.position = Vector2(-SHINE_WIDTH, 0)
	_shine.size = Vector2(SHINE_WIDTH, _shine_host.size.y)
	_shine.modulate.a = 0.0
	_shine_tween = create_tween()
	_shine_tween.set_parallel(true)
	_shine_tween.tween_property(_shine, "position:x", host_width, 0.55) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_shine_tween.tween_property(_shine, "modulate:a", 0.9, 0.15)
	_shine_tween.chain().tween_property(_shine, "modulate:a", 0.0, 0.3)


# A slow breathing glow on the main action, so the eye knows where to go
# even before the mouse moves.
func _process(delta: float) -> void:
	if not pulse_idle or _hovered or _glow == null:
		return
	_pulse += delta
	_glow.modulate.a = glow_strength * (0.18 + 0.16 * sin(_pulse * 1.6))


# --- The shine band ----------------------------------------------------------

# The band itself: a skewed stripe of light, soft at both ends so it
# reads as a sweep of light rather than a hard bar.
#
# It is drawn as a run of thin strips whose alpha follows a bell curve.
# One polygon cannot do that -- the colour of a polygon is per VERTEX, so
# a single quad can only ramp from one side to the other, which looks
# like a smear rather than a band.
class ShineBand:
	extends Control

	## How many strips the band is built from. More is smoother and costs
	## nothing -- it is only drawn while the shine is sweeping.
	const STRIPS := 12

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		# The band leans as it crosses, and is taller than the button so
		# the lean does not show a gap at the top or the bottom.
		var over := h * SHINE_TILT
		var strip_w := w / float(STRIPS)
		for i in STRIPS:
			# A bell curve across the band: nothing at the two ends,
			# full brightness in the middle.
			var t := (float(i) + 0.5) / float(STRIPS)
			var bell := sin(t * PI)
			var alpha := bell * bell * 0.9
			var x0 := float(i) * strip_w
			var x1 := x0 + strip_w + 0.5
			# Each strip is a slanted quad, so the band leans.
			var points := PackedVector2Array([
				Vector2(x0, -over * (x0 / w)),
				Vector2(x1, -over * (x1 / w)),
				Vector2(x1, h - over * (x1 / w)),
				Vector2(x0, h - over * (x0 / w)),
			])
			draw_polygon(points, PackedColorArray([
				Color(1, 1, 1, alpha), Color(1, 1, 1, alpha),
				Color(1, 1, 1, alpha), Color(1, 1, 1, alpha),
			]))
