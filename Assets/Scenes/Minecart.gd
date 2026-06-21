extends CharacterBody2D

const TILE_SIZE := 64
const PUSH_DURATION := 0.2

var is_moving := false

func _ready() -> void:
    add_to_group("minecart")

func get_pushed(direction: Vector2, distance: float = TILE_SIZE) -> bool:
    if is_moving:
        return false

    var push_distance := clampf(distance, 0.0, TILE_SIZE)
    if push_distance <= 0.0:
        return false

    var cardinal := _to_cardinal(direction)
    var target_pos := global_position + cardinal * push_distance
    if not _is_cell_clear(target_pos):
        return false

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
    var travel := global_position.distance_to(target_pos)
    var duration := PUSH_DURATION * (travel / TILE_SIZE) if TILE_SIZE > 0.0 else PUSH_DURATION
    var tween := create_tween()
    tween.tween_property(self, "global_position", target_pos, maxf(duration, 0.05))
    tween.finished.connect(func() -> void:
        is_moving = false
    )

func _to_cardinal(direction: Vector2) -> Vector2:
    if absf(direction.x) >= absf(direction.y):
        return Vector2.RIGHT if direction.x > 0.0 else Vector2.LEFT
    return Vector2.DOWN if direction.y > 0.0 else Vector2.UP
