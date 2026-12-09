extends Node

## 關卡控制：依 levels.gd 的資料建立關卡、計算寶石與推動次數、顯示 HUD、
## 全部收集時過關並切到下一關、按 R 重新開始。
## 掛在關卡場景的根節點上。勝負條件還在討論（#10），這裡先用「收集全部寶石」當作過關。

const LevelData := preload("res://Assets/Script/levels.gd")
const MINECART_SCENE := preload("res://Assets/Scenes/Minecart.tscn")
const GEM_SCRIPT := preload("res://Assets/Script/gem.gd")
const ROCK_SCRIPT := preload("res://Assets/Script/breakable_rock.gd")
const RAIL_BUILDER_SCRIPT := preload("res://Assets/Script/rail_builder.gd")
const GATE_SCRIPT := preload("res://Assets/Script/gate.gd")
const SWITCH_SCRIPT := preload("res://Assets/Script/rail_switch.gd")
const GAME_TITLE := "礦坑推推車"
## 有兩台礦車的關卡，用顏色區分礦車和各自的終點：1 號紅、2 號藍
const CART_TINTS := {1: Color(1.0, 0.72, 0.72), 2: Color(0.62, 0.8, 1.0)}
const GOAL_LABEL_COLORS := {1: Color("ff8fa3"), 2: Color("8fc2ff")}
## 把紅色的終點圖示換成藍色（交換顏色通道）
const BLUE_SHADER := "shader_type canvas_item;
void fragment() {
	COLOR = texture(TEXTURE, UV).gbra;
}
"
const OBJECT_TEXTURE := preload("res://Assets/Image/MineCar.png")
## 三種寶石在 MineCar.png 裡的位置，依序輪流使用
const GEM_REGIONS: Array[Rect2] = [Rect2(80, 32, 16, 16), Rect2(96, 32, 16, 16), Rect2(112, 32, 16, 16)]
const GEM_SCALE := 3.0
const FLOOR_ATLAS_ORIGIN := Vector2i(2, 16) # 2×2 的棋盤格地板
## 起點（綠）與終點（紅）的圖示在圖集裡的位置，畫成比一格小一點，才看得到底下的鐵軌
const START_ATLAS := Vector2i(19, 14)
const GOAL_ATLAS := Vector2i(17, 14)
const MARKER_SCALE := 2.0
## 背景圖用同一個倍率放大（原本的場景把它橫向拉寬了），並把礦坑的中心對準關卡的中心
const BACKGROUND_SCALE := 4.5
const BACKGROUND_PIT_CENTER := Vector2(120.6, 126.3) # 礦坑中心在背景圖裡的像素位置

## 目前在第幾關（從 0 算）。重新載入場景時要保留，所以用 static
static var level_index := 0
## 已經過關的關卡成績：關卡編號 → {"pushes": 推動次數, "stars": 星數}，重玩同一關會蓋掉
static var results := {}
## 標題畫面只在第一次進遊戲時顯示
static var title_seen := false

static func total_pushes() -> int:
	var total := 0
	for index in results:
		total += int(results[index]["pushes"])
	return total

static func total_stars() -> int:
	var total := 0
	for index in results:
		total += int(results[index]["stars"])
	return total

## 地板圖層。開始時會在「看得到的地板格子」外圍自動產生看不見的牆，玩家和礦車都出不去
@export var floor_layer: TileMapLayer
@export var build_floor_walls := true
## 鐵軌圖層；沒指定時用叫 rail_textrue 的子節點
@export var rail_layer: TileMapLayer
## 開啟時用 levels.gd 的資料蓋掉場景裡畫的地圖與擺好的礦車、寶石。
## 想直接測試在編輯器裡畫的場景時關掉。
@export var use_level_data := true

var gems_total := 0
var gems_collected := 0
var push_count := 0
var is_cleared := false

## 關卡左上角那一格的格子座標（關卡資料的 (0, 0)）
var level_origin := Vector2i.ZERO
## 終點：礦車編號 → 終點的格子座標（圖層座標）。每台礦車要停在自己的終點上
var goals := {}
## 這一關拿到的星數，過關時才算
var stars := 0

## 放置鐵軌的控制節點；這一關沒有零件時是 null
var rail_builder: Node2D

var _level := {}
var _status_label: Label
var _message_label: Label
var _hint_label: Label
var _overlay: CanvasLayer

func _ready() -> void:
	if floor_layer == null:
		floor_layer = get_node_or_null("floor") as TileMapLayer
	if rail_layer == null:
		rail_layer = get_node_or_null("rail_textrue") as TileMapLayer
	if use_level_data and floor_layer != null and rail_layer != null:
		level_index = clampi(level_index, 0, LevelData.LEVELS.size() - 1)
		_build_level(LevelData.LEVELS[level_index])
	if build_floor_walls and floor_layer != null:
		_build_floor_walls()
	_build_hud()
	for gem in get_tree().get_nodes_in_group("gems"):
		gems_total += 1
		gem.collected.connect(_on_gem_collected)
	for cart in get_tree().get_nodes_in_group("minecart"):
		if cart.has_signal("pushed"):
			cart.pushed.connect(_on_cart_pushed)
		if cart.has_signal("stopped"):
			cart.stopped.connect(_check_cleared)
	_refresh_hud()
	if use_level_data and not title_seen and level_index == 0:
		_show_title()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_level"):
		get_viewport().set_input_as_handled()
		restart()
		return
	if not use_level_data or not event is InputEventKey or not event.pressed or event.echo:
		return
	match (event as InputEventKey).keycode:
		KEY_ENTER, KEY_KP_ENTER:
			if _overlay != null and not is_cleared:
				get_viewport().set_input_as_handled()
				_close_title()
			elif is_cleared:
				get_viewport().set_input_as_handled()
				next_level()
		# 測試用：不用過關就能換關
		KEY_PAGEDOWN:
			get_viewport().set_input_as_handled()
			go_to_level(level_index + 1)
		KEY_PAGEUP:
			get_viewport().set_input_as_handled()
			go_to_level(level_index - 1)

func restart() -> void:
	AudioManager.stop_all_held()
	AudioManager.play_sfx("transition")
	get_tree().reload_current_scene()

func is_last_level() -> bool:
	return level_index >= LevelData.LEVELS.size() - 1

## 過關後進下一關；最後一關過關後回到第一關，並把累計次數歸零
func next_level() -> void:
	if is_last_level():
		results.clear()
		go_to_level(0)
	else:
		go_to_level(level_index + 1)

func go_to_level(index: int) -> void:
	level_index = clampi(index, 0, LevelData.LEVELS.size() - 1)
	restart()

## 關卡資料的座標（第幾欄、第幾列）→ 該格中心的世界座標
func level_cell_to_world(level_cell: Vector2i) -> Vector2:
	return floor_layer.to_global(floor_layer.map_to_local(level_origin + level_cell))

## 把場景裡原本的地圖、礦車、寶石清掉，照關卡資料重新擺
func _build_level(data: Dictionary) -> void:
	_level = data
	for node in get_tree().get_nodes_in_group("minecart") + get_tree().get_nodes_in_group("gems"):
		node.get_parent().remove_child(node)
		node.queue_free()
	floor_layer.clear()
	rail_layer.clear()

	var tiles: Array = data["tiles"]
	var things: Array = data["things"]
	var width := 0
	for row: String in tiles:
		width = maxi(width, row.length())

	# 關卡大致放在鏡頭附近，再把鏡頭和背景移到關卡的正中央
	var camera := get_node_or_null("Camera2D") as Camera2D
	var center := camera.global_position if camera != null else floor_layer.global_position
	var tile_size := Vector2(floor_layer.tile_set.tile_size)
	var center_cell := floor_layer.to_local(center) / tile_size
	level_origin = Vector2i((center_cell - Vector2(width, tiles.size()) / 2.0).round())
	var level_center := floor_layer.to_global((Vector2(level_origin) + Vector2(width, tiles.size()) / 2.0) * tile_size)
	if camera != null:
		camera.global_position = level_center
	var background := get_node_or_null("Sprite2D") as Sprite2D
	if background != null and background.texture != null:
		background.scale = Vector2(BACKGROUND_SCALE, BACKGROUND_SCALE)
		var pit_offset := BACKGROUND_PIT_CENTER - background.region_rect.position - background.region_rect.size / 2.0
		background.global_position = level_center - pit_offset * BACKGROUND_SCALE
		# 背景圖蓋不到的兩側用圖的邊緣顏色填滿
		var image := background.texture.get_image()
		if image != null:
			if image.is_compressed():
				image.decompress()
			RenderingServer.set_default_clear_color(image.get_pixel(0, 0))

	for y in tiles.size():
		var row: String = tiles[y]
		for x in row.length():
			var symbol := row[x]
			if symbol == "#" or symbol == " ":
				continue
			var cell := level_origin + Vector2i(x, y)
			floor_layer.set_cell(cell, 0, FLOOR_ATLAS_ORIGIN + Vector2i(posmod(cell.x, 2), posmod(cell.y, 2)))
			if LevelData.RAIL_ATLAS.has(symbol):
				rail_layer.set_cell(cell, 0, LevelData.RAIL_ATLAS[symbol])
			elif symbol != ".":
				push_error("關卡「%s」的 tiles 有不認得的符號：%s" % [data.get("name", ""), symbol])
	LevelData.refresh_straights(rail_layer)

	var gem_count := 0
	var cell_px := (tile_size * floor_layer.global_scale).abs()
	var two_carts := false
	for row: String in things:
		if "D" in row:
			two_carts = true
	for y in things.size():
		var row: String = things[y]
		for x in row.length():
			var world_pos := level_cell_to_world(Vector2i(x, y))
			match row[x]:
				"G", "H":
					var goal_id := 1 if row[x] == "G" else 2
					goals[goal_id] = level_origin + Vector2i(x, y)
					_add_marker(GOAL_ATLAS, world_pos, "Goal%d" % goal_id, "終點", goal_id, two_carts)
				"C", "D":
					var cart_id := 1 if row[x] == "C" else 2
					_add_marker(START_ATLAS, world_pos, "Start%d" % cart_id, "起點", cart_id, two_carts)
					var cart: Node2D = MINECART_SCENE.instantiate()
					cart.position = world_pos
					cart.set_meta("cart_id", cart_id)
					if two_carts:
						cart.modulate = CART_TINTS[cart_id]
					add_child(cart)
				"o":
					var switch: Node2D = SWITCH_SCRIPT.new()
					switch.cell_size = cell_px
					switch.position = world_pos
					add_child(switch)
				"T":
					var gate: Node2D = GATE_SCRIPT.new()
					gate.cell_size = cell_px
					gate.position = world_pos
					add_child(gate)
				"*":
					var gem: Sprite2D = GEM_SCRIPT.new()
					gem.name = "Gem%d" % (gem_count + 1)
					gem.texture = OBJECT_TEXTURE
					gem.region_enabled = true
					gem.region_rect = GEM_REGIONS[gem_count % GEM_REGIONS.size()]
					gem.scale = Vector2(GEM_SCALE, GEM_SCALE)
					gem.position = world_pos
					add_child(gem)
					gem_count += 1
				"X":
					var rock: StaticBody2D = ROCK_SCRIPT.new()
					rock.cell_size = (Vector2(floor_layer.tile_set.tile_size) * floor_layer.global_scale).abs()
					rock.position = world_pos
					add_child(rock)
				"P":
					var player := get_tree().get_first_node_in_group("player") as Node2D
					if player != null:
						player.global_position = world_pos

	var parts: Dictionary = data.get("parts", {})
	if not parts.is_empty():
		rail_builder = RAIL_BUILDER_SCRIPT.new()
		rail_builder.name = "RailBuilder"
		add_child(rail_builder)
		rail_builder.setup(floor_layer, rail_layer, parts, get_tree().get_first_node_in_group("player") as Node2D)
		rail_builder.changed.connect(_refresh_hud)

func _on_gem_collected(gem: Node) -> void:
	gems_collected += 1
	AudioManager.play_sfx("gem_pickup")
	var cart: Node = gem.get("collected_by")
	if cart != null and cart.has_method("add_cargo") and gem is Sprite2D:
		cart.add_cargo(gem.texture, gem.region_rect)
	_check_cleared()
	_refresh_hud()

## 過關條件：寶石全部收集，而且每台礦車都停在自己的終點上
func _check_cleared() -> void:
	if is_cleared or gems_total <= 0 or gems_collected < gems_total:
		return
	if not _all_goals_reached():
		_refresh_hud()
		return
	is_cleared = true
	stars = _stars_for(push_count)
	results[level_index] = {"pushes": push_count, "stars": stars}
	if use_level_data and is_last_level():
		get_tree().create_timer(1.2).timeout.connect(_show_ending)
	# 稍微延後，讓過關音效接在最後一顆寶石的音效後面
	AudioManager.play_sfx("level_clear", 0.25)
	_refresh_hud()

func _all_goals_reached() -> bool:
	for cart_id in goals:
		var reached := false
		for cart in get_tree().get_nodes_in_group("minecart"):
			if cart is Node2D and int(cart.get_meta("cart_id", 1)) == cart_id and not cart.get("is_moving") \
					and floor_layer.local_to_map(floor_layer.to_local(cart.global_position)) == goals[cart_id]:
				reached = true
		if not reached:
			return false
	return true

## 推動次數換成星數：不超過目標 3 顆星，多 1～2 次 2 顆星，其餘 1 顆星。沒設目標的關卡一律 3 顆星
func _stars_for(pushes: int) -> int:
	var par := int(_level.get("par", 0))
	if par <= 0 or pushes <= par:
		return 3
	return 2 if pushes <= par + 2 else 1

func _stars_text(count: int) -> String:
	return "★".repeat(count) + "☆".repeat(3 - count)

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

	_hint_label = Label.new()
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_label.position.y -= 16
	_hint_label.add_theme_font_size_override("font_size", 18)
	_hint_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint_label.add_theme_constant_override("outline_size", 6)
	_hint_label.text = _level.get("hint", "")
	layer.add_child(_hint_label)

func _refresh_hud() -> void:
	var par := int(_level.get("par", 0))
	var push_text := "推動 %d 次（目標 %d 次）" % [push_count, par] if par > 0 else "推動 %d 次" % push_count
	var status := "寶石 %d / %d　%s　R 重新開始" % [gems_collected, gems_total, push_text]
	if _level.is_empty():
		_status_label.text = status
		_message_label.text = "全部寶石收集完成！共推動 %d 次" % push_count if is_cleared else ""
		return
	_status_label.text = "第 %d / %d 關　%s\n%s%s" % [level_index + 1, LevelData.LEVELS.size(), _level.get("name", ""), status, _parts_text()]
	if not is_cleared:
		_message_label.text = "寶石收齊了，把礦車送到終點" if not goals.is_empty() and gems_total > 0 and gems_collected >= gems_total else ""
	elif is_last_level():
		_message_label.text = "過關！推動 %d 次　%s" % [push_count, _stars_text(stars)]
	else:
		_message_label.text = "過關！推動 %d 次　%s\n按 Enter 到下一關" % [push_count, _stars_text(stars)]

## HUD 的零件那兩行：各種零件剩幾塊（【】是目前選的）與操作說明。這一關沒有零件時是空字串
func _parts_text() -> String:
	if rail_builder == null:
		return ""
	var items: Array[String] = []
	for kind: String in rail_builder.KIND_ORDER:
		if rail_builder.inventory[kind] + rail_builder.placed_count(kind) == 0:
			continue
		var text := "%s ×%d" % [rail_builder.KIND_NAMES[kind], rail_builder.inventory[kind]]
		items.append("【%s】" % text if kind == rail_builder.selected_kind else text)
	return "\n零件　%s\nZ 放置／拆除　X 旋轉　C 切換零件" % "　".join(items)

## 起點或終點的圖示：畫在鐵軌上面、礦車下面
func _add_marker(atlas: Vector2i, world_pos: Vector2, marker_name: String, caption: String, cart_id: int, two_carts: bool) -> void:
	var source := floor_layer.tile_set.get_source(0) as TileSetAtlasSource
	var tile_size := Vector2(floor_layer.tile_set.tile_size)
	var marker := Sprite2D.new()
	marker.name = marker_name
	marker.texture = source.texture
	marker.region_enabled = true
	marker.region_rect = Rect2(Vector2(atlas) * tile_size, tile_size)
	marker.scale = Vector2(MARKER_SCALE, MARKER_SCALE)
	marker.modulate.a = 0.9
	marker.position = world_pos
	if atlas == GOAL_ATLAS and cart_id == 2:
		var shader := Shader.new()
		shader.code = BLUE_SHADER
		var blue := ShaderMaterial.new()
		blue.shader = shader
		marker.material = blue
	add_child(marker)

	# 圖示會被停在上面的礦車擋住，所以在格子上緣再放一個蓋在礦車上面的文字標示
	var label := Label.new()
	label.text = caption
	label.z_index = 2
	label.add_theme_font_size_override("font_size", 13)
	var label_color := Color("9df29d")
	if atlas == GOAL_ATLAS or two_carts:
		label_color = GOAL_LABEL_COLORS[cart_id]
	label.add_theme_color_override("font_color", label_color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var cell_px := (tile_size * floor_layer.global_scale).abs()
	label.size = Vector2(cell_px.x, 16)
	label.position = world_pos + Vector2(-cell_px.x / 2.0, -cell_px.y / 2.0 - 12.0)
	add_child(label)

## 蓋住整個畫面的說明畫面（標題、全破）。回傳放文字的容器
func _show_overlay(title: String, body: String, footer: String) -> void:
	if _overlay != null:
		_overlay.queue_free()
	_overlay = CanvasLayer.new()
	_overlay.name = "Overlay"
	_overlay.layer = 10
	add_child(_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.06, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 28)
	_overlay.add_child(box)
	for entry in [[title, 64, Color("ffd166")], [body, 22, Color.WHITE], [footer, 26, Color("9df29d")]]:
		var label := Label.new()
		label.text = entry[0]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", entry[1])
		label.add_theme_color_override("font_color", entry[2])
		label.add_theme_color_override("font_outline_color", Color.BLACK)
		label.add_theme_constant_override("outline_size", 8)
		box.add_child(label)

func _set_player_active(active: bool) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		player.set_physics_process(active)

func _show_title() -> void:
	_set_player_active(false)
	_show_overlay(GAME_TITLE,
		"鋪好鐵軌，把礦車推出去，收集全部寶石並送到終點\n\n方向鍵　移動　　　空白鍵　推礦車\nZ　放置／拆除鐵軌　　X　旋轉　　C　切換零件\nR　重來這一關",
		"按 Enter 開始")

func _close_title() -> void:
	title_seen = true
	_set_player_active(true)
	if _overlay != null:
		_overlay.queue_free()
		_overlay = null

func _show_ending() -> void:
	if not is_cleared:
		return
	_show_overlay("全部過關！",
		"總共推動 %d 次\n星星 %d / %d" % [total_pushes(), total_stars(), LevelData.LEVELS.size() * 3],
		"按 Enter 從第一關再玩一次")
