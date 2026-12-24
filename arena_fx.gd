extends Node3D
## The arena's JUICE — everything that makes a throw FEEL like something.
##
## A dice game is 90% feedback. The rules decide who wins; the feedback
## decides whether the player cares. Balatro is famous for it: the score
## counts up, the chips fly, the screen shakes, the hand name slams across
## the screen in gold. None of that is a mechanic, and all of it is why
## Balatro feels good.
##
## So this node owns every "that was GREAT" moment:
##
##   * score popups — a number that rises off the die that scored it and
##     fades, in the die's own colour;
##   * impact sparks — a burst of square pixels where a die lands;
##   * the hand-up flourish — gold particles over the table, the cloth
##     flashing, the camera shaking, when the dice make a better hand;
##   * confetti — when a blind is cleared;
##   * camera shake — for the hits that deserve it.
##
## Everything here is VISUAL ONLY. It adds no collision, moves no die and
## touches no score. If this file were deleted the game would still play
## exactly the same, just flatter.

const UITheme = preload("res://ui_theme.gd")

## The table's centre, where the big flourishes happen.
const TABLE_CENTRE := Vector3(0.7, 0.9, 0.0)

## How strong the camera shake is for a normal event, and for a big one.
const SHAKE_SMALL := 0.12
const SHAKE_BIG := 0.35

## How many particles a single impact throws off.
const SPARK_COUNT := 16


func _ready() -> void:
	# The FX node sits at the origin under the world, so a child's local
	# position is its world position. Anything added here is placed in
	# world space directly.
	position = Vector3.ZERO


# --------------------------------------------------------------------------
# Score popups
# --------------------------------------------------------------------------
## A number that rises off the die that earned it and fades away.
##
## `amount` is the score; `colour` is the die's own accent, so a Gold die's
## points come off it in gold. `prefix` lets a caller shout ("+12") or not.
func popup(world_pos: Vector3, amount: int, colour: Color,
		prefix: String = "+", scale: float = 1.0) -> void:
	var label := Label3D.new()
	label.text = "%s%d" % [prefix, amount]
	var font := UITheme.font(true)
	if font != null:
		label.font = font
	label.font_size = 96
	# pixel_size converts the font's pixel size into world units, so 96 px
	# at 0.008 is a number roughly half a die tall.
	label.pixel_size = 0.008 * scale
	label.modulate = colour
	label.outline_size = 26
	label.outline_modulate = Color(0.05, 0.04, 0.08, 0.9)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 8
	label.shaded = false
	label.double_sided = true
	add_child(label)
	label.global_position = world_pos + Vector3(0.0, 1.7, 0.0)

	# Rise, then fade. The rise is quick and the fade is slow, so the
	# number hangs in the air long enough to be read.
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "global_position:y",
		label.global_position.y + 2.4, 1.0) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.55).set_delay(0.45)
	tween.finished.connect(label.queue_free)


## A shout — a big word across the table. Used for the hand names.
##
## Unlike the popups this one does not fade on its own: the caller decides
## when it goes away, because the timing is tied to what happens next.
func shout(world_pos: Vector3, text: String, colour: Color,
		scale: float = 1.0) -> Label3D:
	var label := Label3D.new()
	label.text = text
	var font := UITheme.font(true)
	if font != null:
		label.font = font
	label.font_size = 96
	label.pixel_size = 0.011 * scale
	label.modulate = colour
	label.outline_size = 30
	label.outline_modulate = Color(0.05, 0.04, 0.08, 0.95)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 9
	label.shaded = false
	label.double_sided = true
	add_child(label)
	label.global_position = world_pos

	# A quick punch: the word arrives slightly too big and settles.
	var tween := create_tween()
	tween.tween_property(label, "scale", Vector3.ONE, 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return label


## Fade a shout out and remove it.
func fade_out(label: Label3D, delay: float = 0.6) -> void:
	if label == null or not is_instance_valid(label):
		return
	var tween := create_tween()
	tween.tween_interval(delay)
	tween.tween_property(label, "modulate:a", 0.0, 0.4)
	tween.finished.connect(label.queue_free)


# --------------------------------------------------------------------------
# Particles
# --------------------------------------------------------------------------
## A burst of square pixels — the art style is pixel art, so the particles
## are squares, not soft round blobs.
##
## `colour` is the colour of the burst, `amount` how many squares, and
## `speed` how hard they fly.
func burst(world_pos: Vector3, colour: Color, amount: int = SPARK_COUNT,
		speed: float = 4.0, lifetime: float = 0.9) -> void:
	var particles := GPUParticles3D.new()
	particles.amount = maxi(1, amount)
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.emitting = true
	particles.draw_pass_1 = _spark_quad()
	particles.process_material = _spark_material(colour, speed)
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	particles.global_position = world_pos
	_free_after(particles, lifetime + 0.5)


## The material that makes the squares fly.
func _spark_material(colour: Color, speed: float) -> ParticleProcessMaterial:
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 0.3
	mat.direction = Vector3(0, 1, 0)
	mat.spread = 55.0
	mat.initial_velocity_min = speed * 0.5
	mat.initial_velocity_max = speed
	mat.gravity = Vector3(0, -8.0, 0)
	mat.scale_min = 0.10
	mat.scale_max = 0.22
	mat.damping_min = 0.4
	mat.damping_max = 1.2
	mat.color = colour
	# Fade the squares out as they fall, so they don't end abruptly.
	var ramp := Gradient.new()
	ramp.set_color(0, Color(colour.r, colour.g, colour.b, 1.0))
	ramp.set_color(1, Color(colour.r, colour.g, colour.b, 0.0))
	# The process material's ramp is a TEXTURE, not a gradient — a
	# GradientTexture1D wrapping the gradient is what it wants.
	var ramp_texture := GradientTexture1D.new()
	ramp_texture.gradient = ramp
	mat.color_ramp = ramp_texture
	return mat


## The square the particles are drawn with.
##
## A plain white quad with the particle colour multiplied in — no texture,
## because the game is pixel art and a square IS the pixel.
func _spark_quad() -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 1, 1, 1)
	quad.material = mat
	return quad


## Free a node once its particles have finished.
func _free_after(node: Node, seconds: float) -> void:
	var timer := get_tree().create_timer(seconds)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(node):
			node.queue_free()
	)


## Confetti over the table — the blind is cleared and the room says so.
func confetti() -> void:
	var colours := [
		Color(0.94, 0.75, 0.28),  # gold
		Color(0.93, 0.89, 0.80),  # cream
		Color(0.24, 0.66, 0.42),  # green
		Color(0.81, 0.23, 0.29),  # red
		Color(0.53, 0.36, 0.78),  # purple
	]
	for i in colours.size():
		var offset := Vector3(
			randf_range(-3.0, 3.0), randf_range(0.6, 2.2), randf_range(-3.5, 3.5)
		)
		burst(
			TABLE_CENTRE + offset, colours[i], 22, 6.5, 1.4
		)


## The gold shower for a hand going up.
func hand_up_fx(world_pos: Vector3) -> void:
	burst(world_pos, Color(0.94, 0.75, 0.28), 30, 6.0, 1.1)
	burst(world_pos + Vector3(1.2, 0.4, 0.8), Color(1.0, 0.92, 0.66), 18, 4.5, 0.9)
	burst(world_pos - Vector3(1.4, 0.3, -0.6), Color(0.98, 0.84, 0.45), 18, 4.5, 0.9)


# --------------------------------------------------------------------------
# Camera shake
# --------------------------------------------------------------------------
## Shake the camera.
##
## The camera is a sibling of this node, so it is found through the parent.
## The shake is a series of small random offsets that shrink to nothing,
## which reads as an impact rather than as a glitch.
func shake(strength: float = SHAKE_SMALL, duration: float = 0.35) -> void:
	var camera := _find_camera()
	if camera == null:
		return
	var base := camera.position
	var steps := 8
	var tween := create_tween()
	for i in steps:
		var amount := strength * (1.0 - float(i) / float(steps))
		tween.tween_callback(func() -> void:
			camera.position = base + Vector3(
				randf_range(-amount, amount),
				randf_range(-amount, amount),
				randf_range(-amount, amount)
			)
		)
	tween.tween_callback(func() -> void:
		camera.position = base
		)


func _find_camera() -> Camera3D:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is Camera3D:
			return child as Camera3D
	return null


# --------------------------------------------------------------------------
# The table itself
# --------------------------------------------------------------------------
## Flash the cloth — the table reacts to the news along with everything
## else. The felt's material lives in arena_look.gd, so this finds it
## through the parent.
func flash_cloth(colour: Color, energy: float = 0.45) -> void:
	var look := get_parent().get_node_or_null("ArenaLook")
	if look == null or not look.has_method("flash_cloth"):
		return
	look.call("flash_cloth", colour, energy)
