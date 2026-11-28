class_name MinionPaletteService
extends RefCounted

# Appearance-only registry/prototype. No rarity rolls or save mutation here.
const REGISTRY_PATH := "res://content/base/palettes/shiny_palettes.json"
const SHADER := preload("res://src/presentation/shaders/minion_palette.gdshader")
static var _registry: Dictionary = {}

static func registry() -> Dictionary:
	if _registry.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY_PATH))
		if parsed is Dictionary: _registry = parsed
	return _registry

static func line_id(definition_id: StringName, catalog: ContentCatalog) -> StringName:
	var members: Dictionary = registry().get("members", {})
	if members.has(String(definition_id)): return StringName(members[String(definition_id)])
	# New authored models need no replacement sprite or hand-authored palette.
	# Follow the catalog's evolution links back to a stable family root.
	if catalog == null or not catalog.ensure_index().is_empty(): return definition_id
	var current := definition_id
	var visited: Dictionary = {}
	while not visited.has(current):
		visited[current] = true
		var parent := &""
		for definition in catalog._by_id.values():
			if definition is MinionDefinition and definition.evolution_id == current:
				parent = definition.id
				break
		if parent.is_empty(): return current
		current = parent
	return definition_id

static func palette(definition_id: StringName, catalog: ContentCatalog = null) -> Dictionary:
	var root_id := line_id(definition_id, catalog)
	var choice: Dictionary = registry().get("lines", {}).get(String(root_id), {})
	if not choice.is_empty():
		return {"line_id": root_id, "palette_name": choice.palette_name, "parameters": choice.parameters.duplicate(true), "procedural": false}
	# Stable fallback: future evolution stages share their root's hue transform.
	var seed := absi(String(root_id).hash())
	return {"line_id": root_id, "palette_name": "Procedural Variant", "procedural": true, "parameters": {
		"hue_shift": 0.18 + float(seed % 640) / 1000.0,
		"source_hue": -1.0, "hue_width": 0.5, "saturation_scale": 1.0,
		"value_scale": 1.0, "minimum_saturation": 0.12, "minimum_value": 0.10,
	}}

static func custom_palette_parameters(shiny: Dictionary) -> Dictionary:
	return {
		"hue_shift": clampf(float(shiny.get("hue_shift", 0.5)), 0.0, 1.0),
		"saturation_scale": clampf(float(shiny.get("saturation", 1.0)), 0.0, 2.0),
		"value_scale": clampf(float(shiny.get("value", 1.0)), 0.0, 2.0),
		"minimum_saturation": 0.02,
		"neutral_tint_strength": clampf(float(shiny.get("neutral_tint", 0.0)), 0.0, 1.0),
	}

static func shiny_texture(definition: MinionDefinition, fallback: Texture2D) -> Texture2D:
	var sprite_name := String(definition.shiny_appearance.get("sprite_name", "")) if definition != null else ""
	var path := UserModAssets.MINION_ART % sprite_name
	return load(path) as Texture2D if not sprite_name.is_empty() and ResourceLoader.exists(path) else fallback

static func make_material(definition_id: StringName, catalog: ContentCatalog = null, saved_line: StringName = &"") -> ShaderMaterial:
	var definition := catalog.get_definition(definition_id) as MinionDefinition if catalog != null else null
	if definition != null:
		if shiny_texture(definition, null) != null: return null
		if definition.shiny_appearance.has("palette"):
			return make_material_from_parameters(definition.shiny_appearance.palette)
	return make_material_for_line(saved_line if not saved_line.is_empty() else line_id(definition_id, catalog))

static func texture_for_definition(definition_id: StringName) -> Texture2D:
	var data := registry()
	var root_id := String(data.get("members", {}).get(String(definition_id), ""))
	for stage in data.get("lines", {}).get(root_id, {}).get("stages", []):
		if String(stage.id) == String(definition_id):
			return load("res://" + String(stage.texture)) as Texture2D
	return null

static func make_material_for_owned(owned: OwnedMinionState, catalog: ContentCatalog = null) -> ShaderMaterial:
	return make_material(owned.definition_id, catalog, owned.shiny_line_id)

static func make_material_for_line(root_id: StringName) -> ShaderMaterial:
	return make_material_from_parameters(palette(root_id).parameters)

static func make_material_from_parameters(parameters: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	for parameter in parameters:
		material.set_shader_parameter(parameter, parameters[parameter])
	return material
