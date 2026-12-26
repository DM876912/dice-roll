extends Node3D
## The main menu's BACKGROUND: real game dice falling down behind the UI.
##
## The menu used to be a flat 2D screen with a repeating felt pattern
## behind it, which made it look like a spreadsheet with a wallpaper. The
## point of this scene is that the menu should feel like the GAME: dice
## tumbling through a dark room, catching the light as they fall.
##
## The dice are the actual game dice -- the same GLB mesh the arena rolls,
## dressed in the same variant materials (see dice_variants.gd) -- so the
## background shows the player the things they will be throwing.
##
## They are moved BY HAND rather than by the physics engine. A rigid body
## in free fall accelerates until it is off screen in a fraction of a
## second, and it cannot be told to tumble at a readable pace; these are
## moved at a fixed speed with a fixed spin, which is what a background
## wants. It also means the rain costs nothing but a transform update.
##
## There is no floor: the dice fall out of the bottom of the frame and are
## recycled back to the top, so the rain never ends and never piles up.
##
## EVERYTHING HERE IS VISUAL ONLY. Nothing in this file touches the game
## state, the run, or the scene the player is about to enter.

const DiceVariants = preload("res://dice_variants.gd")
const DIE_GLB := preload("res://DiceTest1.glb")

## How many dice are in the rain. More is not better -- they have to read
## as a background, not as a blizzard, and the UI has to stay legible.
const COUNT := 11

## The dice that fall. A spread of light, dark, warm and cold so the
## rain has depth rather than being one colour of cube.
const VARIANTS := [
	"bone", "gold", "obsidian", "marble", "crimson",
	"harmony", "ember", "quorum", "classic", "fuse", "parity",
]

## The depth band the dice fall through, in front of the camera. Near
## dice are big and sharp, far dice are small and dim: that spread is
## what makes the rain read as a volume rather than a flat sheet.
##
## The band starts well back. A die two units across, close to the lens,
## fills a quarter of the screen and gets cropped by the edges -- which
## reads as a prop in the foreground, not as weather.
const NEAR_Z := -13.0
const FAR_Z := -30.0

## How much the dice are scaled down. The game's die is two units across,
## which is the right size on a TABLE -- the menu has no table, so they
## are shrunk to read as background.
const DIE_SCALE := 0.75

## The middle of the screen belongs to the TITLE and the buttons, so the
## dice are kept out of it. They are spread toward the edges instead,
## which frames the menu rather than covering it.
const CENTRE_CLEAR := 0.42

## How fast they fall, in units per second. Slower than real dice, so a
## die is on screen long enough to be read as a die.
const FALL_SPEED := 2.6

## How fast they tumble, in radians per second. Every die gets its own,
## because dice that all spin at the same rate look like a screensaver.
const SPIN_SPEED := 1.6

## A little sideways drift, so the dice do not fall in dead-straight
## lines like rain in a cartoon.
const DRIFT := 0.7

## How far past the edge of the frame a die is recycled, so it is already
## off screen before it jumps back to the top.
const EDGE_MARGIN := 2.0

var _dice: Array[FallingDie] = []
var _rng := RandomNumberGenerator.new()
var _camera: Camera3D
## tan(fov / 2) -- the half-height of the frustum one unit away.
var _half_tan := 0.5
## The window's width over its height.
var _aspect := 1.78


func _ready() -> void:
	_rng.randomize()
	_camera = _find_camera()
	_measure_frame()
	get_viewport().size_changed.connect(_on_viewport_resized)
	for i in COUNT:
		_spawn_die(i)


# --- The rain ----------------------------------------------------------------

# Build one falling die: the game's own mesh and the game's own materials.
func _spawn_die(index: int) -> void:
	var variant_id: String = VARIANTS[index % VARIANTS.size()]

	var die := FallingDie.new()
	die.name = "Die%d" % index
	add_child(die)

	var mesh_root := DIE_GLB.instantiate()
	mesh_root.scale = Vector3(DIE_SCALE, DIE_SCALE, DIE_SCALE)
	die.add_child(mesh_root)
	_dress_die(mesh_root, variant_id)

	die.variant_id = variant_id
	die.speed = FALL_SPEED * _rng.randf_range(0.7, 1.4)
	die.spin = Vector3(
		_rng.randf_range(-SPIN_SPEED, SPIN_SPEED),
		_rng.randf_range(-SPIN_SPEED, SPIN_SPEED),
		_rng.randf_range(-SPIN_SPEED, SPIN_SPEED),
	)
	die.drift = _rng.randf_range(-DRIFT, DRIFT)

	# Start the die somewhere already inside the frame, so the menu opens
	# with dice in mid-air rather than with an empty screen that fills up
	# a second later.
	var z := _rng.randf_range(FAR_Z, NEAR_Z)
	var half_h := _half_height_at(z)
	die.position = Vector3(
		_random_x(half_h * _aspect),
		_rng.randf_range(-half_h, half_h),
		z,
	)
	die.rotation = Vector3(
		_rng.randf_range(0.0, TAU),
		_rng.randf_range(0.0, TAU),
		_rng.randf_range(0.0, TAU),
	)

	_dice.append(die)


# Apply a variant's materials to the imported mesh. The GLB has two
# surfaces -- the body and the recessed pip holes -- and the pips have to
# be dressed separately or they vanish into the body.
func _dress_die(mesh_root: Node, variant_id: String) -> void:
	var mesh_instance := _find_mesh_instance(mesh_root)
	if mesh_instance == null or mesh_instance.mesh == null:
		return
	var definition: Dictionary = DiceVariants.get_definition(variant_id)
	var surface_count := mesh_instance.mesh.get_surface_count()
	if surface_count > 0:
		mesh_instance.set_surface_override_material(0, definition["body"])
	if surface_count > 1:
		mesh_instance.set_surface_override_material(1, definition["pips"])


# Depth-first search for the first MeshInstance3D in the subtree. The mesh
# lives inside the instanced GLB, so it is not a direct child of the die.
func _find_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh_instance(child)
		if found != null:
			return found
	return null


# --- Motion ------------------------------------------------------------------

func _process(delta: float) -> void:
	var time := Time.get_ticks_msec() / 1000.0
	for die in _dice:
		if not is_instance_valid(die):
			continue
		die.position.y -= die.speed * delta
		die.position.x += die.drift * delta
		die.rotation += die.spin * delta
		# A die that has fallen out of the bottom of the frame goes back
		# to the top, with a fresh position and a fresh tumble.
		var half_h := _half_height_at(die.position.z)
		if die.position.y < -half_h - EDGE_MARGIN:
			_respawn(die)
	# The camera sways a little. The UI is drawn in 2D and does not move
	# with it, so the sway reads as the room breathing around a still
	# frame -- and the near dice swing past faster than the far ones.
	if _camera:
		_camera.position.x = sin(time * 0.21) * 0.35
		_camera.rotation.y = sin(time * 0.13) * 0.02


# Put a die back above the frame, at a new depth, with a new tumble.
func _respawn(die: FallingDie) -> void:
	var z := _rng.randf_range(FAR_Z, NEAR_Z)
	var half_h := _half_height_at(z)
	die.position = Vector3(
		_random_x(half_h * _aspect),
		half_h + EDGE_MARGIN,
		z,
	)
	die.speed = FALL_SPEED * _rng.randf_range(0.7, 1.4)
	die.spin = Vector3(
		_rng.randf_range(-SPIN_SPEED, SPIN_SPEED),
		_rng.randf_range(-SPIN_SPEED, SPIN_SPEED),
		_rng.randf_range(-SPIN_SPEED, SPIN_SPEED),
	)
	die.drift = _rng.randf_range(-DRIFT, DRIFT)


# A horizontal position for a die, kept out of the middle of the screen.
#
# The title and the buttons live down the centre, and a die tumbling
# through them is a die nobody can read. So a die picks a SIDE, then a
# distance out from the middle, and the middle stays clear.
func _random_x(half_width: float) -> float:
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	var inner := half_width * CENTRE_CLEAR
	var outer := half_width
	return side * _rng.randf_range(inner, outer)


# --- The frame ---------------------------------------------------------------

# The half-height of the camera's view at a given depth. Everything the
# rain does -- where a die starts, where it is recycled -- is measured
# against this, so the dice fill the screen at any window size.
func _half_height_at(z: float) -> float:
	return _half_tan * absf(z)


func _measure_frame() -> void:
	if _camera == null:
		return
	_half_tan = tan(deg_to_rad(_camera.fov * 0.5))
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.y > 0.0:
		_aspect = viewport_size.x / viewport_size.y


func _on_viewport_resized() -> void:
	_measure_frame()
	# Pull the dice back into the new frame rather than letting them fall
	# outside it -- a window resize should not empty the screen.
	for die in _dice:
		if not is_instance_valid(die):
			continue
		var half_h := _half_height_at(die.position.z)
		var half_w := half_h * _aspect
		die.position.x = clampf(die.position.x, -half_w, half_w)
		die.position.y = clampf(die.position.y, -half_h, half_h)


# The camera in the room. It is found by search rather than by path so
# this script works no matter where the rain is placed in the scene.
func _find_camera() -> Camera3D:
	var parent := get_parent()
	if parent == null:
		return null
	var found := parent.find_child("Camera3D", true, false)
	if found is Camera3D:
		return found as Camera3D
	return null


# --- One die -----------------------------------------------------------------

# A die and the few numbers that say how it moves. Its own class so the
# movement numbers live with the thing they describe instead of in a
# dictionary in the middle of the scene script.
class FallingDie:
	extends Node3D

	var variant_id: String = "classic"
	## Units per second.
	var speed: float = 2.6
	## Radians per second, one axis each.
	var spin: Vector3 = Vector3.ZERO
	## Units per second, sideways.
	var drift: float = 0.0
