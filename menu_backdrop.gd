extends MeshInstance3D
## The felt wall behind the falling dice.
##
## The menu's old background was a 2D tile of the shop's felt, drawn flat.
## With real dice tumbling in front of it, the wall has to be a real
## surface in the room -- otherwise the dice look like they are falling
## in front of a photograph.
##
## This is the shop's own pattern texture, tiled across a quad that sits
## at the back of the room. The quad is resized whenever the window
## changes, because a window that gets wider shows MORE of the room and
## a quad sized for the old window would leave a bare edge.

## How far back the wall is. The dice fall between the camera and this,
## so the wall is always behind them.
const WALL_Z := -36.0

## How big one tile of the felt is in world units. The felt pattern is a
## 32x32 pixel weave, and this is how many pixels a tile covers.
const TILE_SIZE := 4.0

## Extra room around the edges, so the wall never runs out while the
## window is being resized.
const OVERSCAN := 1.25


func _ready() -> void:
	get_viewport().size_changed.connect(_resize)
	_resize()


# Resize the wall to cover whatever the camera can see.
func _resize() -> void:
	var camera := _find_camera()
	if camera == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	if viewport_size.y <= 0.0:
		return

	# The half-height of the frustum at the wall's distance, and the
	# half-width from the window's aspect ratio.
	var half_height := tan(deg_to_rad(camera.fov * 0.5)) * absf(WALL_Z)
	var aspect := viewport_size.x / viewport_size.y
	var half_width := half_height * aspect

	var wall_size := Vector2(half_width * 2.0, half_height * 2.0) * OVERSCAN
	var quad := mesh as QuadMesh
	if quad:
		quad.size = wall_size

	# Keep the weave the same physical size however big the wall gets, so
	# the felt does not stretch when the window is resized.
	var material := material_override as StandardMaterial3D
	if material:
		material.uv1_scale = Vector3(
			wall_size.x / TILE_SIZE,
			wall_size.y / TILE_SIZE,
			1.0,
		)


# The camera in the room. It is found by search rather than by path so
# this script works no matter where the wall is placed in the scene.
func _find_camera() -> Camera3D:
	var parent := get_parent()
	if parent == null:
		return null
	var found := parent.find_child("Camera3D", true, false)
	if found is Camera3D:
		return found as Camera3D
	return null
