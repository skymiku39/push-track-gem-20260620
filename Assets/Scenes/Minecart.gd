extends CharacterBody2D

const TILE_SIZE := 64
const PUSH_DURATION := 0.2

var is_moving := false

#region agent log
const _DEBUG_LOG_PATHS: Array[String] = [
	"res://debug-f175c7.log",
	"user://debug-f175c7.log",
]

func _agent_log(hypothesis_id: String, location: String, message: String, data: Dictionary = {}) -> void:
	var payload := {
		"sessionId": "f175c7",
		"runId": "post-fix",
		"hypothesisId": hypothesis_id,
		"location": location,
		"message": message,
		"data": data,
		"timestamp": Time.get_ticks_msec()
	}
	var line := JSON.stringify(payload) + "\n"
	for rel_path in _DEBUG_LOG_PATHS:
		var path := ProjectSettings.globalize_path(rel_path) if rel_path.begins_with("res://") else rel_path
		var file := FileAccess.open(path, FileAccess.READ_WRITE)
		if file == null:
			file = FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.seek_end()
			file.store_string(line)
			file.close()
			break
	print("[debug-f175c7] ", message, " ", data)
#endregion

func _ready() -> void:
	add_to_group("minecart")

func get_pushed(direction: Vector2) -> bool:
	if is_moving:
		#region agent log
		_agent_log("PUSH", "Minecart.gd:get_pushed", "rejected busy", {})
		#endregion
		return false

	var cardinal := _to_cardinal(direction)
	var target_pos := global_position + cardinal * TILE_SIZE
	if not _is_cell_clear(target_pos):
		#region agent log
		_agent_log("PUSH", "Minecart.gd:get_pushed", "rejected blocked", {
			"target": {"x": target_pos.x, "y": target_pos.y}
		})
		#endregion
		return false

	#region agent log
	_agent_log("PUSH", "Minecart.gd:get_pushed", "accepted", {
		"direction": {"x": cardinal.x, "y": cardinal.y},
		"from": {"x": global_position.x, "y": global_position.y},
		"target": {"x": target_pos.x, "y": target_pos.y}
	})
	#endregion
	_start_move_tween(target_pos)
	return true

func _is_cell_clear(world_pos: Vector2) -> bool:
	var space_state := get_world_2d().direct_space_state
	var query := PhysicsPointQueryParameters2D.new()
	query.position = world_pos
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.collision_mask = 1
	query.exclude = [get_rid()]

	for hit in space_state.intersect_point(query):
		var collider = hit.collider
		if collider == null or collider == self:
			continue
		if collider.is_in_group("player"):
			continue
		if collider.is_in_group("walls"):
			return false
		if collider.is_in_group("minecart"):
			return false
		if collider is CharacterBody2D:
			return false

	return true

func _start_move_tween(target_pos: Vector2) -> void:
	is_moving = true
	var tween := create_tween()
	tween.tween_property(self, "global_position", target_pos, PUSH_DURATION)
	tween.finished.connect(func() -> void:
		is_moving = false
	)

func _to_cardinal(direction: Vector2) -> Vector2:
	if absf(direction.x) >= absf(direction.y):
		return Vector2.RIGHT if direction.x > 0.0 else Vector2.LEFT
	return Vector2.DOWN if direction.y > 0.0 else Vector2.UP
