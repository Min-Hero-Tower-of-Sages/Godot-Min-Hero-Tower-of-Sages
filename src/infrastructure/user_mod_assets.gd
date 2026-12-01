class_name UserModAssets
extends RefCounted

## Runtime textures for player mods. A sprite is registered under the same
## res:// path the game already uses for battle art, so every view that loads
## minion art by sprite name finds it without knowing about mods.

const MINION_ART := "res://content/base/art/battle/minions/%s.png"
const FONT := preload("res://content/base/fonts/BurbinCasual.ttf")
const BADGE_TEXT_SCALE := 2
const BADGE_LETTER_SPACING := 2.0
static var _textures: Array[Texture2D] = []
static var _menu_overrides: Dictionary = {}
static var _badge_font: FontVariation

static func clear() -> void:
	_textures.clear()
	_menu_overrides.clear()

## SourceMenuArt consults this before the packaged symbol map.
static func menu_texture(symbol: String) -> Texture2D:
	return _menu_overrides.get(symbol) as Texture2D

## Check art without registering any runtime textures (the Workshop uses this
## during Check mod, while the catalog is temporarily assembled).
static func validation_errors(mod_id: String, sprites: Dictionary, badges: Dictionary, prior_sprites: PackedStringArray = []) -> PackedStringArray:
	var errors := PackedStringArray()
	var files := PackedStringArray()
	for request in sprites.values():
		var path := String(request.get("file", ""))
		if not path.is_empty(): files.append(path)
		elif not sprites.has(String(request.get("from", ""))) and not String(request.get("from", "")) in prior_sprites and not ResourceLoader.exists(MINION_ART % String(request.get("from", ""))):
			errors.append("%s: copied minion art %s is missing" % [mod_id, request.get("from", "")])
	for info in badges.values():
		for key in ["badge", "move_badge"]:
			if not String(info.get(key, "")).is_empty(): files.append(String(info[key]))
	for path in files:
		var image := read_image(mod_id, path)
		if image == null: errors.append("%s: image %s is missing or is not a readable PNG" % [mod_id, path])
		elif image.get_width() > 512 or image.get_height() > 512: errors.append("%s: image %s must be at most 512 x 512 pixels" % [mod_id, path])
	return errors

static func install_sprite(mod_id: String, virtual_name: String, request: Dictionary) -> String:
	var image: Image
	if not String(request.get("file", "")).is_empty():
		var bytes := UserModRepository.read_file(mod_id, String(request.file))
		image = Image.new()
		if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK:
			return "%s: sprite %s could not be read" % [mod_id, request.file]
	else:
		var source := load(MINION_ART % String(request.get("from", ""))) as Texture2D
		if source == null: return "%s: sprite %s does not exist" % [mod_id, request.get("from", "")]
		image = source.get_image()
		if image == null: return "%s: sprite %s could not be copied" % [mod_id, request.get("from", "")]
		image = image.duplicate() as Image
	if image.is_compressed(): image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	recolor(image, float(request.get("hue_shift", 0.0)), float(request.get("saturation", 1.0)), float(request.get("value", 1.0)))
	if not String(request.get("file", "")).is_empty():
		var visible := image.get_used_rect()
		if visible.has_area(): image = image.get_region(visible)
	var battle_scale := float(request.get("battle_scale", 1.0))
	if not is_equal_approx(battle_scale, 1.0):
		var dimensions := Vector2i((Vector2(image.get_size()) * battle_scale).round()).max(Vector2i.ONE)
		image.resize(dimensions.x, dimensions.y, Image.INTERPOLATE_LANCZOS)
	var texture := ImageTexture.create_from_image(image)
	texture.take_over_path(MINION_ART % virtual_name)
	_textures.append(texture)
	return ""

static func recolor(image: Image, hue_shift: float, saturation: float, value: float) -> void:
	if is_zero_approx(hue_shift) and is_equal_approx(saturation, 1.0) and is_equal_approx(value, 1.0): return
	for y in image.get_height():
		for x in image.get_width():
			var color := image.get_pixel(x, y)
			if color.a <= 0.0: continue
			var shifted := Color.from_hsv(fposmod(color.h + hue_shift, 1.0), clampf(color.s * saturation, 0.0, 1.0), clampf(color.v * value, 0.0, 1.0), color.a)
			image.set_pixel(x, y, shifted)

## Badges in the shape and size of the recovered type art, with the name
## drawn in, unless the mod supplies its own PNGs.
static func install_type_badges(mod_id: String, type_id: String, info: Dictionary) -> void:
	var key := type_id.get_file()
	for is_move in [false, true]:
		var symbol := ("moveDescription_type_%s" if is_move else "menus_minionType_%s") % key
		var texture := ImageTexture.create_from_image(type_badge_image(mod_id, info, is_move))
		_menu_overrides[symbol] = texture

static func type_badge_image(mod_id: String, info: Dictionary, is_move: bool) -> Image:
	var symbol := "moveDescription_type_fire" if is_move else "menus_minionType_fire"
	var dimensions := _size_of(symbol, Vector2i(110, 20) if is_move else Vector2i(80, 20))
	var field := "move_badge" if is_move else "badge"
	var image := read_image(mod_id, String(info.get(field, "")))
	if image != null: return fit_image(image, dimensions)
	var color: Color = info.color
	var label_color := Color.from_string(String(info.get("label_color", "")), automatic_badge_label(color))
	return _badge(symbol, dimensions, color, String(info.name).to_upper(), label_color, is_move)

static func automatic_badge_label(color: Color) -> Color:
	if color.get_luminance() < 0.21:
		if color.s < 0.1: return color.lerp(Color.WHITE, 0.68)
		return Color.from_hsv(color.h, clampf(color.s * 0.62, 0.34, 0.68), 0.94)
	return color.darkened(0.68)

static func read_image(mod_id: String, relative: String) -> Image:
	if relative.is_empty(): return null
	var image := Image.new()
	var bytes := UserModRepository.read_file(mod_id, relative)
	return image if not bytes.is_empty() and image.load_png_from_buffer(bytes) == OK else null

static func move_icon_symbol(mod_id: String, file: String) -> String:
	return "usermod_move_%s_%s" % [mod_id, file.sha256_text().left(16)]

static func install_move_icon(mod_id: String, file: String) -> void:
	var symbol := move_icon_symbol(mod_id, file)
	if _menu_overrides.has(symbol): return
	var image := read_image(mod_id, file)
	if image == null: return
	var texture := ImageTexture.create_from_image(fit_image(image, Vector2i(53, 51)))
	texture.take_over_path("res://content/base/art/battle/%s.png" % symbol)
	_menu_overrides[symbol] = texture

static func fit_image(image: Image, dimensions: Vector2i) -> Image:
	if image.get_size() == dimensions: return image
	image.convert(Image.FORMAT_RGBA8)
	var factor := minf(float(dimensions.x) / image.get_width(), float(dimensions.y) / image.get_height())
	var scaled := Vector2i((Vector2(image.get_size()) * factor).round()).max(Vector2i.ONE)
	image.resize(scaled.x, scaled.y, Image.INTERPOLATE_LANCZOS)
	var result := Image.create_empty(dimensions.x, dimensions.y, false, Image.FORMAT_RGBA8)
	result.blit_rect(image, Rect2i(Vector2i.ZERO, scaled), (dimensions - scaled) / 2)
	return result

static func _size_of(symbol: String, fallback: Vector2i) -> Vector2i:
	var path := String(_symbol_paths().get(symbol, ""))
	var texture := load(path) as Texture2D if not path.is_empty() else null
	return Vector2i(texture.get_size()) if texture != null else fallback

static var _paths: Dictionary = {}
static func _symbol_paths() -> Dictionary:
	if _paths.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SourceMenuArt.SYMBOLS_PATH))
		if parsed is Dictionary: _paths = parsed
	return _paths

static func _badge(symbol: String, dimensions: Vector2i, color: Color, text: String, label_color: Color, fading: bool) -> Image:
	var image := _badge_plate(symbol, dimensions, color, fading)
	var max_width := dimensions.x - (21.0 if fading else 14.0)
	var font_size := 20 if fading else 24
	var max_height := 11.0 if fading else 14.0
	var ink := _glyph_bounds(text, font_size * BADGE_TEXT_SCALE)
	while font_size > 7 and (ink.size.y > max_height or ink.size.x * 0.63 > max_width):
		font_size -= 1
		ink = _glyph_bounds(text, font_size * BADGE_TEXT_SCALE)
	var x_scale := minf(0.84, max_width / maxf(1.0, ink.size.x))
	var width := ink.size.x * x_scale
	var left := dimensions.x - width - 6.0 if fading else (dimensions.x - width) * 0.5
	var origin := Vector2(left - ink.position.x * x_scale, (dimensions.y - ink.size.y) * 0.5 - ink.position.y)
	_draw_text(image, text, font_size * BADGE_TEXT_SCALE, origin, label_color, x_scale)
	return image

static func _badge_plate(symbol: String, dimensions: Vector2i, color: Color, fading: bool) -> Image:
	const OUTLINE := Color8(25, 30, 37)
	# The recovered Fire plate provides the bezel, shine and transparency.
	# Sample an unlettered part of the same row to clear its baked-in label.
	var source_path := String(_symbol_paths().get(symbol, ""))
	var texture := load(source_path) as Texture2D if not source_path.is_empty() else null
	var source := texture.get_image() if texture != null else null
	var plate := Image.create_empty(dimensions.x, dimensions.y, false, Image.FORMAT_RGBA8)
	if source == null or source.get_size() != dimensions:
		plate.fill(color)
		return plate
	if source.is_compressed(): source.decompress()
	var dark_ink := color.get_luminance() >= 0.21
	for y in dimensions.y:
		for x in dimensions.x:
			var sample := source.get_pixel(x, y)
			if fading:
				var opacity := source.get_pixel(x, 16).a if y >= 4 and y < 16 else sample.a
				# Light plates retain enough color under the dark lettering
				# at the start of long labels, while the left edge still fades.
				if dark_ink: opacity = 1.0 - (1.0 - opacity) * (1.0 - opacity)
				plate.set_pixel(x, y, Color(color, opacity))
				continue
			if sample.a <= 0.0: continue
			if x >= 19 and x < dimensions.x - 19 and y >= 7 and y <= 17:
				sample = source.get_pixel(10, y)
			var shade := sample.r / (216.0 / 255.0)
			var painted := OUTLINE.lerp(color, shade) if shade <= 1.0 else color.lerp(Color.WHITE, minf(0.19, (shade - 1.0) * 0.85))
			if sample.is_equal_approx(OUTLINE): painted = OUTLINE
			plate.set_pixel(x, y, Color(painted, sample.a))
	return plate

static func _badge_font_rid() -> RID:
	if _badge_font == null:
		_badge_font = FontVariation.new()
		_badge_font.base_font = FONT
		_badge_font.variation_embolden = 1.35
	return _badge_font.get_rids()[0]

static func _glyph_bounds(text: String, font_size: int) -> Rect2:
	var server := TextServerManager.get_primary_interface()
	var rid := _badge_font_rid()
	var size := Vector2i(font_size, 0)
	var pen := Vector2(0, server.font_get_ascent(rid, font_size))
	var bounds := Rect2()
	for character in text:
		var glyph := server.font_get_glyph_index(rid, font_size, character.unicode_at(0), 0)
		server.font_render_glyph(rid, size, glyph)
		var rect := Rect2(pen + server.font_get_glyph_offset(rid, size, glyph), server.font_get_glyph_size(rid, size, glyph))
		if rect.has_area(): bounds = bounds.merge(rect) if bounds.has_area() else rect
		pen.x += server.font_get_glyph_advance(rid, font_size, glyph).x + BADGE_LETTER_SPACING
	return Rect2(bounds.position / BADGE_TEXT_SCALE, bounds.size / BADGE_TEXT_SCALE)

## Blits glyphs from the font's rasterized cache. This works without a
## rendering viewport, so badges exist before any scene is drawn (and headless).
static func _draw_text(image: Image, text: String, font_size: int, origin: Vector2, color: Color, x_scale: float) -> void:
	var server := TextServerManager.get_primary_interface()
	var rid := _badge_font_rid()
	var size := Vector2i(font_size, 0)
	var pen := Vector2(0, server.font_get_ascent(rid, font_size))
	var mask := Image.create_empty(image.get_width() * BADGE_TEXT_SCALE, image.get_height() * BADGE_TEXT_SCALE, false, Image.FORMAT_L8)
	var mask_bounds := Rect2i(Vector2i.ZERO, mask.get_size())
	var scaled_origin := origin * BADGE_TEXT_SCALE
	for character in text:
		var glyph := server.font_get_glyph_index(rid, font_size, character.unicode_at(0), 0)
		server.font_render_glyph(rid, size, glyph)
		var uv := server.font_get_glyph_uv_rect(rid, size, glyph)
		if uv.size.x > 0.0 and uv.size.y > 0.0:
			var atlas := server.font_get_texture_image(rid, size, server.font_get_glyph_texture_idx(rid, size, glyph))
			if atlas != null:
				if atlas.is_compressed(): atlas.decompress()
				var offset := server.font_get_glyph_offset(rid, size, glyph)
				var glyph_size := server.font_get_glyph_size(rid, size, glyph)
				var scale := glyph_size / uv.size
				for v in int(uv.size.y):
					for u in int(uv.size.x):
						var coverage := atlas.get_pixel(int(uv.position.x) + u, int(uv.position.y) + v).a
						if coverage <= 0.0: continue
						var target := Vector2i((scaled_origin + (pen + offset + Vector2(u, v) * scale) * Vector2(x_scale, 1.0)).round())
						if not mask_bounds.has_point(target): continue
						if coverage > mask.get_pixelv(target).r:
							mask.set_pixelv(target, Color(coverage, coverage, coverage))
		pen.x += server.font_get_glyph_advance(rid, font_size, glyph).x + BADGE_LETTER_SPACING
	mask.resize(image.get_width(), image.get_height(), Image.INTERPOLATE_LANCZOS)
	for y in image.get_height():
		for x in image.get_width():
			var coverage := mask.get_pixel(x, y).r * color.a
			if coverage <= 0.0: continue
			var under := image.get_pixel(x, y)
			var alpha := coverage + under.a * (1.0 - coverage)
			image.set_pixel(x, y, Color(under.lerp(color, coverage / alpha), alpha))
