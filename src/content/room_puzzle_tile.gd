class_name RoomPuzzleTile
extends RefCounted

const PREFIX := "puzzle_"
const LABELS := {"ice": "Ice slide", "slow": "Slow ground", "arrow": "Force direction", "jump": "Jump pad", "pit": "Gap",
	"conveyor": "Conveyor", "crate": "Solid crate", "light": "Light plate", "reset": "Reset tile"}
const NOTES := {
	"ice": "Continue in the direction you entered.",
	"slow": "Slow movement and stop forced movement.",
	"arrow": "Keep moving in the arrow’s direction until stopped.",
	"jump": "Leap in the marked direction and clear gaps.",
	"pit": "Block walking. Cross it with a jump pad.",
	"conveyor": "Force movement until a wall, crate, brake or redirecting tile.",
	"crate": "A solid obstacle that stops walking and conveyors.",
	"light": "Lights up when stepped on. Doors can require all plates in this room.",
	"reset": "Send the player back to the room entrance and turn off its plates.",
}
const MODES := ["all", "standard", "hard"]
const MODE_LABELS := ["Both modes", "Standard only", "Hard only"]
const DIRECTIONAL := ["arrow", "conveyor", "jump"]
const DISTANCE_LIMITED := ["arrow", "conveyor"]
const MAX_TRAVEL_TILES := 40
const CRATE_BOUNDS := Rect2(Vector2(2, 15), Vector2(60, 35))
const ART_DIRECTORY := "res://content/base/art/rooms/"
const BELT := preload("res://content/base/art/source_symbols/539_Utilities.SpriteHandler_electricRoom_conveyorBelt.png")
const CRATE := preload("res://content/base/art/source_symbols/1298_Utilities.SpriteHandler_electricRoom_crate.png")
const TEXTURES := {
	"ice": preload(ART_DIRECTORY + "puzzle_ice.svg"),
	"slow": preload(ART_DIRECTORY + "puzzle_slow.svg"),
	"arrow": preload(ART_DIRECTORY + "puzzle_arrow.svg"),
	"jump": preload(ART_DIRECTORY + "puzzle_jump.svg"),
	"pit": preload(ART_DIRECTORY + "puzzle_pit.svg"),
}
static var _textures: Dictionary = {}

static func kind(sprite: String) -> String:
	var value := sprite.trim_prefix(PREFIX)
	return value if sprite.begins_with(PREFIX) and LABELS.has(value) else ""

static func contact(attributes: Dictionary) -> Dictionary:
	var angle := deg_to_rad(float(attributes.get("rotation", 0)))
	var scale := Vector2(float(attributes.get("xScale", 1)), float(attributes.get("yScale", 1)))
	var origin := Vector2(float(attributes.get("xPos", 0)), float(attributes.get("yPos", 0)))
	return {
		"kind": kind(String(attributes.get("spriteName", ""))),
		"transform": Transform2D(angle, scale, 0.0, origin),
		"direction": Vector2.RIGHT.rotated(angle).round() * signf(scale.x),
		"travel_tiles": int(attributes.get("travel_tiles", 0)),
	}

static func valid_settings(tile: String, record: Dictionary) -> bool:
	if record.has("puzzle_mode") and record.puzzle_mode not in MODES: return false
	if record.has("puzzle_hidden") and (tile.is_empty() or not record.puzzle_hidden is bool): return false
	if not record.has("travel_tiles"): return true
	var distance: Variant = record.travel_tiles
	return tile in DISTANCE_LIMITED and (distance is int or distance is float) and distance >= 0 and distance <= MAX_TRAVEL_TILES and float(distance) == floorf(float(distance))

static func contains(tile: Dictionary, point: Vector2) -> bool:
	var transform: Transform2D = tile.transform
	return Rect2(Vector2.ZERO, Vector2(64, 64)).has_point(transform.affine_inverse() * point)

static func crossed(tile: Dictionary, start: Vector2, end: Vector2) -> bool:
	var inverse: Transform2D = tile.transform.affine_inverse()
	var from := inverse * start
	var to := inverse * end
	var bounds := Rect2(0, 0, 64, 64)
	if bounds.has_point(from) or bounds.has_point(to): return true
	const CORNERS := [Vector2.ZERO, Vector2(64, 0), Vector2(64, 64), Vector2(0, 64)]
	for index in CORNERS.size():
		if Geometry2D.segment_intersects_segment(from, to, CORNERS[index], CORNERS[(index + 1) % CORNERS.size()]) != null:
			return true
	return false

static func active_in_mode(attributes: Dictionary, mode: String) -> bool:
	var scope := String(attributes.get("puzzle_mode", "all"))
	return scope == "all" or scope == mode

static func light_key(attributes: Dictionary) -> String:
	return JSON.stringify([float(attributes.get("xPos", 0)), float(attributes.get("yPos", 0)),
		float(attributes.get("xScale", 1)), float(attributes.get("yScale", 1)), float(attributes.get("rotation", 0)),
		attributes.get("puzzle_mode", "all")])

static func light_progress_key(mode: String) -> String:
	return "lit_plates_" + mode

static func light_keys(objects: Array, mode: String) -> PackedStringArray:
	var keys := PackedStringArray()
	for attributes in objects:
		if attributes.get("spriteName") == "puzzle_light" and active_in_mode(attributes, mode):
			var key := light_key(attributes)
			if key not in keys: keys.append(key)
	return keys

static func texture(tile: String, lit: bool = false) -> Texture2D:
	if TEXTURES.has(tile): return TEXTURES[tile]
	var key := "light_lit" if tile == "light" and lit else tile
	if _textures.has(key): return _textures[key]
	var art: Image
	match key:
		"conveyor":
			art = _image(BELT).get_region(Rect2i(25, 123, 70, 90))
			art.rotate_90(COUNTERCLOCKWISE)
			art.resize(64, 64, Image.INTERPOLATE_LANCZOS)
		"crate":
			var crate := _image(CRATE)
			crate.resize(int(CRATE_BOUNDS.size.x), int(CRATE_BOUNDS.size.y), Image.INTERPOLATE_LANCZOS)
			art = Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
			art.blit_rect(crate, Rect2i(Vector2i.ZERO, crate.get_size()), Vector2i(CRATE_BOUNDS.position))
		"light":
			art = _tinted_tile(TEXTURES.ice, Color8(12, 29, 42), Color8(153, 201, 220))
		"light_lit":
			art = _tinted_tile(TEXTURES.ice, Color8(59, 29, 9), Color8(255, 239, 146))
		"reset":
			art = _tinted_tile(TEXTURES.pit, Color8(70, 28, 36), Color8(247, 132, 103))
			for offset in range(14, 48):
				art.fill_rect(Rect2i(offset, offset, 3, 3), Color8(250, 148, 111))
				art.fill_rect(Rect2i(61 - offset, offset, 3, 3), Color8(250, 148, 111))
		_:
			return null
	var result := ImageTexture.create_from_image(art)
	_textures[key] = result
	return result

static func _image(source: Texture2D) -> Image:
	var image := source.get_image()
	if image.is_compressed(): image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	return image

static func _tinted_tile(source: Texture2D, dark: Color, light: Color) -> Image:
	var image := _image(source)
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			image.set_pixel(x, y, Color(dark.lerp(light, pixel.get_luminance()), pixel.a))
	return image
