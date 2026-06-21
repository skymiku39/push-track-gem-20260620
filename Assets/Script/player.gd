extends CharacterBody2D

# 移動速度
@export var SPEED: float = 150.0

# 引用動畫節點（請根據你實際的節點名稱修改，例如 $"Sprite2D" 或 $"AnimatedSprite2D"）
@onready var sprite = $Sprite2D 

func _physics_process(_delta: float) -> void:
	# 1. 獲取輸入向量 (自動處理了斜向移動的速度分配，不會讓斜走變快)
	var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	
	# 2. 根據輸入計算速度
	if direction != Vector2.ZERO:
		velocity = direction * SPEED
		_update_animation(direction) # 更新移動動畫與方向
	else:
		# 沒有輸入時，平滑減速到 0
		velocity = velocity.move_toward(Vector2.ZERO, SPEED)
		_update_idle_animation() # 更新靜止動畫

	# 3. 執行移動與碰撞處理 (Top-down 不需要重力，直接滑行即可)
	move_and_slide()

# 處理移動時的動畫與翻轉
func _update_animation(dir: Vector2) -> void:
	# 如果你用 AnimatedSprite2D，可以在這裡播放跑動動畫
	# if sprite.has_method("play"): sprite.play("run")
	
	# 簡單的左右翻轉（如果你的圖片只有面朝右邊，往左走時自動鏡像）
	if dir.x > 0:
		sprite.flip_h = false
	elif dir.x < 0:
		sprite.flip_h = true

# 處理靜止時的動畫
func _update_idle_animation() -> void:
	# if sprite.has_method("play"): sprite.play("idle")
	pass
