extends CharacterBody2D

const TILE_SIZE = 64
var is_moving = false

var inputs = {
	"ui_right": Vector2.RIGHT,
	"ui_left": Vector2.LEFT,
	"ui_up": Vector2.UP,
	"ui_down": Vector2.DOWN
}

func _unhandled_input(event: InputEvent) -> void:
	if is_moving: return
	
	for dir_key in inputs:
		if event.is_action_pressed(dir_key):
			check_and_action(inputs[dir_key])

func check_and_action(direction: Vector2):
	# 算玩家前方的「那一格正中央」的像素位置
	var target_pos = global_position + direction * TILE_SIZE
	
	# --- 核心關鍵：直接用點檢查目標格子上有什麼物件 ---
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsPointQueryParameters2D.new()
	query.position = target_pos
	query.collide_with_areas = true
	
	var result = space_state.intersect_point(query)
	
	# 如果那一格上面有東西
	if result.size() > 0:
		for collision in result:
			var collider = collision.collider
			
			# 情況 A：如果前方那一格是礦車
			if collider.has_method("get_pushed") or "Minecart" in collider.name:
				# 1. 叫礦車往被推的方向移動一格
				collider.get_pushed(direction)
				# 2. 玩家立刻留在原地，完全不執行 start_move_tween
				return
				
			# 情況 B：如果前方那一格是牆壁
			elif collider.is_in_group("walls"):
				return # 玩家留在原地
	else:
		# 情況 C：前方那格空無一物，玩家才自己移過去
		start_move_tween(target_pos)

func start_move_tween(target_pos: Vector2):
	is_moving = true
	var tween = create_tween()
	tween.tween_property(self, "global_position", target_pos, 0.2)
	tween.finished.connect(func(): is_moving = false)
