extends Node2D

## 放置鐵軌：每一關給固定數量的零件（直軌、彎道），玩家走到旁邊、面對要放的格子放下去。
## Z 放置（面對自己放的零件時是拆除，拆了拿回來重用）、X 旋轉、C 切換直軌與彎道。
## 只有自己放的零件能拆；有礦車或石頭的格子、礦車滑行中都不能放也不能拆。
## 由 level.gd 在關卡有零件時建立，並呼叫 setup()。

signal changed
## 放下或拆掉零件時發出，畫面特效用
signal piece_changed(world_pos: Vector2, placed: bool)

const LevelData := preload("res://Assets/Script/levels.gd")

## 零件種類 → 依旋轉順序排列的鐵軌符號（符號的意思見 levels.gd）
const SHAPES := {
	"straight": ["-", "|"],
	"curve": ["r", "7", "J", "L"],
}
const KIND_ORDER: Array[String] = ["straight", "curve"]
const KIND_NAMES := {"straight": "直軌", "curve": "彎道"}
## 玩家的腳大約在節點原點下方這麼多像素，用腳的位置判斷站在哪一格
const FEET_OFFSET := Vector2(0, 8)

var floor_layer: TileMapLayer
var rail_layer: TileMapLayer
var player: Node2D
## 還沒放下去的零件數量：種類 → 數量
var inventory := {}
## 已經放下去的零件：格子座標 → 種類
var placed := {}
var selected_kind := "straight"
## 每一種零件各自記住目前轉到哪個方向
var rotations := {"straight": 0, "curve": 0}

var _ghost: Sprite2D
var _target := Vector2i.ZERO
var _target_state := -1

func setup(p_floor_layer: TileMapLayer, p_rail_layer: TileMapLayer, parts: Dictionary, p_player: Node2D) -> void:
	floor_layer = p_floor_layer
	rail_layer = p_rail_layer
	player = p_player
	for kind in KIND_ORDER:
		inventory[kind] = int(parts.get(kind, 0))
	if inventory[selected_kind] <= 0:
		for kind in KIND_ORDER:
			if inventory[kind] > 0:
				selected_kind = kind
				break

	_ghost = Sprite2D.new()
	_ghost.name = "Ghost"
	var source := rail_layer.tile_set.get_source(0) as TileSetAtlasSource
	_ghost.texture = source.texture
	_ghost.region_enabled = true
	_ghost.scale = rail_layer.global_scale
	_ghost.modulate = Color(1, 1, 1, 0.6)
	_ghost.visible = false
	add_child(_ghost)

## 這一關拿得到的種類（數量不是 0 的）
func available_kinds() -> Array[String]:
	var kinds: Array[String] = []
	for kind in KIND_ORDER:
		if inventory[kind] + placed_count(kind) > 0:
			kinds.append(kind)
	return kinds

func placed_count(kind: String) -> int:
	var count := 0
	for cell in placed:
		if placed[cell] == kind:
			count += 1
	return count

func selected_symbol() -> String:
	var options: Array = SHAPES[selected_kind]
	return options[rotations[selected_kind] % options.size()]

func select_kind(kind: String) -> void:
	if not SHAPES.has(kind) or kind == selected_kind:
		return
	selected_kind = kind
	changed.emit()

## 換成下一種拿得到的零件
func cycle_kind() -> void:
	var kinds := available_kinds()
	if kinds.size() < 2:
		return
	select_kind(kinds[(kinds.find(selected_kind) + 1) % kinds.size()])

func rotate_selected(step: int) -> void:
	var count: int = SHAPES[selected_kind].size()
	rotations[selected_kind] = posmod(rotations[selected_kind] + step, count)
	changed.emit()

## 玩家面對的那一格（圖層的格子座標）：玩家面前伸手碰得到的那一點所在的格子
func target_cell() -> Vector2i:
	if player == null:
		return Vector2i.ZERO
	if player.has_method("reach_point"):
		return _world_to_cell(player.reach_point())
	var facing := Vector2.DOWN
	if player.has_method("get_facing"):
		facing = player.get_facing()
	return _world_to_cell(player.global_position + FEET_OFFSET) + Vector2i(facing)

## 這一格現在能不能放目前選的零件
func can_place(cell: Vector2i) -> bool:
	return inventory.get(selected_kind, 0) > 0 \
		and floor_layer.get_cell_source_id(cell) != -1 \
		and rail_layer.get_cell_source_id(cell) == -1 \
		and not _is_cell_blocked(cell) \
		and not _any_cart_moving()

func can_remove(cell: Vector2i) -> bool:
	return placed.has(cell) and not _is_cell_blocked(cell) and not _any_cart_moving()

## 對面對的那一格動作：是自己放的零件就拆除，否則放下目前選的零件。成功回傳 true
func act() -> bool:
	var cell := target_cell()
	if placed.has(cell):
		if remove(cell):
			AudioManager.play_sfx("rail_remove")
			return true
	elif place_selected(cell):
		AudioManager.play_sfx("rail_place")
		return true
	AudioManager.play_sfx("push_fail")
	return false

## 把指定的零件放到這一格（格子座標是圖層的座標）。成功回傳 true
func place(cell: Vector2i, kind: String, rotation_index: int) -> bool:
	if SHAPES.has(kind):
		selected_kind = kind
		rotations[kind] = posmod(rotation_index, SHAPES[kind].size())
	return place_selected(cell)

func place_selected(cell: Vector2i) -> bool:
	if not can_place(cell):
		return false
	rail_layer.set_cell(cell, 0, LevelData.RAIL_ATLAS[selected_symbol()])
	placed[cell] = selected_kind
	inventory[selected_kind] -= 1
	_after_change()
	piece_changed.emit(_cell_to_world(cell), true)
	return true

func remove(cell: Vector2i) -> bool:
	if not can_remove(cell):
		return false
	inventory[placed[cell]] += 1
	placed.erase(cell)
	rail_layer.erase_cell(cell)
	_after_change()
	piece_changed.emit(_cell_to_world(cell), false)
	return true

func _after_change() -> void:
	LevelData.refresh_straights(rail_layer)
	_target_state = -1
	changed.emit()

func _is_cell_blocked(cell: Vector2i) -> bool:
	for group in ["minecart", "breakable"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is Node2D and _world_to_cell(node.global_position) == cell:
				return true
	return false

func _any_cart_moving() -> bool:
	for cart in get_tree().get_nodes_in_group("minecart"):
		if cart.get("is_moving"):
			return true
	return false

func _world_to_cell(world_pos: Vector2) -> Vector2i:
	return rail_layer.local_to_map(rail_layer.to_local(world_pos))

func _cell_to_world(cell: Vector2i) -> Vector2:
	return rail_layer.to_global(rail_layer.map_to_local(cell))

func _unhandled_input(event: InputEvent) -> void:
	# 按鍵對應在 project.godot：rail_act（Z／手把 X）、rail_rotate（X／手把 Y）、rail_cycle（C／手把 B）
	if event.is_action_pressed("rail_act"):
		act()
	elif event.is_action_pressed("rail_rotate"):
		rotate_selected(1)
	elif event.is_action_pressed("rail_cycle"):
		cycle_kind()
	else:
		return
	get_viewport().set_input_as_handled()

## 目標格子的狀態：0 什麼都不能做、1 可以放、2 可以拆
func _state_of(cell: Vector2i) -> int:
	if can_remove(cell):
		return 2
	return 1 if can_place(cell) else 0

func _process(_delta: float) -> void:
	if _ghost == null:
		return
	# 玩家移動、礦車移動、石頭碎掉都會改變目標格子和能做的事，所以每個 frame 檢查
	var cell := target_cell()
	var state := _state_of(cell)
	var atlas: Vector2i = LevelData.RAIL_ATLAS[selected_symbol()]
	var tile_size := Vector2(rail_layer.tile_set.tile_size)
	_ghost.region_rect = Rect2(Vector2(atlas) * tile_size, tile_size)
	_ghost.visible = state == 1
	_ghost.global_position = _cell_to_world(cell)
	if cell != _target or state != _target_state:
		_target = cell
		_target_state = state
		queue_redraw()

func _draw() -> void:
	if rail_layer == null:
		return
	var size := Vector2(rail_layer.tile_set.tile_size) * rail_layer.global_scale.abs()
	# 自己放的零件：四個角畫上黃色標記，和關卡原本的鐵軌區分
	for cell: Vector2i in placed:
		_draw_corners(cell, size, Color(1.0, 0.85, 0.3, 0.9), 3.0)
	# 面對的格子：可以放是白框，可以拆是紅框
	if _target_state == 1:
		_draw_corners(_target, size, Color(1, 1, 1, 0.9), 3.0)
	elif _target_state == 2:
		draw_rect(Rect2(to_local(_cell_to_world(_target)) - size / 2.0, size), Color(1.0, 0.4, 0.35, 0.9), false, 3.0)

func _draw_corners(cell: Vector2i, size: Vector2, color: Color, width: float) -> void:
	var arm := size.x * 0.22
	var top_left := to_local(_cell_to_world(cell)) - size / 2.0
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var p: Vector2 = top_left + corner * size
		var dx := arm if corner.x == 0 else -arm
		var dy := arm if corner.y == 0 else -arm
		draw_line(p, p + Vector2(dx, 0), color, width)
		draw_line(p, p + Vector2(0, dy), color, width)
