class_name CampaignRoomView
extends Node2D

## A source-driven exploration viewport. The owner should call configure(), then
## handle transition_requested / interaction_requested in its campaign flow.
signal transition_requested(exit_data: Dictionary)
signal interaction_requested(interaction: Dictionary)
signal puzzle_lights_changed(room_id: StringName, lights: Array[String])

const COLL_RECT_BASE_SIZE := Vector2(100.0, 50.0)
const PLAYER_COLLISION_SIZE := Vector2(45.0, 25.0)
const PLAYER_COLLISION_TOP_LEFT := Vector2(14.0, 70.0)
const TRANSITION_MARKER_BASE_SIZE := Vector2(67.0, 67.0)
const BUTTON_ZONE_BASE_SIZE := Vector2(100.0, 100.0)
const SOURCE_MOVEMENT_STEP := 11.0
const SOURCE_MOVEMENT_TICK := 1.0 / 30.0
const LOBBY_TITAN_SLOT := 1000
const STANDARD_TOWER_FLOOR_COUNT := 31 # StaticData.NUM_OF_FLOORS_IN_THE_STANDARD_TOWER
const ROOM_ART_DIRECTORY := "res://content/base/art/rooms/"
const ROOM_DEPTH_REFERENCE := preload("res://content/base/room_payloads/floor_1_room_a_payload.tres")
const ACTION_INDICATOR := preload("res://src/presentation/source_action_indicator.gd")
const REMOTE_AVATAR := preload("res://src/presentation/remote_player_avatar.gd")
const LOBBY_ROOM_ID := &"base:room/main_tower_lobby"
## Multiplayer arena: the lobby's right-hand side door (the unused Ice Floor
## entrance). The zone starts at x 2985, just past the wall line (x 2970) and
## inside the door frame (x 2966-3016), and spans the whole open stretch of
## that wall (y 1035-1368), so it fires on stepping into the doorway and never
## from the room in front of it.
const ARENA_ZONE_CENTER := Vector2(3020.0, 1201.0)
const ARENA_ZONE_HALF_EXTENTS := Vector2(35.0, 167.0)

var room: RoomDefinition
var _world: Node2D
var _art: Node2D
var _foreground_art: Node2D
var _collision: StaticBody2D
var _trigger_root: Node2D
var _player: CharacterBody2D
var _player_sprite: AnimatedSprite2D
var _camera: Camera2D
var _title: Label
var _prompt: Control
var _touch_controls: AndroidRoomControls
var _player_gender: StringName = &"male"
var _facing_pose: StringName = &"front"
var _facing_left := false
var _walking := false
var _remote_avatars: Dictionary = {}
var _local_name_tag: Label
var _movement_accumulator := 0.0
var _nearby_interactions: Array[Dictionary] = []
var _room_interactions: Array[Dictionary] = []
var _room_transitions: Array[Dictionary] = []
var _interaction_zones: Dictionary = {}
var _speech_bubble_positions: Dictionary = {}
var _height_layer_pairs: Array[Dictionary] = []
var _egg_sprites_by_slot: Dictionary = {}
var _xray_labels: Dictionary = {}
var _no_clip := false
var _last_solid_position := Vector2.ZERO
var _sinking_egg_slots: Dictionary = {}
var _chest_sprites_by_id: Dictionary = {}
var _automatic_contact_ids: Dictionary = {}
var _transition_locked := false
var _arrival_contact_guards: Dictionary = {}
var _last_transition_free_position := Vector2.ZERO
var _movement_press_order: Array[StringName] = []
var _controls_enabled := true
var _campaign_context: Dictionary = {}
var _ambient_emitters: Array[Dictionary] = []
var _puzzle_tiles: Array[Dictionary] = []
var _puzzle_sensors: Array[Dictionary] = []
var _puzzle_plate_keys := PackedStringArray()
var _puzzle_lights: Array[String] = []
var _puzzle_plate_sprites: Dictionary = {}
var _puzzle_door_labels: Array[Label] = []
var _puzzle_mode := "standard"
var _puzzle_start := Vector2.ZERO
var _puzzle_spawn_id := &""
var _puzzle_force := Vector2.ZERO
var _puzzle_distance_left := 0.0
var _puzzle_arrow_chain: Dictionary = {}
var _puzzle_last_step := Vector2.ZERO
var _puzzle_last_tile := -1
var _puzzle_jump_ticks := 0
var _puzzle_jump_start := Vector2.ZERO
const PUZZLE_JUMP_TICKS := 14

## Configure from a room resource and the already-resolved source-space spawn.
## `spawn_position` is in the original Flash level's top-left-origin coordinates.
func configure(room_definition: RoomDefinition, spawn_id: StringName, spawn_position: Vector2, character: Dictionary = {}, campaign_context: Dictionary = {}) -> bool:
	if room_definition == null:
		push_error("CampaignRoomView requires a RoomDefinition")
		return false
	var payload := room_definition.ensure_payload(ROOM_DEPTH_REFERENCE.source_height_thresholds)
	if payload == null or payload.dimensions.x <= 0.0 or payload.dimensions.y <= 0.0:
		push_error("CampaignRoomView received an invalid RoomPayloadDefinition")
		return false
	_create_hud()
	_prompt.reset_contact()
	room = room_definition
	_campaign_context = campaign_context.duplicate(true)
	_clear_world()
	_nearby_interactions.clear()
	_room_interactions.clear()
	_room_transitions.clear()
	_arrival_contact_guards.clear()
	_interaction_zones.clear()
	_speech_bubble_positions.clear()
	_height_layer_pairs.clear()
	_egg_sprites_by_slot.clear()
	_xray_labels.clear()
	_no_clip = false
	_last_solid_position = spawn_position
	_sinking_egg_slots.clear()
	_chest_sprites_by_id.clear()
	_automatic_contact_ids.clear()
	_configure_puzzle(payload.objects, spawn_id, spawn_position)
	_build_world(payload, character, _campaign_context)
	_build_collisions(payload)
	_build_transition_triggers(payload)
	_build_interaction_triggers(payload)
	_player.position = spawn_position
	_last_transition_free_position = spawn_position
	_movement_press_order.clear()
	_guard_overlapping_transitions()
	_apply_spawn_facing(spawn_id)
	if not String(_campaign_context.get("restore_facing", "")).is_empty():
		restore_player_facing(StringName(_campaign_context.restore_facing))
	_update_height_layers()
	_refresh_nearby_interactions(false)
	_camera.limit_left = 0
	_camera.limit_top = 0
	_camera.limit_right = ceili(payload.dimensions.x)
	_camera.limit_bottom = ceili(payload.dimensions.y)
	if room.id == CustomFloorBuilder.HALL_ID or not room.custom_floor_id.is_empty():
		_camera.offset = Vector2.ZERO
		_camera.position.x = CustomFloorBuilder.PLAYER_FEET.x
	_title.text = room_definition.display_name
	_title.visible = false
	_prompt.visible = false
	_transition_locked = false
	# The ID remains available for callers/debugging without guessing from position.
	_player.set_meta("spawn_id", spawn_id)
	set_meta("spawn_id", spawn_id)
	_player.set_meta("gender", String(character.get("gender", "male")).to_lower())
	return true

func _configure_puzzle(objects: Array, spawn_id: StringName, spawn_position: Vector2) -> void:
	_clear_puzzle_motion()
	_puzzle_tiles.clear()
	_puzzle_sensors.clear()
	_puzzle_plate_sprites.clear()
	_puzzle_door_labels.clear()
	_puzzle_mode = String(_campaign_context.get("tower_mode", "standard"))
	_puzzle_spawn_id = &"start" if room.spawn_positions.has("start") else spawn_id
	_puzzle_start = room.spawn_positions.get(String(_puzzle_spawn_id), spawn_position)
	_puzzle_plate_keys = RoomPuzzleTile.light_keys(objects, _puzzle_mode)
	_puzzle_lights.clear()
	var saved: Array = _campaign_context.get("room_state", {}).get(RoomPuzzleTile.light_progress_key(_puzzle_mode), [])
	for plate in _puzzle_plate_keys:
		if plate in saved: _puzzle_lights.append(plate)
	for attributes in objects:
		var kind := RoomPuzzleTile.kind(String(attributes.get("spriteName", "")))
		if kind.is_empty() or kind == "crate" or not RoomPuzzleTile.active_in_mode(attributes, _puzzle_mode): continue
		var contact := RoomPuzzleTile.contact(attributes)
		if kind in ["light", "reset"]:
			if kind == "light": contact["key"] = RoomPuzzleTile.light_key(attributes)
			_puzzle_sensors.append(contact)
		else:
			_puzzle_tiles.append(contact)

func _clear_puzzle_motion() -> void:
	_puzzle_force = Vector2.ZERO
	_puzzle_distance_left = 0.0
	_puzzle_arrow_chain.clear()
	_puzzle_last_step = Vector2.ZERO
	_puzzle_last_tile = -1
	_puzzle_jump_ticks = 0

func safe_save_position() -> Vector2:
	return _last_solid_position if _no_clip else player_position()

func set_debug_exploration(no_clip: bool, egg_names: Dictionary) -> void:
	if _no_clip and not no_clip:
		_player.position = _last_solid_position
		_guard_overlapping_transitions()
	elif no_clip and not _no_clip:
		_player.position = player_position()
		_last_solid_position = _player.position
		_clear_puzzle_motion()
	_no_clip = no_clip
	for label in _xray_labels.values(): label.queue_free()
	_xray_labels.clear()
	for interaction in _room_interactions:
		if interaction.kind != &"egg_pick": continue
		var slot := int(interaction.get("source_zone_id", -1))
		if not egg_names.has(slot): continue
		var center: Vector2 = interaction._zone_center
		var label := _add_world_label(String(egg_names[slot]), center - Vector2(0, 65), Color8(255, 236, 147))
		label.add_theme_font_size_override("font_size", 13)
		_xray_labels[slot] = label

func player_position() -> Vector2:
	if _puzzle_jump_ticks > 0: return _puzzle_jump_start
	return _player.position if _player != null else Vector2.ZERO

func player_facing() -> StringName:
	if _facing_pose == &"back":
		return &"up"
	if _facing_pose == &"side":
		return &"left" if _facing_left else &"right"
	return &"down"

## Pose snapshot sent to other players (see NetSession.update_local_presence).
func player_presence() -> Dictionary:
	return {"pose": String(_facing_pose), "walking": _walking and _controls_enabled, "left": _facing_left}

## Re-arm exits after the shell declined a transition (multiplayer guests).
func release_transition_lock() -> void:
	_guard_overlapping_transitions()
	_transition_locked = false

## A declined exit must not become a walk-through hole. Restore the last
## position outside the portal, so approaching it again asks again normally.
func cancel_pending_transition() -> void:
	_player.position = _last_transition_free_position
	_transition_locked = false
	_update_height_layers()
	_refresh_nearby_interactions(false)

## Do not reactivate an arrival portal (or a cancelled exit) until the player
## has completely walked clear. A timer alone still traps slower players.
func _guard_overlapping_transitions() -> void:
	for transition in _room_transitions:
		var area := transition.area as Area2D
		if _transition_area_overlaps_player(area):
			_arrival_contact_guards[String(transition.exit.get("_contact_guard_id", ""))] = true

func _transition_area_overlaps_player(area: Area2D) -> bool:
	if not is_instance_valid(area) or _player == null: return false
	var shape := area.get_child(0) as CollisionShape2D
	var rectangle := shape.shape as RectangleShape2D
	return rectangle != null and _source_zone_overlaps_player(area.position, rectangle.size * 0.5, area.rotation)

func restore_player_facing(direction: StringName) -> void:
	match direction:
		&"up": _set_player_pose(&"back", false, false)
		&"down": _set_player_pose(&"front", false, false)
		&"left": _set_player_pose(&"side", false, true)
		&"right": _set_player_pose(&"side", false, false)

func player_screen_position() -> Vector2:
	return get_viewport().get_canvas_transform() * _player.global_position if _player != null else Vector2.ZERO

func update_campaign_progression(progression: Dictionary) -> void:
	_campaign_context["progression"] = progression.duplicate(true)
	# EggeryExitBlockade stops being solid once the hatchery choice is finished.
	# Update the live room as well as newly loaded rooms; eggs keep sinking here.
	if _collision != null:
		for shape in _collision.get_children():
			if shape is CollisionShape2D and bool(shape.get_meta("eggery_exit_blockade", false)):
				shape.set_deferred("disabled", int(progression.get("eggery_picks_remaining", 0)) <= 0)

func dialogue_layout_for_zone(zone_id: int) -> Dictionary:
	var bubble: Dictionary = _speech_bubble_positions.get(zone_id, {})
	if bubble.is_empty():
		return {"position": Vector2(226.0, 420.0), "scale": Vector2.ONE}
	var world_position: Vector2 = _world.to_global(bubble.position)
	return {"position": get_viewport().get_canvas_transform() * world_position, "scale": bubble.scale}

func _ready() -> void:
	_create_hud()

func _process(_delta: float) -> void:
	_sync_remote_avatars()

func _sync_remote_avatars() -> void:
	var net: Node = get_node_or_null("/root/NetSession")
	var active: bool = net != null and net.is_active() and room != null and _world != null
	if is_instance_valid(_local_name_tag):
		_local_name_tag.visible = active
		if active:
			_local_name_tag.text = net.local_name
			_local_name_tag.add_theme_color_override("font_color", net.player_color(net.local_peer_id()))
	var seen: Dictionary = {}
	if active:
		for peer_id in net.other_player_ids():
			var presence: Dictionary = net.presence_of(peer_id)
			if presence.is_empty() or presence.room != room.id:
				continue
			seen[peer_id] = true
			var avatar = _remote_avatars.get(peer_id)
			if not is_instance_valid(avatar):
				avatar = REMOTE_AVATAR.new()
				avatar.name = "RemotePlayer_%d" % peer_id
				_world.add_child(avatar)
				# Draw beside the local player: above floor art, below foreground.
				_world.move_child(avatar, _player.get_index())
				_remote_avatars[peer_id] = avatar
			var info: Dictionary = net.players.get(peer_id, {})
			avatar.configure(peer_id, net.player_name(peer_id), StringName(info.get("gender", "male")), net.player_color(peer_id))
			avatar.apply_presence(presence)
	for peer_id in _remote_avatars.keys():
		if not seen.has(peer_id):
			if is_instance_valid(_remote_avatars[peer_id]):
				_remote_avatars[peer_id].queue_free()
			_remote_avatars.erase(peer_id)

func _physics_process(delta: float) -> void:
	_update_ambient_sounds()
	if _player == null or not _controls_enabled:
		return
	_movement_accumulator += delta
	while _movement_accumulator >= SOURCE_MOVEMENT_TICK:
		_source_movement_tick()
		_movement_accumulator -= SOURCE_MOVEMENT_TICK

func _input(event: InputEvent) -> void:
	if not _controls_enabled or _transition_locked or event.is_echo(): return
	for direction in [&"left", &"right", &"up", &"down"]:
		var action := StringName("move_%s" % direction)
		if event.is_action_pressed(action):
			_movement_press_order.erase(direction)
			_movement_press_order.append(direction)

func _opposed_direction(first: StringName, second: StringName) -> StringName:
	for index in range(_movement_press_order.size() - 1, -1, -1):
		if _movement_press_order[index] in [first, second]: return _movement_press_order[index]
	return player_facing()

func _source_movement_tick() -> void:
	if _transition_locked:
		_set_player_pose(_facing_pose, false, _facing_left)
		return
	var left := _movement_pressed(&"move_left", KEY_A, KEY_LEFT)
	var right := _movement_pressed(&"move_right", KEY_D, KEY_RIGHT)
	var up := _movement_pressed(&"move_up", KEY_W, KEY_UP)
	var down := _movement_pressed(&"move_down", KEY_S, KEY_DOWN)
	var step_scale := 1.0
	if not _no_clip and (not _puzzle_tiles.is_empty() or not _puzzle_sensors.is_empty()):
		if _puzzle_jump_ticks == 0 and not _room_transitions.any(func(transition: Dictionary) -> bool: return _transition_area_overlaps_player(transition.area)):
			_last_transition_free_position = _player.position
		var requested := Vector2(int(right) - int(left), int(down) - int(up))
		if _puzzle_movement_tick(requested): return
		if _puzzle_last_tile >= 0 and _puzzle_tiles[_puzzle_last_tile].kind == "slow": step_scale = 0.45
	# Opposing keys still stop movement, but neither direction gets a fixed
	# left/up priority: face the most recently pressed key in that pair.
	if left and right:
		restore_player_facing(_opposed_direction(&"left", &"right"))
		return
	if up and down:
		restore_player_facing(_opposed_direction(&"up", &"down"))
		return
	# Keep a rollback point before stepping into an exit confirmation. Arrival
	# portals retain their separate walk-clear guards for teleport safety.
	if not _room_transitions.any(func(transition: Dictionary) -> bool: return _transition_area_overlaps_player(transition.area)):
		_last_transition_free_position = _player.position
	var moving := left or right or up or down
	var upgrades: Dictionary = _campaign_context.get("progression", {}).get("star_upgrades", {})
	var movement_step := SOURCE_MOVEMENT_STEP * step_scale * (1.0 + 0.1 * maxi(0, int(upgrades.get("movement_speed", 0))))
	# Source order is horizontal first, then vertical; diagonals are not normalized.
	if left and _try_move_axis(Vector2(-movement_step, 0.0)): return
	if right and _try_move_axis(Vector2(movement_step, 0.0)): return
	if up and _try_move_axis(Vector2(0.0, -movement_step)): return
	if down and _try_move_axis(Vector2(0.0, movement_step)): return
	# MainChar has only front/back/side walk cycles. Apply one pose after both
	# axes move; the old two-pose sequence restarted/overwrote the first cycle.
	if down:
		_set_player_pose(&"front", true, false)
	elif up:
		_set_player_pose(&"back", true, false)
	elif left:
		_set_player_pose(&"side", true, true)
	elif right:
		_set_player_pose(&"side", true, false)
	else:
		_set_player_pose(_facing_pose, false, _facing_left)
	_update_height_layers()
	_refresh_nearby_interactions()
	if moving:
		_check_transition_contacts()

func _puzzle_tile_at(feet: Vector2) -> int:
	for index in range(_puzzle_tiles.size() - 1, -1, -1):
		if RoomPuzzleTile.contains(_puzzle_tiles[index], feet): return index
	return -1

func _puzzle_is_pit(feet: Vector2) -> bool:
	var index := _puzzle_tile_at(feet)
	return index >= 0 and _puzzle_tiles[index].kind == "pit"

## Arrow movement persists across ordinary floor until stopped by a wall or
## a brake tile. Ice coasts in the entry direction only until it leaves ice.
func _puzzle_movement_tick(requested: Vector2) -> bool:
	var feet := _player.position + CustomFloorBuilder.PLAYER_FEET
	var tile_index := _puzzle_tile_at(feet)
	var kind := String(_puzzle_tiles[tile_index].kind) if tile_index >= 0 else ""
	var force := _puzzle_force
	var airborne := _puzzle_jump_ticks > 0
	var velocity := force
	if not airborne:
		if _touch_puzzle_sensors(feet, feet): return true
		var can_launch := tile_index != _puzzle_last_tile
		if kind == "jump" and not can_launch:
			var direction: Vector2 = _puzzle_tiles[tile_index].direction
			can_launch = requested.dot(direction) > 0.0 and _puzzle_last_step.dot(direction) <= 0.0
		if kind == "slow":
			_puzzle_force = Vector2.ZERO
			_puzzle_distance_left = 0.0
			_puzzle_arrow_chain.clear()
			velocity = Vector2.ZERO
		elif can_launch and kind in RoomPuzzleTile.DIRECTIONAL:
			_puzzle_force = _puzzle_tiles[tile_index].direction
			_puzzle_distance_left = float(_puzzle_tiles[tile_index].travel_tiles) * 64.0
			velocity = _puzzle_force
			if kind == "jump":
				_puzzle_arrow_chain.clear()
				_puzzle_jump_start = _player.position
				_puzzle_jump_ticks = PUZZLE_JUMP_TICKS
				airborne = true
			elif _puzzle_arrow_chain.has(tile_index):
				# A loop in an authored room must give movement back to the player.
				_puzzle_arrow_chain.clear()
				_puzzle_force = Vector2.ZERO
				_puzzle_distance_left = 0.0
				velocity = Vector2.ZERO
			else:
				_puzzle_arrow_chain[tile_index] = true
		elif kind == "ice" and velocity == Vector2.ZERO:
			velocity = _puzzle_last_step
		if kind == "ice" and velocity == Vector2.ZERO and requested != Vector2.ZERO:
			velocity = requested
	_puzzle_last_tile = tile_index
	if velocity == Vector2.ZERO:
		_puzzle_arrow_chain.clear()
		if requested != Vector2.ZERO: _puzzle_last_step = requested
		return false
	var before := _player.position
	var distance := 16.0 if airborne else SOURCE_MOVEMENT_STEP
	if _puzzle_distance_left > 0.0: distance = minf(distance, _puzzle_distance_left)
	if velocity.x != 0 and _try_move_axis(Vector2(velocity.x * distance, 0), airborne): return true
	if velocity.y != 0 and _try_move_axis(Vector2(0, velocity.y * distance), airborne): return true
	if airborne:
		_puzzle_jump_ticks = _puzzle_jump_ticks - 1 if before != _player.position else 0
		if _puzzle_jump_ticks == 0:
			if _puzzle_is_pit(_player.position + CustomFloorBuilder.PLAYER_FEET):
				_player.position = _puzzle_jump_start
			_puzzle_force = Vector2.ZERO
			var landing := _player.position + CustomFloorBuilder.PLAYER_FEET
			if _touch_puzzle_sensors(landing, landing): return true
	elif before == _player.position:
		_puzzle_force = Vector2.ZERO
		_puzzle_distance_left = 0.0
		_puzzle_arrow_chain.clear()
	elif _puzzle_distance_left > 0.0:
		_puzzle_distance_left -= distance
		if _puzzle_distance_left <= 0.0: _puzzle_force = Vector2.ZERO
	_puzzle_last_step = velocity if airborne or before != _player.position else Vector2.ZERO
	if velocity.y != 0:
		_set_player_pose(&"front" if velocity.y > 0 else &"back", true, false)
	else:
		_set_player_pose(&"side", true, velocity.x < 0)
	if _puzzle_jump_ticks > 0:
		_player_sprite.position.y -= sin(PI * float(_puzzle_jump_ticks) / PUZZLE_JUMP_TICKS) * 43.0
	_update_height_layers()
	if _puzzle_jump_ticks == 0:
		_refresh_nearby_interactions()
		_check_transition_contacts()
	return true

## True when a reset tile has interrupted a movement step.
func _touch_puzzle_sensors(from: Vector2, to: Vector2) -> bool:
	var lights_changed := false
	for tile in _puzzle_sensors:
		if tile.kind == "light" and tile.key in _puzzle_lights: continue
		if not RoomPuzzleTile.crossed(tile, from, to): continue
		if tile.kind == "reset":
			if not _puzzle_lights.is_empty():
				_puzzle_lights.clear()
				_puzzle_lighting_changed()
			_player.position = _puzzle_start
			_last_transition_free_position = _puzzle_start
			_clear_puzzle_motion()
			_apply_spawn_facing(_puzzle_spawn_id)
			_set_player_pose(_facing_pose, false, _facing_left)
			_guard_overlapping_transitions()
			_update_height_layers()
			_refresh_nearby_interactions(false)
			return true
		_puzzle_lights.append(tile.key)
		lights_changed = true
	if lights_changed: _puzzle_lighting_changed()
	return false

func _puzzle_lighting_changed() -> void:
	for key in _puzzle_plate_sprites:
		for sprite in _puzzle_plate_sprites[key]:
			sprite.texture = RoomPuzzleTile.texture("light", key in _puzzle_lights)
	for label in _puzzle_door_labels:
		label.text = _puzzle_door_status()
	puzzle_lights_changed.emit(room.id, _puzzle_lights.duplicate())

func _puzzle_door_status() -> String:
	return "Plates %d/%d" % [_puzzle_lights.size(), _puzzle_plate_keys.size()]

func _apply_spawn_facing(spawn_id: StringName) -> void:
	var direction := String(room.spawn_directions.get(String(spawn_id), ""))
	match direction:
		"up": _set_player_pose(&"back", false, false)
		"down": _set_player_pose(&"front", false, false)
		"left": _set_player_pose(&"side", false, true)
		"right": _set_player_pose(&"side", false, false)

func _movement_pressed(action: StringName, primary_key: Key, secondary_key: Key) -> bool:
	return Input.is_action_pressed(action) or Input.is_key_pressed(primary_key) or Input.is_key_pressed(secondary_key)

## Returns true if the step touched a reset tile and aborted the current tick.
func _try_move_axis(displacement: Vector2, airborne: bool = false) -> bool:
	if not _controls_enabled:
		return false
	if _no_clip:
		var feet := CustomFloorBuilder.PLAYER_FEET
		var bounds := room.payload.dimensions
		_player.position = (_player.position + feet + displacement).clamp(Vector2(22.5, 12.5), bounds - Vector2(22.5, 12.5)) - feet
		if not _player.test_move(_player.transform, Vector2.ZERO, null, 0.08, true) and not _puzzle_is_pit(_player.position + feet):
			_last_solid_position = _player.position
		return false
	if not airborne and not _puzzle_tiles.is_empty():
		var feet := _player.position + CustomFloorBuilder.PLAYER_FEET
		var steps := maxi(1, ceili(displacement.length() / 3.0))
		for index in range(1, steps + 1):
			if _puzzle_is_pit(feet + displacement * float(index) / steps): return false
	# The Flash controller advanced an axis, tested its wall box, then restored
	# that whole axis on overlap. A sweep preserves that rollback behavior.
	if not _player.test_move(_player.transform, displacement):
		var from := _player.position + CustomFloorBuilder.PLAYER_FEET
		_player.position += displacement
		return not airborne and _touch_puzzle_sensors(from, from + displacement)
	else:
		for shape in _collision.get_children():
			if shape is CollisionShape2D and not shape.disabled and (bool(shape.get_meta("eggery_exit_blockade", false)) or bool(shape.get_meta("courtyard_exit_blockade", false))):
				var rectangle := shape.shape as RectangleShape2D
				# Translate the wall back instead of advancing the blocked player.
				if _source_zone_overlaps_player(shape.position - displacement, rectangle.size * 0.5, shape.rotation):
					interaction_requested.emit({"kind": &"eggery_exit_blocked" if bool(shape.get_meta("eggery_exit_blockade", false)) else &"courtyard_exit_blocked"})
					return false
	return false

func _unhandled_input(event: InputEvent) -> void:
	# Space/Enter are the source actions; configured E remains an alternate.
	# Check the action as well as physical-key events with a zero keycode.
	if not event.is_action_pressed("interact") and not event.is_action_pressed("ui_accept") and not (event is InputEventKey and event.pressed and (event.keycode == KEY_E or event.physical_keycode == KEY_E)):
		return
	if _interact_with_nearby():
		get_viewport().set_input_as_handled()

func _interact_with_nearby() -> bool:
	if not _controls_enabled or _puzzle_jump_ticks > 0:
		return false
	# Space can arrive before physics has delivered an area's enter/exit
	# signal. Use the current source rectangle, not a stale overlap list.
	_refresh_nearby_interactions(false)
	if _nearby_interactions.is_empty():
		return false
	_nearby_interactions.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _player.position.distance_squared_to(a.position) < _player.position.distance_squared_to(b.position)
	)
	interaction_requested.emit(_nearby_interactions[0].interaction.duplicate(true))
	return true

func set_controls_enabled(enabled: bool) -> void:
	_controls_enabled = enabled
	if enabled:
		_refresh_nearby_interactions(false)
	if _prompt != null:
		_update_action_indicator()
	if not enabled:
		_movement_accumulator = 0.0
		if _player != null:
			_set_player_pose(_facing_pose, false, _facing_left)

func sink_egg(slot: int) -> Tween:
	if _xray_labels.has(slot):
		_xray_labels[slot].queue_free()
		_xray_labels.erase(slot)
	if _sinking_egg_slots.has(slot):
		return null
	var egg_sprites: Array = _egg_sprites_by_slot.get(slot, [])
	if egg_sprites.is_empty():
		return null
	_sinking_egg_slots[slot] = true
	# A selected egg becomes unusable immediately, while its source animation
	# continues. Keep the room alive: another egg may be inspected during it.
	for index in range(_room_interactions.size() - 1, -1, -1):
		var interaction: Dictionary = _room_interactions[index]
		if StringName(interaction.get("kind", "")) == &"egg_pick" and int(interaction.get("source_zone_id", -1)) == slot:
			_room_interactions.remove_at(index)
	_refresh_nearby_interactions(false)
	var is_titan := slot == LOBBY_TITAN_SLOT
	var distance := 330.0 if is_titan else 180.0
	var duration := 10.5 if is_titan else 5.5
	_play_room_source_sound("tower_eggsGoingIntoTheGround", 0.04 if is_titan else 0.02)
	var tween := create_tween()
	tween.set_parallel(true)
	for sprite_variant in egg_sprites:
		var sprite := sprite_variant as Sprite2D
		if sprite == null or not is_instance_valid(sprite):
			continue
		# Flash moves the egg in its layer's vertical axis, not the bitmap's
		# scaled/rotated local axis. The mask must remain at its authored position.
		var mask := sprite.get_parent() as Node2D
		var local_sink := mask.transform.basis_xform_inv(Vector2(0.0, distance))
		tween.tween_property(sprite, "position", sprite.position + local_sink, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for pair_index in range(_height_layer_pairs.size()):
		var pair: Dictionary = _height_layer_pairs[pair_index]
		if int(pair.get("egg_slot", -1)) != slot:
			continue
		var activation := float(pair.get("activation", 0.0))
		tween.tween_method(_set_height_layer_activation.bind(pair_index), activation, activation + distance, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return tween

func play_source_healstone(interaction_id: StringName) -> void:
	var stone_position := player_position()
	for index in range(_room_interactions.size() - 1, -1, -1):
		if StringName(_room_interactions[index].get("id", "")) == interaction_id:
			stone_position = _room_interactions[index].get("_zone_center", stone_position)
			_room_interactions.remove_at(index)
	# HealStone.m_hasHealed stays true until AddSprite on the next room load.
	# Consume only after the session has saved successfully; failed saves retry.
	_refresh_nearby_interactions(false)
	var stone: Sprite2D
	var closest_distance := INF
	for child in _art.get_children():
		if child is Sprite2D and String(child.get_meta("source_sprite_name", "")) == "generalRoom_healStone":
			var candidate := child as Sprite2D
			var distance := candidate.position.distance_squared_to(stone_position)
			if distance < closest_distance:
				closest_distance = distance
				stone = candidate
	if stone != null:
		var glow := _healing_sprite(stone, "generalRoom_healStone_glow", Vector2(-45, -42))
		if glow != null:
			var glow_tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			glow_tween.tween_property(glow, "modulate:a", 1.0, 0.4)
			glow_tween.tween_interval(0.2)
			glow_tween.tween_property(glow, "modulate:a", 0.0, 2.0)
			glow_tween.tween_callback(glow.queue_free)
	_play_room_source_sound("tower_healstone", 0.2)
	var crosses := _healing_sprite(_player, "generalRoom_healAnimation_crosses", Vector2.ZERO)
	if crosses != null:
		create_tween().tween_property(crosses, "position:y", -100.0, 2.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var cross_tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		cross_tween.tween_property(crosses, "modulate:a", 1.0, 0.4)
		cross_tween.tween_interval(0.2)
		cross_tween.tween_property(crosses, "modulate:a", 0.0, 2.0)
		cross_tween.tween_interval(0.1)
		cross_tween.tween_callback(crosses.queue_free)
	var healed := _healing_sprite(_player, "generalRoom_healAnimation_healed", Vector2(-6, -28))
	if healed != null:
		var healed_tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		healed_tween.tween_property(healed, "modulate:a", 1.0, 0.4)
		healed_tween.tween_interval(1.2)
		healed_tween.tween_property(healed, "modulate:a", 0.0, 1.0)
		healed_tween.tween_callback(healed.queue_free)

func _healing_sprite(parent: Node2D, symbol: String, at: Vector2) -> Sprite2D:
	var texture := SourceMenuArt.texture(symbol)
	if texture == null:
		push_warning("Missing source healing sprite: %s" % symbol)
		return null
	var sprite := Sprite2D.new()
	sprite.name = symbol
	sprite.texture = texture
	sprite.centered = false
	sprite.position = at
	sprite.modulate.a = 0.0
	if parent == _player:
		sprite.z_index = 2 # Above the player's AnimatedSprite2D, as in MainChar.
	parent.add_child(sprite)
	return sprite

func animate_source_chest_open(source_index: int, chest_kind: String) -> Tween:
	var chest_id := _chest_id(chest_kind, source_index)
	# GoldChest/GemChest mark themselves used immediately; their fade and the
	# player's pickup animation continue while exploration remains active.
	for index in range(_room_interactions.size() - 1, -1, -1):
		if String(_room_interactions[index].get("id", "")) == chest_id:
			_room_interactions.remove_at(index)
	for index in range(_nearby_interactions.size() - 1, -1, -1):
		if String(_nearby_interactions[index].interaction.get("id", "")) == chest_id:
			_nearby_interactions.remove_at(index)
	_automatic_contact_ids.erase(chest_id)
	var chest_area := _trigger_root.get_node_or_null("Interaction_%s" % chest_id) as Area2D
	if chest_area != null:
		chest_area.set_deferred("monitoring", false)
		chest_area.set_meta("claimed", true)
	var chest_sprites: Array = _chest_sprites_by_id.get(chest_id, [])
	if chest_sprites.is_empty():
		return null
	_play_room_source_sound("tower_openingChest", 0.5)
	_play_room_source_sound("tower_gemPickup" if chest_kind == "gem" else "tower_moneyPickup", 0.6 if chest_kind == "gem" else 1.0)
	var icon_path := "res://content/base/art/source_symbols/1275_Utilities.SpriteHandler_hud_inGame_gem.png" if chest_kind == "gem" else "res://content/base/art/source_symbols/1191_Utilities.SpriteHandler_hud_inGame_money.png"
	if ResourceLoader.exists(icon_path) and _player != null and _world != null:
		var icon_texture := load(icon_path) as Texture2D
		if icon_texture != null:
			var pickup := Sprite2D.new()
			pickup.name = "ChestPickup_%s" % chest_kind
			pickup.texture = icon_texture
			pickup.centered = false
			pickup.position = _player.position
			pickup.z_index = 10
			pickup.modulate.a = 0.0
			_world.add_child(pickup)
			var fade := create_tween()
			fade.tween_interval(0.2)
			fade.tween_property(pickup, "modulate:a", 1.0, 1.0)
			fade.tween_interval(0.5)
			fade.tween_property(pickup, "modulate:a", 0.0, 0.5)
			fade.finished.connect(pickup.queue_free)
			var rise := create_tween()
			rise.tween_interval(0.2)
			rise.tween_property(pickup, "position:y", pickup.position.y - 50.0, 1.0)
	var chest_tween := create_tween()
	chest_tween.set_parallel(true)
	for sprite_variant in chest_sprites:
		var sprite := sprite_variant as Sprite2D
		if sprite == null or not is_instance_valid(sprite):
			continue
		chest_tween.tween_property(sprite, "modulate:a", 0.0, 0.3)
	return chest_tween

func _set_height_layer_activation(value: float, pair_index: int) -> void:
	if pair_index < 0 or pair_index >= _height_layer_pairs.size():
		return
	var pair: Dictionary = _height_layer_pairs[pair_index]
	pair["activation"] = value
	_height_layer_pairs[pair_index] = pair

func animate_source_door_unlock(door: StringName) -> Tween:
	# Open the wall immediately after a successful save, without reloading the
	# room. VisualsForBossDoor/BossToEggeryDoorVisuals fade the locked art for 1s.
	for shape in _collision.get_children():
		if shape is CollisionShape2D and StringName(shape.get_meta("door_kind", "")) == door:
			shape.set_deferred("disabled", true)
	var interaction_kind := &"unlock_boss_door" if door == &"boss" else &"unlock_eggery_door"
	for index in range(_room_interactions.size() - 1, -1, -1):
		if StringName(_room_interactions[index].get("kind", "")) == interaction_kind:
			_room_interactions.remove_at(index)
	_refresh_nearby_interactions(false)
	_play_room_source_sound("tower_doorUnlock", 1.0)
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var found_overlay := false
	for sprite in _art.get_children():
		if sprite is Sprite2D and StringName(sprite.get_meta("door_kind", "")) == door:
			found_overlay = true
			tween.tween_property(sprite, "modulate:a", 0.0, 1.0)
	if not found_overlay:
		tween.tween_interval(1.0)
	return tween

func _play_room_source_sound(sound_id: String, volume: float) -> void:
	var sound_paths := {
		"tower_eggsGoingIntoTheGround": "res://content/base/audio/tower_eggsGoingIntoTheGround.mp3",
		"tower_openingChest": "res://content/base/audio/tower_openingChest.mp3",
		"tower_gemPickup": "res://content/base/audio/tower_gemPickup.mp3",
		"tower_moneyPickup": "res://content/base/audio/tower_moneyPickup.mp3",
		"tower_healstone": "res://content/base/audio/tower_healstone.mp3",
		"tower_doorUnlock": "res://content/base/audio/tower_doorUnlock.mp3",
	}
	var path := String(sound_paths.get(sound_id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.name = "RoomSound_%s" % sound_id
	player.bus = &"SFX"
	player.stream = stream
	player.volume_db = linear_to_db(maxf(volume, 0.0001))
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()

func _clear_world() -> void:
	_ambient_emitters.clear()
	if _world != null and is_instance_valid(_world):
		remove_child(_world)
		_world.queue_free()
	_remote_avatars.clear()
	_world = Node2D.new()
	_world.name = "World"
	_world.y_sort_enabled = false
	add_child(_world)
	_art = Node2D.new()
	_art.name = "SourceArt"
	_world.add_child(_art)
	_collision = StaticBody2D.new()
	_collision.name = "RoomCollision"
	_collision.collision_layer = 1
	_collision.collision_mask = 0
	_world.add_child(_collision)
	_trigger_root = Node2D.new()
	_trigger_root.name = "RoomTriggers"
	_world.add_child(_trigger_root)
	_player = CharacterBody2D.new()
	_player.name = "Player"
	_player.collision_layer = 1
	_player.collision_mask = 1
	_world.add_child(_player)
	_player.motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var body_shape := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = PLAYER_COLLISION_SIZE
	body_shape.shape = rectangle
	body_shape.position = PLAYER_COLLISION_TOP_LEFT + PLAYER_COLLISION_SIZE * 0.5
	_player.add_child(body_shape)
	_player_sprite = AnimatedSprite2D.new()
	_player_sprite.name = "CharacterSprite"
	_player.add_child(_player_sprite)
	_local_name_tag = REMOTE_AVATAR.make_name_tag()
	_local_name_tag.visible = false
	_player.add_child(_local_name_tag)
	_foreground_art = Node2D.new()
	_foreground_art.name = "SourceForegroundArt"
	_foreground_art.z_index = 2
	_world.add_child(_foreground_art)
	_camera = Camera2D.new()
	_camera.name = "RoomCamera"
	_camera.position_smoothing_enabled = false
	_camera.enabled = true
	# Source anchor: x=318,y=217.5 in a 700x525 viewport.
	_camera.offset = Vector2(32.0, 45.0)
	_player.add_child(_camera)

func _build_world(payload: Variant, character: Dictionary, campaign_context: Dictionary) -> void:
	var objects: Array = payload.objects
	var height_thresholds: Dictionary = payload.source_height_thresholds
	var progression: Dictionary = campaign_context.get("progression", {})
	var current_floor_index := int(progression.get("floor_index", room.minimap_metadata.get("floor_index", 0)))
	var expert_glow_enabled := current_floor_index >= STANDARD_TOWER_FLOOR_COUNT
	var taken_egg_slots: Array = progression.get("eggery_taken_slots", [])
	var claimed_chest_slots: Array = _campaign_context.get("room_state", {}).get("claimed_chest_slots", [])
	for index in range(objects.size()):
		var attributes: Dictionary = objects[index]
		var sprite_name := String(attributes.get("spriteName", "")).strip_edges()
		if not RoomPuzzleTile.active_in_mode(attributes, _puzzle_mode): continue
		if bool(attributes.get("puzzle_hidden", false)) and not RoomPuzzleTile.kind(sprite_name).is_empty(): continue
		if sprite_name == "sound3D_river":
			_add_ambient_sound("riverTrack", attributes, 650.0, 0.7)
			continue
		if sprite_name == "eggery_fireplace":
			_add_ambient_sound("tower_fireplace", attributes, 1000.0, 0.35)
		if _is_semantic_marker(sprite_name) or sprite_name.is_empty():
			continue
		if sprite_name in ["generalRoom_topTorch", "generalRoom_sideTorch", "generalRoom_bottomTorch"]:
			_add_source_room_animation(sprite_name, 7 if sprite_name == "generalRoom_topTorch" else 6, attributes, index)
			continue
		if sprite_name == "eggery_fireplace":
			var fire_attributes := attributes.duplicate(true)
			fire_attributes["xPos"] = float(attributes.get("xPos", 0.0)) + 95.0
			fire_attributes["yPos"] = float(attributes.get("yPos", 0.0)) + 59.0
			_add_source_room_animation("eggery_fireplaceFire", 7, fire_attributes, index)
		if sprite_name in ["room_goldChest", "room_gemChest"]:
			var chest_kind := "gold" if sprite_name == "room_goldChest" else "gem"
			var chest_id := _chest_id(chest_kind, index)
			if chest_id in claimed_chest_slots or not CampaignChestPolicy.spawned(room.id, chest_kind, index, progression):
				continue
		if sprite_name == "room_expertTeleporter_glow" and not expert_glow_enabled:
			continue
		if sprite_name == "regularDoor" and _boss_door_unlocked():
			continue
		if sprite_name == "regularDoor_eggery" and bool(progression.get("eggery_door_unlocked", false)):
			continue
		var egg_slot_suffix := sprite_name.trim_prefix("eggery_egg")
		if sprite_name.begins_with("eggery_egg") and egg_slot_suffix.is_valid_int() and int(egg_slot_suffix) in taken_egg_slots:
			continue
		var texture_name := _art_texture_name(sprite_name)
		var texture := RoomArtCatalog.texture(sprite_name)
		if texture == null:
			continue
		var egg_slot := _egg_slot_from_sprite_name(sprite_name)
		var art_layer := _foreground_art if bool(attributes.get("above_player", false)) else _art
		var sprite := _make_source_art_sprite(texture, "SourceObject_%03d" % index, attributes, egg_slot >= 0, art_layer)
		sprite.modulate = Color.from_string(String(attributes.get("tint", "")), Color.WHITE)
		if sprite_name == "puzzle_light":
			var key := RoomPuzzleTile.light_key(attributes)
			var plates: Array = _puzzle_plate_sprites.get_or_add(key, [])
			plates.append(sprite)
			sprite.texture = RoomPuzzleTile.texture("light", key in _puzzle_lights)
		if bool(attributes.get("puzzle_lock", false)) and not _puzzle_plate_keys.is_empty():
			_puzzle_door_labels.append(_add_world_label(_puzzle_door_status(), _source_position(attributes) + Vector2(48, 64), Color8(250, 230, 160)))
		_animate_river_sprite(sprite, sprite_name)
		var displayed_sprite: Sprite2D = sprite.get_child(0) as Sprite2D if egg_slot >= 0 else sprite
		if sprite_name in ["room_goldChest", "room_gemChest"]:
			var chest_kind := "gold" if sprite_name == "room_goldChest" else "gem"
			var chest_id := _chest_id(chest_kind, index)
			if not _chest_sprites_by_id.has(chest_id):
				_chest_sprites_by_id[chest_id] = []
			_chest_sprites_by_id[chest_id].append(sprite)
		if egg_slot >= 0:
			if not _egg_sprites_by_slot.has(egg_slot):
				_egg_sprites_by_slot[egg_slot] = []
			_egg_sprites_by_slot[egg_slot].append(displayed_sprite)
		if sprite_name == "generalRoom_specialDoor_open" and room.id != CustomFloorBuilder.HALL_ID and room.custom_floor_id.is_empty() and not _boss_door_unlocked():
			_add_locked_door_overlay(attributes, "generalRoom_specialDoor_locked", index)
		elif sprite_name == "generalRoom_eggeryDoor_open" and not bool(progression.get("eggery_door_unlocked", false)):
			var eggery_lock_art := "generalRoom_eggeryDoor_locked_sixKeys" if expert_glow_enabled else "generalRoom_eggeryDoor_locked"
			_add_locked_door_overlay(attributes, eggery_lock_art, index)
		var custom_lock := String(attributes.get("custom_lock", ""))
		if not custom_lock.is_empty() and not bool(progression.get("completed_encounters", {}).get(custom_lock, false)):
			_add_world_label("LOCKED", _source_position(attributes) + Vector2(45, 84), Color8(253, 212, 114))
		var height_key := sprite_name if height_thresholds.has(sprite_name) else texture_name
		var depth_activation: Variant = height_thresholds.get(height_key)
		if sprite_name in ["room_goldChest", "room_gemChest"]:
			depth_activation = 8.0 # AddGoldChestCollObject/AddGemChestCollObject.
		# BaseTopDownLevel routes each source egg through AddEggVisualObject(..., 40, ...);
		# that explicit source threshold is missing from the extracted room table.
		if egg_slot >= 0:
			depth_activation = 40.0
		elif sprite_name == "eggery_eggPit_front":
			depth_activation = 40.0
		# Source AddExpertVisualObjectGlow creates a bottom copy plus a height copy
		# with activation height 0; visibility is enabled only on floors beyond the
		# 31-floor standard tower (ExpertRoomVisualObjectGlow.AddSprite).
		if sprite_name == "room_expertTeleporter_glow":
			depth_activation = 0.0
		# The extracted room-height table omitted the eight podium statues. Their
		# source AddObject rules use -38; the podium itself independently uses 25.
		# Reusing the podium threshold made statue art disappear behind its podium
		# whenever the player crossed the podium's depth line.
		if depth_activation == null and sprite_name in [
			"generalRoom_plantMedallionStatue",
			"generalRoom_fireMedallionStatue",
			"generalRoom_electricMedallionStatue",
			"generalRoom_undeadMedallionStatue",
			"generalRoom_plantGymStatue",
			"generalRoom_fireGymStatue",
			"generalRoom_electricGymStatue",
			"generalRoom_undeadGymStatue",
		]:
			depth_activation = -38
		# VisualsForEgg height activation is a source-coded 40 and sinks alongside
		# the egg; keep the pair even if a payload lacks an extracted threshold.
		if depth_activation != null or egg_slot >= 0:
			var overlay_attributes := attributes.duplicate(true)
			var overlay := _make_source_art_sprite(texture, "SourceForeground_%03d" % index, overlay_attributes, egg_slot >= 0, _foreground_art)
			_animate_river_sprite(overlay, sprite_name)
			if sprite_name in ["room_goldChest", "room_gemChest"]:
				var chest_kind := "gold" if sprite_name == "room_goldChest" else "gem"
				_chest_sprites_by_id[_chest_id(chest_kind, index)].append(overlay)
			if egg_slot >= 0:
				_egg_sprites_by_slot[egg_slot].append(overlay.get_child(0) as Sprite2D)
			_height_layer_pairs.append({
				"base": sprite,
				"foreground": overlay,
				"activation": float(depth_activation) if depth_activation != null else 0.0,
				"egg_slot": egg_slot,
			})
	# VisualsForEgg starts every remaining display underground once the tower's
	# minion-pick allowance is exhausted; already-claimed slots were filtered
	# above, while the untouched eggs still sink out of view.
	if int(progression.get("eggery_picks_remaining", 0)) <= 0:
		for slot in _egg_sprites_by_slot:
			if int(slot) == LOBBY_TITAN_SLOT:
				continue
			var egg_variants: Array = _egg_sprites_by_slot[slot]
			for sprite_variant in egg_variants:
				var egg_sprite := sprite_variant as Sprite2D
				if egg_sprite != null:
					var mask := egg_sprite.get_parent() as Node2D
					egg_sprite.position += mask.transform.basis_xform_inv(Vector2(0.0, 180.0))
	if bool(campaign_context.get("lobby_titan_owned", false)):
		for sprite in _egg_sprites_by_slot.get(LOBBY_TITAN_SLOT, []):
			(sprite as Sprite2D).position.y += 330.0

	var gender := String(character.get("gender", "male")).to_lower()
	_player_gender = StringName("female" if gender == "female" else "male")
	_player_sprite.centered = false
	_player_sprite.sprite_frames = create_player_frames(_player_gender)
	_player_sprite.z_index = 1
	_set_player_pose(&"front", false, false)

func _add_source_room_animation(symbol: String, frame_count: int, attributes: Dictionary, source_index: int) -> void:
	var frames := SpriteFrames.new()
	frames.set_animation_speed(&"default", 15.0) # FireTorch.Update: every second 30 Hz tick.
	for frame_number in range(1, frame_count + 1):
		var texture := SourceMenuArt.texture("%s%d" % [symbol, frame_number])
		if texture == null:
			push_warning("Missing source room animation frame: %s%d" % [symbol, frame_number])
			return
		frames.add_frame(&"default", texture)
	var animation := AnimatedSprite2D.new()
	animation.name = "SourceAnimation_%03d" % source_index
	animation.sprite_frames = frames
	animation.centered = false
	animation.position = _source_position(attributes)
	animation.scale = _source_scale(attributes)
	animation.rotation_degrees = _source_rotation(attributes)
	_art.add_child(animation)
	animation.play()

func _animate_river_sprite(sprite: Sprite2D, symbol: String) -> void:
	if not symbol.begins_with("plantRoom_river_sparkle") and not symbol.begins_with("plantRoom_river_splash"): return
	var impact := symbol.begins_with("plantRoom_river_splash")
	var delay := 2.0 if impact else 1.0
	if symbol.ends_with("2"): delay = 3.0
	elif symbol.ends_with("3"): delay = 4.0
	var origin := sprite.position
	var initial_scale := sprite.scale
	sprite.set_meta("source_river_animation", true)
	var start := sprite.create_tween()
	start.tween_interval(delay)
	start.tween_callback(func() -> void:
		var loop := sprite.create_tween().set_loops()
		if impact:
			_set_river_splash_progress(0.0, sprite, origin, initial_scale)
			loop.tween_method(_set_river_splash_progress.bind(sprite, origin, initial_scale), 0.0, 1.0, 0.6)
			loop.tween_method(_set_river_splash_progress.bind(sprite, origin, initial_scale), 1.0, 2.0, 2.4)
			loop.tween_interval(0.01)
		else:
			loop.set_parallel(true)
			loop.tween_property(sprite, "position:y", origin.y + 2.0, 1.0)
			loop.tween_property(sprite, "modulate:a", 1.0, 1.0)
			loop.chain().tween_property(sprite, "position:y", origin.y, 1.0)
			loop.parallel().tween_property(sprite, "modulate:a", 0.5, 1.0)
	)

func _set_river_splash_progress(progress: float, sprite: Sprite2D, origin: Vector2, initial_scale: Vector2) -> void:
	var factor := lerpf(1.0, 1.1, progress) if progress <= 1.0 else lerpf(1.1, 1.3, progress - 1.0)
	var alpha := lerpf(0.0, 0.8, progress) if progress <= 1.0 else lerpf(0.8, 0.0, progress - 1.0)
	var center_offset := (sprite.texture.get_size() * initial_scale * 0.5).rotated(sprite.rotation)
	sprite.scale = initial_scale * factor
	sprite.position = origin + center_offset * (1.0 - factor)
	sprite.modulate.a = alpha

func _add_ambient_sound(sound_id: String, attributes: Dictionary, radius: float, volume: float) -> void:
	var path := "res://content/base/audio/%s.mp3" % sound_id
	if not ResourceLoader.exists(path): return
	var stream := (load(path) as AudioStream).duplicate() as AudioStream
	if stream is AudioStreamMP3: stream.loop = true
	var player := AudioStreamPlayer.new()
	player.name = "RoomAmbient_%s" % sound_id
	player.stream = stream
	player.bus = &"Music"
	player.volume_db = -80.0
	_world.add_child(player)
	player.play()
	_ambient_emitters.append({"player": player, "position": _source_position(attributes), "radius": radius, "volume": volume})

func _update_ambient_sounds() -> void:
	if not is_instance_valid(_player): return
	var at := _player.position + PLAYER_COLLISION_TOP_LEFT + PLAYER_COLLISION_SIZE * 0.5
	for emitter in _ambient_emitters:
		var player := emitter.player as AudioStreamPlayer
		if not is_instance_valid(player): continue
		var gain := float(emitter.volume) * clampf(1.0 - at.distance_to(emitter.position) / float(emitter.radius), 0.0, 1.0)
		player.volume_db = linear_to_db(maxf(0.0001, gain))

func _egg_slot_from_sprite_name(sprite_name: String) -> int:
	if sprite_name == "generalRoom_titanEgg":
		return LOBBY_TITAN_SLOT
	if not sprite_name.begins_with("eggery_egg"):
		return -1
	var suffix := sprite_name.trim_prefix("eggery_egg")
	return int(suffix) if suffix.is_valid_int() else -1

func _make_source_art_sprite(texture: Texture2D, node_name: String, attributes: Dictionary, use_egg_mask: bool, parent: Node2D) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = node_name
	sprite.set_meta("source_sprite_name", String(attributes.get("spriteName", "")))
	sprite.texture = texture
	# SpriteHandler's bitmaps begin at local (0,0), so source coordinates are
	# top-left origins. VisualsForEgg keeps this egg-shaped sprite fixed as an
	# alpha mask while the visible egg and its foreground copy sink behind it.
	sprite.centered = false
	sprite.position = _source_position(attributes)
	sprite.scale = _source_scale(attributes)
	sprite.rotation_degrees = _source_rotation(attributes)
	sprite.z_index = 0
	if use_egg_mask:
		sprite.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		var displayed_sprite := Sprite2D.new()
		displayed_sprite.name = "VisibleEgg"
		displayed_sprite.texture = texture
		displayed_sprite.centered = false
		displayed_sprite.position = Vector2.ZERO
		sprite.add_child(displayed_sprite)
	parent.add_child(sprite)
	return sprite

func _add_locked_door_overlay(attributes: Dictionary, texture_name: String, source_index: int) -> void:
	var texture_path := ROOM_ART_DIRECTORY + texture_name + ".png"
	if not ResourceLoader.exists(texture_path):
		return
	var texture := load(texture_path) as Texture2D
	if texture == null:
		return
	var overlay := Sprite2D.new()
	overlay.name = "LockedDoorOverlay_%03d" % source_index
	overlay.set_meta("door_kind", &"eggery" if texture_name.contains("eggeryDoor") else &"boss")
	overlay.texture = texture
	overlay.centered = false
	overlay.position = _source_position(attributes)
	overlay.scale = _source_scale(attributes)
	overlay.rotation_degrees = _source_rotation(attributes)
	_art.add_child(overlay)

func _build_collisions(payload: Variant) -> void:
	var objects: Array = payload.objects
	for index in range(objects.size()):
		var attributes: Dictionary = objects[index]
		var sprite_name := String(attributes.get("spriteName", "")).strip_edges()
		if not RoomPuzzleTile.active_in_mode(attributes, _puzzle_mode): continue
		var crate := sprite_name == "puzzle_crate"
		var source_door_locked := (sprite_name == "regularDoor" and not _boss_door_unlocked()) or (sprite_name == "regularDoor_eggery" and not _eggery_door_unlocked())
		if sprite_name == "wallRect_courtyardExit" and bool(_campaign_context.get("progression", {}).get("grand_sage_met", false)):
			continue
		if sprite_name == "wallRect_eggeryExit" and int(_campaign_context.get("progression", {}).get("eggery_picks_remaining", 0)) <= 0:
			continue
		if sprite_name not in ["collRect", "wallRect_courtyardExit", "wallRect_eggeryExit"] and not source_door_locked and not crate:
			continue
		var body_shape := CollisionShape2D.new()
		body_shape.name = "SourceCollision_%03d" % index
		if sprite_name == "wallRect_eggeryExit":
			body_shape.set_meta("eggery_exit_blockade", true)
		if sprite_name == "wallRect_courtyardExit":
			body_shape.set_meta("courtyard_exit_blockade", true)
		if source_door_locked:
			body_shape.set_meta("door_kind", &"eggery" if sprite_name == "regularDoor_eggery" else &"boss")
		var rectangle := RectangleShape2D.new()
		var scale := _source_scale(attributes).abs()
		var base_size := RoomPuzzleTile.CRATE_BOUNDS.size if crate else Vector2(100.0, 300.0) if source_door_locked else COLL_RECT_BASE_SIZE
		rectangle.size = base_size * scale
		body_shape.shape = rectangle
		var signed_scale := _source_scale(attributes)
		var angle := _source_rotation(attributes)
		var origin := RoomPuzzleTile.CRATE_BOUNDS.position if crate else Vector2.ZERO
		var local_center := (origin + base_size * 0.5) * signed_scale
		body_shape.position = _source_position(attributes) + local_center.rotated(deg_to_rad(angle))
		body_shape.rotation_degrees = angle
		_collision.add_child(body_shape)

func _build_transition_triggers(payload: Variant) -> void:
	var marker_positions: Dictionary = {}
	var external_marker_positions: Dictionary = {}
	for attributes in payload.objects:
		var sprite_name := String(attributes.get("spriteName", "")).strip_edges()
		var normalized_name := sprite_name.trim_prefix("teleport_").trim_prefix("telport_")
		if not normalized_name.begins_with("roomTransitionObject") and normalized_name != "expert_roomTransitionObject" and normalized_name != "roomTransition_startingRoomToLobby":
			continue
		var marker_data := {"position": _source_position(attributes), "scale": _source_scale(attributes), "rotation": _source_rotation(attributes), "teleport": normalized_name != sprite_name or normalized_name == "expert_roomTransitionObject"}
		var suffix := normalized_name.trim_prefix("roomTransitionObject")
		if normalized_name == "expert_roomTransitionObject":
			marker_positions[99] = marker_data
			continue
		if suffix.is_valid_int():
			marker_positions[int(suffix)] = marker_data
		else:
			external_marker_positions[sprite_name] = marker_data
	for exit_data in room.exits:
		var transition_id := int(exit_data.get("transition_id", -1))
		# Keep gated portals alive: opening their door changes progression in
		# this room, without reconstructing the room or its authored contacts.
		if not marker_positions.has(transition_id):
			continue # Only authored exits with a corresponding source marker are active.
		var marker: Dictionary = marker_positions[transition_id]
		var live_exit := exit_data.duplicate(true)
		live_exit["source_teleport"] = bool(marker.get("teleport", false))
		live_exit["_contact_guard_id"] = "Transition_%d" % transition_id
		var zone := _make_trigger("Transition_%d" % transition_id, marker.position, TRANSITION_MARKER_BASE_SIZE, marker.scale, marker.rotation)
		zone.body_entered.connect(_on_transition_entered.bind(live_exit))
		_room_transitions.append({"area": zone, "exit": live_exit})
	for external_transition in room.external_transitions:
		var source_sprite := String(external_transition.get("source_sprite", ""))
		if source_sprite.is_empty() or not external_marker_positions.has(source_sprite):
			continue
		var external_marker: Dictionary = external_marker_positions[source_sprite]
		var external_transition_id := int(external_transition.get("transition_id", -1))
		var zone := _make_trigger("ExternalTransition_%d" % external_transition_id, external_marker.position, TRANSITION_MARKER_BASE_SIZE, external_marker.scale, external_marker.rotation)
		var external_exit := external_transition.duplicate(true)
		external_exit["_contact_guard_id"] = "ExternalTransition_%d" % external_transition_id
		zone.body_entered.connect(_on_transition_entered.bind(external_exit))
		_room_transitions.append({"area": zone, "exit": external_exit})

func _route_is_available(route: Dictionary) -> bool:
	var progression: Dictionary = _campaign_context.get("progression", {})
	var required_flag := String(route.get("requires_progression_flag", ""))
	if not required_flag.is_empty() and not (_boss_door_unlocked() if required_flag == "boss_door_unlocked" else bool(progression.get(required_flag, false))):
		return false
	var required_mode := String(route.get("requires_tower_mode", ""))
	var tower_mode := String(_campaign_context.get("tower_mode", "standard"))
	return required_mode.is_empty() or required_mode == tower_mode

func _build_interaction_triggers(payload: Variant) -> void:
	for attributes in payload.objects:
		var sprite_name := String(attributes.get("spriteName", "")).strip_edges()
		if sprite_name.begins_with("menus_speechBubble"):
			var bubble_suffix := sprite_name.trim_prefix("menus_speechBubble")
			var bubble_zone_id := 0 if bubble_suffix.is_empty() else int(bubble_suffix) if bubble_suffix.is_valid_int() else -1
			if bubble_zone_id >= 0:
				_speech_bubble_positions[bubble_zone_id] = {"position": _source_position(attributes), "scale": _source_scale(attributes)}
		if not sprite_name.begins_with("buttonZoneObject"):
			continue
		var suffix := sprite_name.trim_prefix("buttonZoneObject")
		var zone_id := 0 if suffix.is_empty() else int(suffix) if suffix.is_valid_int() else -1
		if zone_id >= 0:
			_interaction_zones[zone_id] = {"position": _source_position(attributes), "scale": _source_scale(attributes), "rotation": _source_rotation(attributes)}
	for interaction in room.interactions:
		if not _route_is_available(interaction):
			continue
		var kind := StringName(interaction.get("kind", ""))
		var progression: Dictionary = _campaign_context.get("progression", {})
		if kind == &"unlock_boss_door" and _boss_door_unlocked():
			continue
		if kind == &"unlock_eggery_door" and _eggery_door_unlocked():
			continue
		if kind == &"egg_pick" and (int(progression.get("eggery_picks_remaining", 0)) <= 0 or int(interaction.get("source_zone_id", -1)) in progression.get("eggery_taken_slots", [])):
			continue
		var zone_index := int(interaction.get("source_zone_id", -1))
		var zone_data: Dictionary
		if bool(interaction.get("use_source_geometry", false)):
			zone_data = {"position": interaction.get("source_position", Vector2.ZERO), "scale": interaction.get("source_scale", Vector2.ONE), "rotation": float(interaction.get("source_rotation", 0.0))}
		elif _interaction_zones.has(zone_index):
			zone_data = _interaction_zones[zone_index]
		else:
			zone_data = {"position": interaction.get("source_position", Vector2.ZERO), "scale": interaction.get("source_scale", Vector2.ONE), "rotation": 0.0}
		var zone_size := TRANSITION_MARKER_BASE_SIZE if StringName(interaction.get("kind", "")) == &"floor_picker" else BUTTON_ZONE_BASE_SIZE
		var interaction_copy: Dictionary = interaction.duplicate(true)
		if StringName(interaction_copy.get("kind", "")) == &"heal_party":
			interaction_copy["trigger_on_enter"] = true
		var local_center := Vector2(zone_size.x * zone_data.scale.x * 0.5, zone_size.y * zone_data.scale.y * 0.5)
		interaction_copy["source_position"] = zone_data.position + local_center.rotated(deg_to_rad(float(zone_data.rotation)))
		interaction_copy["_zone_center"] = interaction_copy["source_position"]
		interaction_copy["_zone_half_extents"] = zone_size * zone_data.scale.abs() * 0.5
		interaction_copy["_zone_rotation"] = float(zone_data.rotation)
		var world_label := String(interaction.get("world_label", ""))
		if not world_label.is_empty():
			_add_world_label(world_label, interaction.get("world_label_position", interaction_copy.source_position), Color8(255, 236, 147))
		_room_interactions.append(interaction_copy)
		var area := _make_trigger("Interaction_%s" % String(interaction.get("id", "unknown")), zone_data.position, zone_size, zone_data.scale, zone_data.rotation)
		area.body_entered.connect(_on_interaction_entered.bind(interaction_copy))
		area.body_exited.connect(_on_interaction_exited.bind(interaction_copy))
	# Both chest types are source collision objects: walking into one opens it.
	for index in range(payload.objects.size()):
		var attributes: Dictionary = payload.objects[index]
		var sprite_name := String(attributes.get("spriteName", "")).strip_edges()
		if sprite_name not in ["room_goldChest", "room_gemChest"]:
			continue
		var progression: Dictionary = _campaign_context.get("progression", {})
		var chest_kind := "gold" if sprite_name == "room_goldChest" else "gem"
		var chest_id := _chest_id(chest_kind, index)
		if chest_id in _campaign_context.get("room_state", {}).get("claimed_chest_slots", []):
			continue
		if not CampaignChestPolicy.spawned(room.id, chest_kind, index, progression):
			continue
		var chest_texture := load(ROOM_ART_DIRECTORY + sprite_name + ".png") as Texture2D
		if chest_texture == null:
			continue
		var chest_size := chest_texture.get_size()
		var chest_scale := _source_scale(attributes)
		var chest_rotation := float(_source_rotation(attributes))
		var chest_center := _source_position(attributes) + (chest_size * chest_scale * 0.5).rotated(deg_to_rad(chest_rotation))
		var chest_interaction := {
			"id": StringName(chest_id),
			"kind": &"claim_room_chest" if chest_kind == "gold" else &"claim_room_gem_chest",
			"chest_kind": chest_kind,
			"source_object_index": index,
			"source_position": chest_center,
			"_zone_center": chest_center,
			"_zone_half_extents": chest_size * chest_scale.abs() * 0.5,
			"_zone_rotation": chest_rotation,
			"trigger_on_enter": true,
		}
		_room_interactions.append(chest_interaction)
		var chest_area := _make_trigger("Interaction_%s" % chest_id, _source_position(attributes), chest_size, chest_scale, chest_rotation)
		chest_area.body_entered.connect(_on_interaction_entered.bind(chest_interaction))
		chest_area.body_exited.connect(_on_interaction_exited.bind(chest_interaction))

	var net: Node = get_node_or_null("/root/NetSession")
	if room.id == LOBBY_ROOM_ID and (net != null and net.is_active() or bool(_campaign_context.get("side_hall_available", false))):
		_room_interactions.append({
			"id": &"lobby-side-door",
			"kind": &"pvp_arena" if net != null and net.is_active() else &"side_hall_entry",
			"source_position": ARENA_ZONE_CENTER,
			"_zone_center": ARENA_ZONE_CENTER,
			"_zone_half_extents": ARENA_ZONE_HALF_EXTENTS,
			"_zone_rotation": 0.0,
			"trigger_on_enter": true,
		})

func _add_world_label(caption: String, center: Vector2, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.position = center - Vector2(110, 12)
	label.size = Vector2(220, 24)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", preload("res://content/base/fonts/BurbinCasual.ttf"))
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color8(15, 20, 27))
	label.add_theme_constant_override("outline_size", 5)
	_foreground_art.add_child(label)
	return label

func _chest_id(chest_kind: String, source_index: int) -> String:
	return "chest-%s-%d" % [chest_kind, source_index]

func _make_trigger(trigger_name: String, origin: Vector2, base_size: Vector2, source_scale: Vector2, rotation_degrees: float = 0.0) -> Area2D:
	var area := Area2D.new()
	area.name = trigger_name
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitoring = true
	var local_center := Vector2(base_size.x * source_scale.x * 0.5, base_size.y * source_scale.y * 0.5)
	area.position = origin + local_center.rotated(deg_to_rad(rotation_degrees))
	area.rotation_degrees = rotation_degrees
	_trigger_root.add_child(area)
	var shape_node := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = base_size * source_scale.abs()
	shape_node.shape = rectangle
	area.add_child(shape_node)
	return area

func _on_transition_entered(body: Node2D, exit_data: Dictionary) -> void:
	if body != _player or _puzzle_jump_ticks > 0 or _transition_locked or not _controls_enabled or not _route_is_available(exit_data):
		return
	if _arrival_contact_guards.has(String(exit_data.get("_contact_guard_id", ""))):
		return
	_transition_locked = true
	transition_requested.emit(exit_data.duplicate(true))

func _check_transition_contacts() -> void:
	# Source checks level contacts each movement tick, not only on entry. An
	# Area2D entry during dialogue/fade can be ignored while controls are locked;
	# retry the live overlap on movement so doors remain usable at close range.
	if _transition_locked or not _controls_enabled:
		return
	for transition in _room_transitions:
		var area := transition.area as Area2D
		var overlapping := _transition_area_overlaps_player(area)
		var guard_id := String(transition.exit.get("_contact_guard_id", ""))
		if _arrival_contact_guards.has(guard_id):
			if not overlapping: _arrival_contact_guards.erase(guard_id)
			continue
		if not _route_is_available(transition.exit):
			continue
		if overlapping:
			_on_transition_entered(_player, transition.exit)
			return

func _source_zone_overlaps_player(center: Vector2, half_extents: Vector2, rotation: float) -> bool:
	# RectDisplayObjectCollision compares stage-space getRect bounds. Keep
	# authored rotated/mirrored zones consistent with that AABB behavior.
	var player_center := _player.position + PLAYER_COLLISION_TOP_LEFT + PLAYER_COLLISION_SIZE * 0.5
	var world_half_extents := Vector2(
		absf(cos(rotation)) * half_extents.x + absf(sin(rotation)) * half_extents.y,
		absf(sin(rotation)) * half_extents.x + absf(cos(rotation)) * half_extents.y
	)
	var distance := (player_center - center).abs()
	var contact_extent := world_half_extents + PLAYER_COLLISION_SIZE * 0.5
	return distance.x <= contact_extent.x and distance.y <= contact_extent.y

func _on_interaction_entered(body: Node2D, interaction: Dictionary) -> void:
	if body != _player or not _controls_enabled:
		return
	if bool(interaction.get("trigger_on_enter", false)):
		# Geometry-based movement contacts below own auto claims, including
		# overlaps that began while a dialogue had temporarily locked controls.
		return
	_nearby_interactions.append({"interaction": interaction, "position": interaction.get("source_position", _player.position)})
	_update_action_indicator()

func _on_interaction_exited(body: Node2D, interaction: Dictionary) -> void:
	if body != _player:
		return
	for index in range(_nearby_interactions.size() - 1, -1, -1):
		if StringName(_nearby_interactions[index].interaction.get("id", "")) == StringName(interaction.get("id", "")):
			_nearby_interactions.remove_at(index)
	_update_action_indicator()

func _refresh_nearby_interactions(allow_automatic: bool = true) -> void:
	if _player == null:
		return
	var overlapping: Array[Dictionary] = []
	var automatic_contacts: Dictionary = {}
	var automatic_pending: Array[Dictionary] = []
	for interaction in _room_interactions:
		var center: Vector2 = interaction.get("_zone_center", Vector2.ZERO)
		var half_extents: Vector2 = interaction.get("_zone_half_extents", BUTTON_ZONE_BASE_SIZE * 0.5)
		var rotation := deg_to_rad(float(interaction.get("_zone_rotation", 0.0)))
		if _source_zone_overlaps_player(center, half_extents, rotation):
			if bool(interaction.get("trigger_on_enter", false)):
				var contact_id := String(interaction.get("id", ""))
				automatic_contacts[contact_id] = true
				if not _automatic_contact_ids.has(contact_id):
					automatic_pending.append(interaction)
				continue
			overlapping.append({"interaction": interaction, "position": center})
	for contact_id in _automatic_contact_ids.keys():
		if not automatic_contacts.has(contact_id):
			_automatic_contact_ids.erase(contact_id)
	_nearby_interactions = overlapping
	_update_action_indicator()
	if allow_automatic and _controls_enabled and not automatic_pending.is_empty():
		var interaction: Dictionary = automatic_pending[0]
		_automatic_contact_ids[String(interaction.id)] = true
		interaction_requested.emit(interaction.duplicate(true))

func _create_hud() -> void:
	if _title != null and is_instance_valid(_title):
		return
	var layer := CanvasLayer.new()
	layer.name = "RoomHUD"
	add_child(layer)
	_title = Label.new()
	_title.name = "RoomTitle"
	_title.position = Vector2(14, 10)
	_title.add_theme_color_override("font_color", Color(1, 1, 1, 0.88))
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_title.add_theme_constant_override("shadow_offset_x", 1)
	_title.add_theme_constant_override("shadow_offset_y", 1)
	_title.visible = false
	layer.add_child(_title)
	_prompt = ACTION_INDICATOR.new()
	_prompt.name = "InteractionPrompt"
	_prompt.position = Vector2(0, 465)
	layer.add_child(_prompt)
	_prompt.configure()
	if AndroidRoomControls.enabled():
		_touch_controls = AndroidRoomControls.new()
		_touch_controls.name = "AndroidRoomControls"
		_touch_controls.interact_requested.connect(_interact_with_nearby)
		layer.add_child(_touch_controls)

func _update_action_indicator() -> void:
	if _prompt == null:
		return
	if _touch_controls != null:
		_touch_controls.visible = _controls_enabled
		_touch_controls.set_interaction_available(not _nearby_interactions.is_empty())
		return
	var zone := ""
	if not _nearby_interactions.is_empty():
		zone = str(_nearby_interactions[0].interaction.get("source_zone_id", _nearby_interactions[0].interaction.get("id", "")))
	_prompt.set_contact(zone, _controls_enabled and not _nearby_interactions.is_empty())

func _set_player_pose(pose: StringName, walking: bool, face_left: bool) -> void:
	_facing_pose = pose
	_facing_left = face_left
	_walking = walking
	var animation_name := pose if walking else StringName("idle_%s" % String(pose))
	if _player_sprite.sprite_frames != null and _player_sprite.sprite_frames.has_animation(animation_name):
		if _player_sprite.animation != animation_name or not _player_sprite.is_playing():
			_player_sprite.play(animation_name)
	_player_sprite.flip_h = face_left
	_player_sprite.position = player_sprite_offset(_player_gender, pose, walking, face_left)

static func player_sprite_offset(gender: StringName, pose: StringName, walking: bool, face_left: bool) -> Vector2:
	if gender == &"male":
		match pose:
			&"back": return Vector2.ZERO
			&"side": return Vector2(8.0 if face_left else 7.0, 7.0)
			_: return Vector2(3.0, 2.0)
	match pose:
		&"back": return Vector2(0.0, 7.0 if walking else 4.0)
		&"side": return Vector2(-7.0, 7.0)
		_: return Vector2(3.0, 5.0) if walking else Vector2(4.0, 8.0)

static func create_player_frames(gender: StringName) -> SpriteFrames:
	var frames := SpriteFrames.new()
	if frames.has_animation(&"default"):
		frames.remove_animation(&"default")
	for pose in [&"front", &"back", &"side"]:
		frames.add_animation(pose)
		frames.set_animation_speed(pose, 15.0)
		frames.set_animation_loop(pose, true)
		for frame_index in range(1, 11):
			var frame_path := ROOM_ART_DIRECTORY + "mainCharacter_%s_%s_%d.png" % [String(gender), String(pose), frame_index]
			if ResourceLoader.exists(frame_path):
				var frame_texture := load(frame_path) as Texture2D
				if frame_texture != null:
					frames.add_frame(pose, frame_texture)
		var idle_pose := StringName("idle_%s" % String(pose))
		frames.add_animation(idle_pose)
		frames.set_animation_loop(idle_pose, false)
		frames.set_animation_speed(idle_pose, 1.0)
		var still_path := ROOM_ART_DIRECTORY + "mainCharacter_%s_%s_still.png" % [String(gender), String(pose)]
		if ResourceLoader.exists(still_path):
			var still_texture := load(still_path) as Texture2D
			if still_texture != null:
				frames.add_frame(idle_pose, still_texture)
		if frames.get_frame_count(pose) == 0 and frames.get_frame_count(idle_pose) > 0:
			frames.add_frame(pose, frames.get_frame_texture(idle_pose, 0))
	return frames

func _update_height_layers() -> void:
	if _player == null:
		return
	var player_bottom := _player.global_position.y + PLAYER_COLLISION_TOP_LEFT.y + PLAYER_COLLISION_SIZE.y
	for pair in _height_layer_pairs:
		var base_sprite := pair.base as Sprite2D
		var foreground_sprite := pair.foreground as Sprite2D
		if base_sprite == null or foreground_sprite == null:
			continue
		# The source evaluates the top object's live sprite rectangle. Eggs wrap
		# the moving bitmap in a fixed clipping mask, so use its visible child.
		var height_reference := foreground_sprite
		if int(pair.get("egg_slot", -1)) >= 0 and foreground_sprite.get_child_count() > 0:
			var egg_child := foreground_sprite.get_child(0) as Sprite2D
			if egg_child != null:
				height_reference = egg_child
		var rect := height_reference.get_rect()
		var rect_corners := [rect.position, rect.position + Vector2(rect.size.x, 0.0), rect.position + rect.size, rect.position + Vector2(0.0, rect.size.y)]
		var source_bottom := -INF
		for corner in rect_corners:
			source_bottom = maxf(source_bottom, height_reference.to_global(corner).y)
		var actor_has_passed_overlay_threshold := player_bottom > source_bottom - float(pair.activation)
		base_sprite.visible = actor_has_passed_overlay_threshold
		foreground_sprite.visible = not actor_has_passed_overlay_threshold

func _is_semantic_marker(sprite_name: String) -> bool:
	return sprite_name == "collRect" \
		or sprite_name == "regularDoor" \
		or sprite_name == "regularDoor_eggery" \
		or sprite_name.begins_with("menus_speechBubble") \
		or sprite_name.begins_with("roomTransitionObject") \
		or sprite_name.begins_with("teleport_roomTransitionObject") \
		or sprite_name.begins_with("telport_roomTransitionObject") \
		or sprite_name == "roomTransition_startingRoomToLobby" \
		or sprite_name.begins_with("entryObject") \
		or sprite_name.begins_with("expert_entryObject") \
		or sprite_name.begins_with("expert_roomTransitionObject") \
		or sprite_name.begins_with("buttonZoneObject") \
		or sprite_name.begins_with("sound") \
		or sprite_name.to_lower().contains("music") \
		or sprite_name.begins_with("wallRect_")

func _art_texture_name(sprite_name: String) -> String:
	# Nest pieces share the egg prefix but are distinct bitmaps. Only numbered
	# egg instances map to SpriteHandler's shared egg bitmap.
	if sprite_name.begins_with("eggery_egg") and sprite_name.trim_prefix("eggery_egg").is_valid_int():
		return "eggery_egg"
	if sprite_name == "regularDoor_eggery":
		return "regularDoor"
	return sprite_name

func _boss_door_unlocked() -> bool:
	var progression: Dictionary = _campaign_context.get("progression", {})
	return String(_campaign_context.get("tower_mode", "standard")) == "hard" or int(progression.get("floor_index", 0)) >= STANDARD_TOWER_FLOOR_COUNT or bool(progression.get("boss_door_unlocked", false))

func _eggery_door_unlocked() -> bool:
	return bool(_campaign_context.get("progression", {}).get("eggery_door_unlocked", false))

func _source_position(attributes: Dictionary) -> Vector2:
	return Vector2(float(attributes.get("xPos", 0.0)), float(attributes.get("yPos", 0.0)))

func _source_scale(attributes: Dictionary) -> Vector2:
	return Vector2(float(attributes.get("xScale", 1.0)), float(attributes.get("yScale", 1.0)))

func _source_rotation(attributes: Dictionary) -> float:
	return float(attributes.get("rotation", 0.0))
