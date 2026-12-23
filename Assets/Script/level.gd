extends Node2D

## 關卡控制：依 levels.gd 的資料建立關卡、計算寶石與推動次數、判定過關與星數。
## 介面（HUD、選單、說明）交給 game_ui.gd，畫面特效交給 fx.gd，進度存檔在 progress.gd。
## 掛在關卡場景的根節點上。

const LevelData := preload("res://Assets/Script/levels.gd")
const MINECART_SCENE := preload("res://Assets/Scenes/Minecart.tscn")
const GEM_SCRIPT := preload("res://Assets/Script/gem.gd")
const ROCK_SCRIPT := preload("res://Assets/Script/breakable_rock.gd")
const RAIL_BUILDER_SCRIPT := preload("res://Assets/Script/rail_builder.gd")
const GATE_SCRIPT := preload("res://Assets/Script/gate.gd")
const SWITCH_SCRIPT := preload("res://Assets/Script/rail_switch.gd")
const UI_SCRIPT := preload("res://Assets/Script/game_ui.gd")
const FX_SCRIPT := preload("res://Assets/Script/fx.gd")
const DEBUG_SCRIPT := preload("res://Assets/Script/debug_panel.gd")
const Progress := preload("res://Assets/Script/progress.gd")
## 三種寶石的代表色，收集時的粒子用
const GEM_COLORS: Array[Color] = [Color("5fd3f3"), Color("e86cf0"), Color("e5486f")]
## 有兩台礦車的關卡，用顏色區分礦車和各自的起點、終點：1 號紅、2 號藍。
## 只染礦車本身（self_modulate），車斗裡的寶石維持原色
const CART_TINTS := {1: Color(1.0, 0.5, 0.5), 2: Color(0.55, 0.75, 1.0)}
const GOAL_LABEL_COLORS := {1: Color("ff8fa3"), 2: Color("8fc2ff")}
## 交換顏色通道來換圖示的顏色：終點（紅）→ 藍；起點（綠）→ 紅或藍
const RECOLOR_SWIZZLES := {"red_to_blue": "gbra", "green_to_red": "grba", "green_to_blue": "rbga"}
const OBJECT_TEXTURE := preload("res://Assets/Image/MineCar.png")
## 三種寶石在 MineCar.png 裡的位置，依序輪流使用
const GEM_REGIONS: Array[Rect2] = [Rect2(80, 32, 16, 16), Rect2(96, 32, 16, 16), Rect2(112, 32, 16, 16)]
const GEM_SCALE := 3.0
const FLOOR_ATLAS_ORIGIN := Vector2i(2, 16) # 2×2 的棋盤格地板
## 起點（綠）與終點（紅）的圖示在圖集裡的位置，畫成比一格小一點，才看得到底下的鐵軌
const START_ATLAS := Vector2i(19, 14)
const GOAL_ATLAS := Vector2i(17, 14)
const MARKER_SCALE := 2.0
## 繪製順序（z_index）。根節點開啟 y_sort，同一個 z 的節點依 y 座標排序，畫面上越下面的越後畫：
## 地板與鐵軌最底下；起點終點圖示、寶石、開關這些貼在地上的東西在上面一層；
## 放鐵軌的預覽與已放零件的角框再上面一層；
## 玩家、礦車、石頭、閘門這些站著的東西同一層，彼此依位置前後遮擋；文字標示、特效再上面
const Z_GROUND := -3
const Z_ON_GROUND := -2
const Z_RAIL_PREVIEW := -1
const Z_STANDING := 0
const Z_LABEL := 2
## 背景圖用同一個倍率放大（原本的場景把它橫向拉寬了），並把礦坑的中心對準關卡的中心
const BACKGROUND_SCALE := 4.5
const BACKGROUND_PIT_CENTER := Vector2(120.6, 126.3) # 礦坑中心在背景圖裡的像素位置
## 鏡頭對準關卡中央再往下偏這麼多（世界座標），讓關卡在畫面上偏上一點。
## 下方疊著零件列與兩行的提示，不偏的話 7 列高的關卡最下排會被零件列擋住
const CAMERA_DOWN_SHIFT := 24.0

## 目前在第幾關（從 0 算）。重新載入場景時要保留，所以用 static
static var level_index := 0
## 已經過關的關卡成績：關卡編號 → {"pushes": 推動次數, "stars": 星數}，重玩同一關會蓋掉
static var results := {}
## 主選單只在還沒看過時顯示：第一次進遊戲，或從選單選「回主選單」之後
static var title_seen := false
## 測試用：不是空的時候，用這份資料取代 levels.gd 裡目前這一關，方便單獨測某個機關
static var override_level := {}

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

## 介面與特效
var ui: CanvasLayer
var fx: Node2D

var _level := {}
var _level_center := Vector2.ZERO
## 這一關過關要不要記進存檔。用 override_level 載入的測試關卡不記
var _records_progress := false
## 起點、終點的文字標示。標示要蓋在停著的礦車上面，但不能蓋住玩家，所以玩家的圖案和它重疊時淡出
var _marker_labels: Array[Label] = []
const LABEL_FADED_ALPHA := 0.0
const LABEL_FADE_SPEED := 12.0

func _ready() -> void:
	# 上一個場景可能是在選單開著（暫停）或頓格途中離開的
	get_tree().paused = false
	Engine.time_scale = 1.0
	fx = FX_SCRIPT.new()
	fx.name = "Fx"
	fx.camera = get_node_or_null("Camera2D") as Camera2D
	add_child(fx)
	if floor_layer == null:
		floor_layer = get_node_or_null("floor") as TileMapLayer
	if rail_layer == null:
		rail_layer = get_node_or_null("rail_textrue") as TileMapLayer
	y_sort_enabled = true
	for layer in [floor_layer, rail_layer]:
		if layer != null:
			layer.z_index = Z_GROUND
	_records_progress = use_level_data and override_level.is_empty()
	if use_level_data and floor_layer != null and rail_layer != null:
		level_index = clampi(level_index, 0, LevelData.LEVELS.size() - 1)
		_build_level(LevelData.LEVELS[level_index] if override_level.is_empty() else override_level)
	if build_floor_walls and floor_layer != null:
		_build_floor_walls()
	ui = UI_SCRIPT.new()
	ui.name = "GameUI"
	add_child(ui)
	ui.setup(self)
	var debug_panel := DEBUG_SCRIPT.new()
	debug_panel.name = "DebugPanel"
	add_child(debug_panel)
	debug_panel.setup(self)
	for gem in get_tree().get_nodes_in_group("gems"):
		gems_total += 1
		gem.collected.connect(_on_gem_collected)
	for cart in get_tree().get_nodes_in_group("minecart"):
		if cart.has_signal("pushed"):
			cart.pushed.connect(_on_cart_pushed.bind(cart))
		if cart.has_signal("stopped"):
			cart.stopped.connect(_check_cleared)
		if cart.has_signal("impact"):
			cart.impact.connect(fx.cart_impact)
		if cart.has_signal("trail"):
			cart.trail.connect(_on_cart_trail)
	_refresh_ui()
	if use_level_data and not title_seen:
		title_seen = true
		ui.show_main_menu()

func _refresh_ui() -> void:
	if ui != null:
		ui.refresh()

## 目前這一關的資料（levels.gd 裡的那一筆）
func level_data() -> Dictionary:
	return _level

## 介面選了會影響關卡的項目時呼叫
func ui_action(id: String) -> void:
	match id:
		"start":
			# 有進度就從還沒過的那一關開始；已經在那一關而且還沒動過就直接開始
			var target := mini(Progress.unlocked - 1, LevelData.LEVELS.size() - 1) if Progress.has_progress() else 0
			if target != level_index or push_count > 0 or is_cleared:
				go_to_level(target)
		"next":
			next_level()
		"restart":
			restart()
		"main_menu":
			title_seen = false
			restart()
		"quit":
			get_tree().quit()
		_:
			if id.begins_with("level:"):
				go_to_level(int(id.trim_prefix("level:")))
			elif id.begins_with("skip:"):
				go_to_level(level_index + int(id.trim_prefix("skip:")))

func restart() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	AudioManager.stop_all_held()
	AudioManager.play_sfx("transition")
	get_tree().reload_current_scene()

func is_last_level() -> bool:
	return level_index >= LevelData.LEVELS.size() - 1

## 過關後進下一關（最後一關的過關選單是「看結果」，不會走到這裡）
func next_level() -> void:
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
	_level_center = level_center
	if camera != null:
		camera.global_position = level_center + Vector2(0, CAMERA_DOWN_SHIFT)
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
					add_child(cart)
					if two_carts:
						var cart_sprite := cart.get_node_or_null("Sprite2D") as CanvasItem
						if cart_sprite != null:
							cart_sprite.self_modulate = CART_TINTS[cart_id]
				"o":
					var switch: Node2D = SWITCH_SCRIPT.new()
					switch.z_index = Z_ON_GROUND
					switch.cell_size = cell_px
					switch.position = world_pos
					add_child(switch)
					switch.pressed.connect(_on_switch_pressed.bind(world_pos))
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
					gem.z_index = Z_ON_GROUND
					gem.position = world_pos
					add_child(gem)
					gem_count += 1
				"X":
					var rock: StaticBody2D = ROCK_SCRIPT.new()
					rock.cell_size = (Vector2(floor_layer.tile_set.tile_size) * floor_layer.global_scale).abs()
					rock.position = world_pos
					add_child(rock)
					rock.broken.connect(fx.rock_break.bind(world_pos))
				"P":
					var player := get_tree().get_first_node_in_group("player") as Node2D
					if player != null:
						player.global_position = world_pos

	var parts: Dictionary = data.get("parts", {})
	if DEBUG_SCRIPT.infinite_parts:
		parts = {"straight": 99, "curve": 99}
	if not parts.is_empty():
		rail_builder = RAIL_BUILDER_SCRIPT.new()
		rail_builder.name = "RailBuilder"
		rail_builder.z_index = Z_RAIL_PREVIEW
		add_child(rail_builder)
		rail_builder.setup(floor_layer, rail_layer, parts, get_tree().get_first_node_in_group("player") as Node2D)
		rail_builder.changed.connect(_refresh_ui)
		rail_builder.piece_changed.connect(fx.rail_changed)

func _on_gem_collected(gem: Node) -> void:
	gems_collected += 1
	AudioManager.play_sfx("gem_pickup")
	if gem is Sprite2D:
		var color_index := GEM_REGIONS.find(gem.region_rect)
		fx.gem_pickup(gem.global_position, GEM_COLORS[color_index] if color_index >= 0 else Color.WHITE)
	var cart: Node = gem.get("collected_by")
	if cart != null and cart.has_method("add_cargo") and gem is Sprite2D:
		cart.add_cargo(gem.texture, gem.region_rect)
	_check_cleared()
	_refresh_ui()

## 過關條件：寶石全部收集，而且每台礦車都停在自己的終點上
func _check_cleared() -> void:
	if is_cleared or gems_total <= 0 or gems_collected < gems_total:
		return
	if not _all_goals_reached():
		_refresh_ui()
		return
	_complete_level()

## 除錯用：不管寶石和終點，直接以目前的推動次數過關（會照常記錄星數、解鎖下一關）
func debug_force_clear() -> void:
	if is_cleared:
		return
	gems_collected = gems_total
	_complete_level()

func _complete_level() -> void:
	is_cleared = true
	stars = stars_for(push_count)
	results[level_index] = {"pushes": push_count, "stars": stars}
	if _records_progress:
		Progress.record(level_index, stars)
	fx.level_clear(_level_center)
	fx.shake(3.0, 0.2)
	# 等最後的動畫播一下再跳出過關畫面
	get_tree().create_timer(0.9).timeout.connect(_show_clear_card)
	# 稍微延後，讓過關音效接在最後一顆寶石的音效後面
	AudioManager.play_sfx("level_clear", 0.25)
	_refresh_ui()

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
func stars_for(pushes: int) -> int:
	var par := int(_level.get("par", 0))
	if par <= 0 or pushes <= par:
		return 3
	return 2 if pushes <= par + 2 else 1

func _on_cart_pushed(cart: Node2D) -> void:
	fx.burst(cart.global_position + Vector2(0, 14), Color("d9c8b4"), 7, 110.0, 0.3, 4.0, Vector2.UP, 180.0, 160.0)
	fx.shake(2.0, 0.1)
	if is_cleared:
		return
	push_count += 1
	_refresh_ui()

func _on_cart_trail(kind: String, at: Vector2, direction: Vector2, amount: float) -> void:
	if kind == "sparks":
		fx.rail_sparks(at, direction, amount)
	else:
		fx.speed_line(at, direction, amount)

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
	marker.z_index = Z_ON_GROUND
	marker.position = world_pos
	# 兩台礦車時，起點和終點都換成該礦車的顏色
	var recolor := ""
	if atlas == GOAL_ATLAS and cart_id == 2:
		recolor = "red_to_blue"
	elif atlas == START_ATLAS and two_carts:
		recolor = "green_to_red" if cart_id == 1 else "green_to_blue"
	if recolor != "":
		var shader := Shader.new()
		shader.code = "shader_type canvas_item;\nvoid fragment() {\n\tCOLOR = texture(TEXTURE, UV).%s;\n}\n" % RECOLOR_SWIZZLES[recolor]
		var material := ShaderMaterial.new()
		material.shader = shader
		marker.material = material
	add_child(marker)

	# 圖示會被停在上面的礦車擋住，所以在格子上緣再放一個蓋在礦車上面的文字標示
	var label := Label.new()
	label.text = caption
	label.z_index = Z_LABEL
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
	_marker_labels.append(label)

func _process(delta: float) -> void:
	_fade_labels_under_player(delta)

## 玩家的圖案（不透明的像素）和標示重疊時把標示淡出，離開後再淡入
func _fade_labels_under_player(delta: float) -> void:
	if _marker_labels.is_empty():
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var sprite := player.get_node_or_null("Sprite2D") as Sprite2D if player != null else null
	for label in _marker_labels:
		var covered := sprite != null and _sprite_covers(sprite, Rect2(label.global_position, label.size))
		var target := LABEL_FADED_ALPHA if covered else 1.0
		label.modulate.a = move_toward(label.modulate.a, target, LABEL_FADE_SPEED * delta)

## 在矩形範圍裡取樣幾個點，有任何一點落在圖案不透明的像素上就算重疊
func _sprite_covers(sprite: Sprite2D, area: Rect2) -> bool:
	var to_local := sprite.get_global_transform().affine_inverse()
	var bounds := sprite.get_rect()
	for ix in 7:
		for iy in 3:
			var point := to_local * (area.position + area.size * Vector2((ix + 0.5) / 7.0, (iy + 0.5) / 3.0))
			if bounds.has_point(point) and sprite.is_pixel_opaque(point):
				return true
	return false

func _on_switch_pressed(on: bool, at: Vector2) -> void:
	fx.switch_pressed(at, on)

func _show_clear_card() -> void:
	if not is_cleared or ui == null or not is_inside_tree():
		return
	if ui.is_menu_open():
		# 剛好開著暫停選單：等它關掉再顯示，不然過關畫面就不會出現了
		get_tree().create_timer(0.3).timeout.connect(_show_clear_card)
		return
	ui.show_clear()
