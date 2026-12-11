extends CharacterBody2D

enum State { IDLE, MOVE, CHARGE, PUSH }

const VISUAL_SCRIPT := preload("res://Assets/Script/player_visual.gd")

@export var SPEED: float = 150.0
## 起步加到全速、放開後停下來各要多久（秒）。很短，只是讓起步和停下不要一格到位
@export var ACCEL_TIME: float = 0.08
@export var STOP_TIME: float = 0.06
## 站著不動時按了和面對方向不同的方向鍵，先原地轉身這麼久（秒）才開始走。
## 輕點一下就只轉向不移動，面對旁邊的格子放鐵軌、推礦車時不會多走一步而跑掉。設成 0 就沒有這段
@export var TURN_TIME: float = 0.09
## 找不到礦車的格子大小時才使用；實際推動距離與判定範圍依礦車回報的格子大小計算
@export var PUSH_GRID_SIZE: float = 48.0
@export var ADJACENCY_TOLERANCE: float = 1.25
@export var CHARGE_TIME_MIN: float = 0.05
## 按住空白鍵多久算蓄滿。蓄滿後放開才推得動，沒蓄滿就放開等於取消
@export var CHARGE_TIME_FULL: float = 0.4
## 開啟時要按住蓄滿、放開才推；關閉時按下空白鍵就直接推
@export var require_charge := true
## 走路時兩次腳步聲的間隔（秒）
@export var FOOTSTEP_INTERVAL: float = 0.32

## 腳大約在節點原點下方這麼多像素。判斷站在哪一格、離礦車多遠都用腳的位置
const FEET_OFFSET := Vector2(0, 8)
## 「面前」那一點離節點原點（大約是角色身體的中心）多遠，畫面上的像素，上、下、左右各一個值。
## 角色的圖比碰撞範圍高，碰撞範圍偏下半身，所以上下不對稱。挑這些數字時要同時滿足：
## 貼著礦車（橫的、直的）推時這一點落在礦車那一格；貼著地板邊緣的牆面對隔壁格時落在隔壁格；
## 身體在一格正中央時落在前面那一格
const REACH_UP := 33.0
const REACH_DOWN := 41.0
const REACH_SIDE := 36.0
## 繪製順序：被礦車擋住時和礦車同一層（靠節點順序排在後面），其他時候與推的時候蓋在礦車和起點終點的標示（第 2 層）上
const Z_BEHIND_CART := 1
const Z_FRONT_OF_CART := 3

var visual: PlayerVisual

var _state := State.IDLE
var _push_direction := Vector2.DOWN
var _facing := Vector2.DOWN
var _charge_elapsed := 0.0
var _charge_bar: ChargeBar

## 蓄力條：畫在腳下，蓄滿變綠色
class ChargeBar extends Node2D:
	var ratio := 0.0
	# 玩家節點縮小成 0.5 倍，所以這裡的尺寸是畫面上的兩倍
	const SIZE := Vector2(76, 12)
	const TOP := 56.0

	func _draw() -> void:
		if ratio <= 0.0:
			return
		var origin := Vector2(-SIZE.x / 2.0, TOP)
		draw_rect(Rect2(origin - Vector2(4, 4), SIZE + Vector2(8, 8)), Color("2b2433"))
		draw_rect(Rect2(origin, SIZE), Color("56516a"))
		var fill := Color("6be36b") if ratio >= 1.0 else Color("ffd166")
		draw_rect(Rect2(origin, Vector2(SIZE.x * minf(ratio, 1.0), SIZE.y)), fill)
var _footstep_cooldown := 0.0
var _turn_left := 0.0

func _ready() -> void:
	add_to_group("player")
	_bind_visual()
	_charge_bar = ChargeBar.new()
	_charge_bar.name = "ChargeBar"
	_charge_bar.z_index = 1
	add_child(_charge_bar)

## 目前面對的方向（上下左右其中之一），放置鐵軌用來決定目標格子
func get_facing() -> Vector2:
	return _facing

func feet_position() -> Vector2:
	return global_position + FEET_OFFSET

## 面前伸手碰得到的那一點：推礦車、放鐵軌都以這一點落在哪一格為準。
## 用「腳下那一格的隔壁」判斷的話，剛跨過格線一兩個像素目標就跳到再下一格，很難對準
func reach_point(direction: Vector2 = Vector2.ZERO) -> Vector2:
	if direction == Vector2.ZERO:
		direction = _facing
	var reach := REACH_SIDE
	if direction.x == 0.0:
		reach = REACH_UP if direction.y < 0.0 else REACH_DOWN
	return global_position + direction * reach

## 站在礦車上方（畫面上比較遠）時被礦車擋住，其他時候蓋在礦車上。
## 推的動作會把頭伸到礦車那一格，所以推的時候一律畫在上面
func _update_draw_order() -> void:
	var in_front := true
	if _state != State.PUSH:
		var feet := feet_position()
		for cart in get_tree().get_nodes_in_group("minecart"):
			if not cart is Node2D:
				continue
			var cell := _cell_length_of(cart, Vector2.DOWN)
			var offset: Vector2 = cart.global_position - feet
			# 礦車要明顯在下方（超過四分之一格）才算擋在前面；同一列並排時玩家在上面
			if offset.y > cell * 0.25 and offset.y < cell * 1.5 and absf(offset.x) < cell * 1.2:
				in_front = false
				break
	z_index = Z_FRONT_OF_CART if in_front else Z_BEHIND_CART

func _refresh_standing_visual() -> void:
	visual.refresh_standing_facing(_facing)

func _bind_visual() -> void:
	var node := get_node_or_null("VisualController")
	if node == null:
		visual = PlayerVisual.new()
		visual.name = "VisualController"
		add_child(visual)
		return

	if node.get_script() == null:
		node.set_script(VISUAL_SCRIPT)

	visual = node as PlayerVisual
	if visual == null:
		push_error("VisualController 節點存在，但無法載入 PlayerVisual 腳本。")

func _ensure_visual() -> bool:
	if visual != null:
		return true
	_bind_visual()
	return visual != null

func _physics_process(_delta: float) -> void:
	if not _ensure_visual():
		return

	match _state:
		State.CHARGE:
			_process_charging()
		State.PUSH:
			velocity = Vector2.ZERO
			move_and_slide()
		_:
			_process_locomotion()
	_update_draw_order()

func _process_locomotion() -> void:
	var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")

	if Input.is_action_just_pressed("push_charge"):
		if require_charge:
			_begin_charge()
		else:
			_push_now()
		return

	var delta := get_physics_process_delta_time()
	if direction != Vector2.ZERO and _state == State.IDLE:
		var cardinal := _to_cardinal(direction)
		if cardinal != _facing and velocity.length() < 1.0:
			_turn_left = TURN_TIME
			_facing = cardinal
			_push_direction = cardinal
			_refresh_standing_visual()
		if _turn_left > 0.0:
			_turn_left -= delta
			direction = Vector2.ZERO
	else:
		_turn_left = 0.0

	if direction != Vector2.ZERO:
		var was_moving := _state == State.MOVE
		_state = State.MOVE
		_facing = _to_cardinal(direction)
		_push_direction = _facing
		visual.set_facing_from_vector(direction, true)
		if not was_moving:
			visual.enter_move()
		velocity = velocity.move_toward(direction * SPEED, SPEED / maxf(ACCEL_TIME, 0.001) * delta)
	else:
		if _state == State.MOVE:
			_state = State.IDLE
			_refresh_standing_visual()
		velocity = velocity.move_toward(Vector2.ZERO, SPEED / maxf(STOP_TIME, 0.001) * delta)

	move_and_slide()
	_update_footsteps(direction != Vector2.ZERO)

## 真的有在移動（沒被牆擋住）時才發出腳步聲
func _update_footsteps(wants_to_move: bool) -> void:
	if not wants_to_move or get_real_velocity().length() < SPEED * 0.2:
		_footstep_cooldown = 0.0
		return
	_footstep_cooldown -= get_physics_process_delta_time()
	if _footstep_cooldown <= 0.0:
		_footstep_cooldown = FOOTSTEP_INTERVAL
		AudioManager.play_sfx("footstep")

## 不蓄力，朝面對的方向直接推
func _push_now() -> void:
	_state = State.PUSH
	if _facing != Vector2.ZERO:
		_push_direction = _facing
	velocity = Vector2.ZERO
	visual.apply_push_facing(_push_direction)
	# 沒有蓄力的前置動作，所以整段動畫播完整，播到撞擊的畫格才真的推
	visual.enter_push(_on_push_animation_finished, _execute_push.bind(1.0), false)

func _begin_charge() -> void:
	_state = State.CHARGE
	AudioManager.start_held("charge")
	_charge_elapsed = 0.0
	if _facing != Vector2.ZERO:
		_push_direction = _facing
	visual.refresh_standing_facing(_push_direction)
	visual.enter_charge()
	_process_charging()

func _process_charging() -> void:
	var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if direction != Vector2.ZERO:
		_push_direction = _to_cardinal(direction)
		_facing = _push_direction
		visual.set_facing_from_vector(direction, false, true)

	_charge_elapsed += get_physics_process_delta_time()
	_set_charge_bar(_charge_duration_to_ratio(_charge_elapsed))
	visual.set_charge_ratio(_charge_duration_to_ratio(_charge_elapsed))

	if Input.is_action_just_released("push_charge") or not Input.is_action_pressed("push_charge"):
		_finish_charge()

	velocity = Vector2.ZERO
	move_and_slide()

func _set_charge_bar(ratio: float) -> void:
	if _charge_bar != null and _charge_bar.ratio != ratio:
		_charge_bar.ratio = ratio
		_charge_bar.queue_redraw()

## 蓄力有沒有蓄滿（蓄滿後放開才會推）
func is_charge_full() -> bool:
	return _state == State.CHARGE and _charge_duration_to_ratio(_charge_elapsed) >= 1.0

func _finish_charge() -> void:
	AudioManager.stop_held("charge")
	var push_ratio := _charge_duration_to_ratio(_charge_elapsed)
	_set_charge_bar(0.0)
	# 沒蓄滿就放開：取消，不推也不算失敗
	if push_ratio < 1.0:
		_state = State.IDLE
		_refresh_standing_visual()
		return
	_state = State.PUSH
	visual.apply_push_facing(_push_direction)
	# 蓄力就是前置動作：跳過推的動畫前段，播到撞擊的畫格時才真的推，音效和特效才對得上畫面
	visual.enter_push(_on_push_animation_finished, _execute_push.bind(push_ratio), true)

## 蓄力時間 → 推動距離佔一格的比例（0～1）
func _charge_duration_to_ratio(charge_duration: float) -> float:
	if charge_duration <= CHARGE_TIME_MIN:
		return 0.0
	if CHARGE_TIME_FULL <= CHARGE_TIME_MIN:
		return 1.0
	var ratio := (charge_duration - CHARGE_TIME_MIN) / (CHARGE_TIME_FULL - CHARGE_TIME_MIN)
	return clampf(ratio, 0.0, 1.0)

## 礦車一格的長度；礦車沒有提供時用 PUSH_GRID_SIZE
func _cell_length_of(cart: Node2D, direction: Vector2) -> float:
	if cart.has_method("get_cell_length"):
		return cart.get_cell_length(direction)
	return PUSH_GRID_SIZE

func _on_push_animation_finished() -> void:
	_state = State.IDLE
	_refresh_standing_visual()

## 回傳有沒有推動礦車，推的動畫依結果決定撞擊畫格停多久、往前衝還是彈回來
func _execute_push(push_ratio: float) -> bool:
	var minecart := _find_minecart_in_direction(_push_direction)
	if minecart == null:
		AudioManager.play_sfx("push_fail")
		return false
	var was_pushed := false
	if push_ratio > 0.0 and minecart.has_method("get_pushed"):
		var push_distance := push_ratio * _cell_length_of(minecart, _push_direction)
		was_pushed = minecart.get_pushed(_push_direction, push_distance, self)
	# 蓄力太短、礦車被擋住或還在滑行時都算沒推動
	AudioManager.play_sfx("push" if was_pushed else "push_fail")
	return was_pushed

func _find_minecart_in_direction(direction: Vector2) -> Node2D:
	var feet := feet_position()
	var reach := reach_point(direction)
	var best: Node2D = null
	var best_alignment := 0.55

	# 面前那一點落在礦車的格子裡就推得到
	for cart in get_tree().get_nodes_in_group("minecart"):
		if cart is Node2D and cart.has_method("cell_of") and cart.cell_of(cart.global_position) == cart.cell_of(reach):
			return cart

	# 再用格子判斷：礦車在「腳下那一格往面對的方向數一格」就推得到，
	# 站在那一格的哪個位置都一樣。只用距離和角度判斷的話，站得稍微偏一點就推不到
	for cart in get_tree().get_nodes_in_group("minecart"):
		if not cart is Node2D or not cart.has_method("cell_of"):
			continue
		if cart.cell_of(cart.global_position) == cart.cell_of(feet) + Vector2i(direction):
			return cart

	# 再用距離和角度補上跨在兩格中間的情況
	for cart in get_tree().get_nodes_in_group("minecart"):
		if not cart is Node2D:
			continue
		var offset: Vector2 = cart.global_position - feet
		var distance := offset.length()
		if distance > _cell_length_of(cart, direction) * ADJACENCY_TOLERANCE:
			continue
		if distance < 1.0:
			continue
		if offset.dot(direction) <= 0.0:
			continue
		var alignment := offset.normalized().dot(direction)
		if alignment > best_alignment:
			best_alignment = alignment
			best = cart

	return best

func _to_cardinal(direction: Vector2) -> Vector2:
	if absf(direction.x) >= absf(direction.y):
		return Vector2.RIGHT if direction.x > 0.0 else Vector2.LEFT
	return Vector2.DOWN if direction.y > 0.0 else Vector2.UP
