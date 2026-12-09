extends Node

## 關卡控制：計算寶石與推動次數、顯示 HUD、全部收集時顯示完成訊息、按 R 重新開始。
## 掛在關卡場景的根節點上。勝負條件還在討論（#10），這裡先用「收集全部寶石」當作過關。

## 地板圖層。開始時會在「看得到的地板格子」外圍自動產生看不見的牆，玩家和礦車都出不去
@export var floor_layer: TileMapLayer
@export var build_floor_walls := true

var gems_total := 0
var gems_collected := 0
var push_count := 0
var is_cleared := false

var _status_label: Label
var _message_label: Label

func _ready() -> void:
	if floor_layer == null:
		floor_layer = get_node_or_null("floor") as TileMapLayer
	if build_floor_walls and floor_layer != null:
		_build_floor_walls()
	_build_hud()
	for gem in get_tree().get_nodes_in_group("gems"):
		gems_total += 1
		gem.collected.connect(_on_gem_collected)
	for cart in get_tree().get_nodes_in_group("minecart"):
		if cart.has_signal("pushed"):
			cart.pushed.connect(_on_cart_pushed)
	_refresh_hud()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_level"):
		get_viewport().set_input_as_handled()
		restart()

func restart() -> void:
	AudioManager.stop_all_held()
	AudioManager.play_sfx("transition")
	get_tree().reload_current_scene()

func _on_gem_collected(_gem: Node) -> void:
	gems_collected += 1
	AudioManager.play_sfx("gem_pickup")
	if gems_total > 0 and gems_collected >= gems_total and not is_cleared:
		is_cleared = true
		# 稍微延後，讓過關音效接在最後一顆寶石的音效後面
		AudioManager.play_sfx("level_clear", 0.25)
	_refresh_hud()

func _on_cart_pushed() -> void:
	if is_cleared:
		return
	push_count += 1
	_refresh_hud()

## 在地板外圍的每一格放一個看不見的方塊碰撞（第 1 層、walls 群組）
func _build_floor_walls() -> void:
	var walkable := {}
	for cell in floor_layer.get_used_cells():
		if _is_visible_tile(cell):
			walkable[cell] = true

	var wall_cells := {}
	for cell in walkable:
		for offset in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var neighbor: Vector2i = cell + offset
			if not walkable.has(neighbor):
				wall_cells[neighbor] = true

	var walls := StaticBody2D.new()
	walls.name = "FloorWalls"
	walls.collision_layer = 1
	walls.collision_mask = 0
	walls.add_to_group("walls")
	add_child(walls)

	var cell_size := Vector2(floor_layer.tile_set.tile_size) * floor_layer.global_scale
	for cell in wall_cells:
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = cell_size.abs()
		shape.shape = rect
		shape.position = floor_layer.to_global(floor_layer.map_to_local(cell))
		walls.add_child(shape)

## 完全透明的圖塊（例如誤畫上去的空白格）不算地板
func _is_visible_tile(cell: Vector2i) -> bool:
	var source := floor_layer.tile_set.get_source(floor_layer.get_cell_source_id(cell)) as TileSetAtlasSource
	if source == null or source.texture == null:
		return true
	var image := source.texture.get_image()
	if image == null:
		return true
	var region := source.get_tile_texture_region(floor_layer.get_cell_atlas_coords(cell))
	if image.is_compressed():
		image.decompress()
	var used := image.get_region(region).get_used_rect()
	return used.size != Vector2i.ZERO

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)

	_status_label = Label.new()
	_status_label.position = Vector2(16, 12)
	_status_label.add_theme_font_size_override("font_size", 20)
	_status_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_status_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(_status_label)

	_message_label = Label.new()
	_message_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message_label.position.y = 48
	_message_label.add_theme_font_size_override("font_size", 28)
	_message_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_message_label.add_theme_constant_override("outline_size", 8)
	layer.add_child(_message_label)

func _refresh_hud() -> void:
	_status_label.text = "寶石 %d / %d　推動 %d 次　R 重新開始" % [gems_collected, gems_total, push_count]
	_message_label.text = "全部寶石收集完成！共推動 %d 次" % push_count if is_cleared else ""
