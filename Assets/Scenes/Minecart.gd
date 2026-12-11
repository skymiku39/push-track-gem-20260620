extends CharacterBody2D

# --- 常數與屬性設定 ---
const FALLBACK_CELL_SIZE := 48.0 # 找不到鐵軌圖層時使用；實際格子大小由 TileSet 與圖層縮放算出
const RAIL_DIRECTION_LAYER := "軌道方向" # TileSet 自訂資料層名稱，內容是兩個開口方向 Array[Vector2]
## 一溜到底時，每一格的滑行時間（調快一點比較流暢）。除錯面板可以調整
static var push_duration := 0.15
const BLOCKING_COLLISION_MASK := 0b11 # 第 1 層（玩家、牆）＋第 2 層（礦車）

## 請在屬性面板中，指派你的鐵軌 TileMapLayer 節點（例如 rail_textrue）
@export var tile_map: TileMapLayer
## 開始時把礦車對齊到所在格子的中心，滑行路線才不會從歪的位置出發
@export var snap_to_cell_on_ready := true
## 開啟時礦車只能沿著鐵軌的開口移動：腳下的鐵軌要有朝推動方向的開口，前方的鐵軌也要接得上，
## 不能推離鐵軌，也不能從側面推上另一條鐵軌。關掉就是舊規則（沒有鐵軌時像推箱子一樣一次推一格）。
@export var rails_only := true

## 成功被推動（開始滑行或移動）時發出，關卡用來計算推動次數
signal pushed
## 滑行結束、停下來時發出，關卡用來判斷有沒有到終點
signal stopped
## 停下時發出，畫面特效用：位置、原本前進的方向、原因、這一趟走了幾格。
## 原因：rock 撞碎石頭、blocked 撞到東西、gate 被閘門擋住、misaligned 鐵軌開口沒對準、end 滑到盡頭、loop 繞完一圈
signal impact(at: Vector2, direction: Vector2, reason: String, cells: int)

## 車斗裡的寶石：只畫在車斗開口與開口上方，開口下緣以下被車斗前壁擋住，看起來是裝在裡面。
## 寶石在礦車圖案裡的縮放（礦車圖案本身放大 3 倍，所以畫面上是 1.5 倍）
const CARGO_SCALE := 0.5
## 寶石可以從開口往上露出的高度（礦車圖案的像素）
const CARGO_OVERFLOW := 8
## 寶石沿開口左右排的位置（0 是開口最左、1 是最右）；前三個是前排，後兩個在後排、高一點。超過就從頭疊
const CARGO_SPOTS: Array[float] = [0.5, 0.18, 0.82, 0.34, 0.66]
const CARGO_BACK_ROW_FROM := 3
const CARGO_BACK_ROW_RISE := 1.5
## 斜向礦車的車斗開口，每一欄是 Vector3i(欄, 開口最上一列, 開口最下一列)，由 MineCar.png 量出來。
## 「/」是右下、左上彎道那兩張，「\」是左下、右上彎道那兩張
const OPENING_SLASH: Array[Vector3i] = [Vector3i(2, 7, 10), Vector3i(3, 6, 12), Vector3i(4, 5, 12), Vector3i(5, 4, 11), Vector3i(6, 3, 10), Vector3i(7, 2, 9), Vector3i(8, 2, 8), Vector3i(9, 2, 7), Vector3i(10, 2, 6), Vector3i(11, 3, 5), Vector3i(12, 3, 4)]
const OPENING_BACKSLASH: Array[Vector3i] = [Vector3i(3, 3, 4), Vector3i(4, 3, 5), Vector3i(5, 2, 6), Vector3i(6, 2, 7), Vector3i(7, 2, 8), Vector3i(8, 2, 9), Vector3i(9, 3, 10), Vector3i(10, 4, 11), Vector3i(11, 5, 12), Vector3i(12, 6, 12), Vector3i(13, 7, 10)]

## 礦車在 MineCar.png 裡的圖案。素材把礦車畫成繞一圈環狀鐵軌：上下兩張是橫向、左右兩張是直向，
## 四個角是轉彎中的斜向，各自對應那個角的彎道（以開口方向命名）
const SPRITE_HORIZONTAL := Rect2(176, 60, 16, 17)
const SPRITE_VERTICAL := Rect2(160, 80, 16, 16)
const SPRITE_CURVE_RIGHT_DOWN := Rect2(159, 62, 16, 16) # 左上角
const SPRITE_CURVE_LEFT_DOWN := Rect2(193, 62, 16, 16) # 右上角
const SPRITE_CURVE_RIGHT_UP := Rect2(146, 110, 16, 16) # 左下角
const SPRITE_CURVE_LEFT_UP := Rect2(207, 111, 16, 16) # 右下角

## 碰撞形狀：從礦車中心往腳下鐵軌的兩個開口各伸出一段，直線是一條長方形，彎道是 L 形。
## 寬度與長度沿用原本的形狀（35×19 px）
const COLLISION_WIDTH := 19.0
const COLLISION_REACH := 17.5

var is_moving := false
var _collision_shapes: Array[CollisionShape2D] = []
@onready var _sprite: Sprite2D = get_node_or_null("Sprite2D")
## 這次滑行最後撞上的可破壞障礙物（breakable 群組），停下時把它撞碎
var _ram_target: Node = null
var _stop_reason := "end"
## 裝寶石的節點：用車斗開口做成的遮罩裁切子節點（寶石）
var _cargo_holder: Sprite2D
var _cargo_items: Array[Sprite2D] = []
## 各張礦車圖案的遮罩與寶石位置，算過就留著
static var _cargo_layouts := {}

func _ready() -> void:
	add_to_group("minecart")

	# 【智慧防呆】如果編輯器面板中沒有指派 tile_map，程式自動幫你找
	if tile_map == null:
		tile_map = _find_rail_layer()

	if tile_map == null:
		push_error("錯誤：礦車找不到鐵軌圖層(TileMapLayer)！請確認場景中是否有鐵軌節點。")
		return

	if snap_to_cell_on_ready:
		global_position = _cell_to_world(_world_to_cell(global_position))
	if _sprite != null:
		_sprite.region_rect = SPRITE_HORIZONTAL
		_update_collision(SPRITE_HORIZONTAL)
	_update_sprite()

func _process(_delta: float) -> void:
	_update_sprite()

## 依礦車所在格子的鐵軌換圖：直線用橫向或直向，彎道用斜向。
## 滑行時越過格子的一半就換成下一格的圖。不在鐵軌上時保留原本的圖。
func _update_sprite() -> void:
	if _sprite == null or tile_map == null:
		return
	var tile_data := tile_map.get_cell_tile_data(_world_to_cell(global_position))
	if tile_data == null:
		return
	var connections = tile_data.get_custom_data(RAIL_DIRECTION_LAYER)
	if connections is not Array:
		return
	var region := sprite_region_for(connections)
	if region.has_area() and _sprite.region_rect != region:
		_sprite.region_rect = region
		_layout_cargo()
		_update_collision(region)

## 依礦車圖案的朝向換碰撞形狀：每個開口方向一個長方形，從中心往那個方向伸出 COLLISION_REACH
func _update_collision(region: Rect2) -> void:
	var directions := opening_directions(region)
	if directions.is_empty():
		return
	if _collision_shapes.is_empty():
		var original := get_node_or_null("CollisionShape2D") as CollisionShape2D
		if original == null:
			return
		original.scale = Vector2.ONE
		original.position = Vector2.ZERO
		var second := CollisionShape2D.new()
		second.name = "CollisionShape2D_2"
		add_child(second)
		_collision_shapes = [original, second]
	for i in _collision_shapes.size():
		var direction: Vector2 = directions[i]
		var arm := RectangleShape2D.new()
		var length := COLLISION_REACH + COLLISION_WIDTH / 2.0
		arm.size = Vector2(length, COLLISION_WIDTH) if direction.x != 0.0 else Vector2(COLLISION_WIDTH, length)
		_collision_shapes[i].shape = arm
		# 長方形從中心往回多蓋半個寬度，兩段在中心重疊，彎道的轉角才不會缺一塊
		_collision_shapes[i].position = direction * (length / 2.0 - COLLISION_WIDTH / 2.0)

## 某張礦車圖案對應的兩個鐵軌開口方向
static func opening_directions(region: Rect2) -> Array[Vector2]:
	match region:
		SPRITE_HORIZONTAL:
			return [Vector2.LEFT, Vector2.RIGHT]
		SPRITE_VERTICAL:
			return [Vector2.UP, Vector2.DOWN]
		SPRITE_CURVE_RIGHT_DOWN:
			return [Vector2.RIGHT, Vector2.DOWN]
		SPRITE_CURVE_LEFT_DOWN:
			return [Vector2.LEFT, Vector2.DOWN]
		SPRITE_CURVE_RIGHT_UP:
			return [Vector2.RIGHT, Vector2.UP]
		SPRITE_CURVE_LEFT_UP:
			return [Vector2.LEFT, Vector2.UP]
	return []

## 某種鐵軌開口組合要用的礦車圖案；認不得的組合回傳空的 Rect2
static func sprite_region_for(connections: Array) -> Rect2:
	var left := Vector2.LEFT in connections
	var right := Vector2.RIGHT in connections
	var up := Vector2.UP in connections
	var down := Vector2.DOWN in connections
	var horizontal := left or right
	var vertical := up or down
	if horizontal and not vertical:
		return SPRITE_HORIZONTAL
	if vertical and not horizontal:
		return SPRITE_VERTICAL
	if right and down:
		return SPRITE_CURVE_RIGHT_DOWN
	if left and down:
		return SPRITE_CURVE_LEFT_DOWN
	if right and up:
		return SPRITE_CURVE_RIGHT_UP
	if left and up:
		return SPRITE_CURVE_LEFT_UP
	return Rect2()

## 依序找：叫 rail_textrue 的兄弟節點 → 叫 rail 的兄弟節點 → 第一個 TileMapLayer 兄弟節點
func _find_rail_layer() -> TileMapLayer:
	var parent := get_parent()
	if parent == null:
		return null
	for layer_name in ["rail_textrue", "rail"]:
		var layer := parent.get_node_or_null(layer_name) as TileMapLayer
		if layer != null:
			return layer
	for child in parent.get_children():
		if child is TileMapLayer:
			return child
	return null

## 外部呼叫入口：當玩家推動礦車時觸發
## 【重要提醒】玩家腳本呼叫時，請記得把玩家自己(self)傳進來，例如：collider.get_pushed(direction, 48, self)
func get_pushed(direction: Vector2, distance: float = FALLBACK_CELL_SIZE, source_body: Node2D = null) -> bool:
	if is_moving:
		return false

	# 將任意方向轉換為絕對的上下左右
	var cardinal := _to_cardinal(direction)

	# 推動距離最多一格
	var push_distance := clampf(distance, 0.0, get_cell_length(cardinal))
	if push_distance <= 0.0:
		return false

	# 建立一個陣列來儲存滑行路徑點
	var move_route: Array[Vector2] = []
	_ram_target = null

	# 🚂 【鐵軌模式】腳下或前方有鐵軌時，先試著沿軌道一溜到底
	if _has_rail_at_or_ahead(cardinal) and (not rails_only or _can_leave_current_cell(cardinal)):
		move_route = _calculate_slide_route(cardinal, source_body)

	# 📦 【普通推箱子模式】只在 rails_only 關掉時使用：沒有鐵軌，或這個方向的軌道走不通
	# （例如從側面推、推出軌道末端），就照蓄力距離最多推一格，所以礦車可以被推離鐵軌
	if move_route.size() <= 1 and not rails_only:
		var target_pos := global_position + cardinal * push_distance
		if _is_cell_clear(target_pos, source_body):
			move_route = [global_position, target_pos]

	# 如果路徑點小於或等於 1，代表被阻擋或無法移動。沒有移動就沒有撞擊力，撞不碎東西
	if move_route.size() <= 1:
		_ram_target = null
		return false

	# 執行連續滑行動畫
	_start_route_tween(move_route)
	pushed.emit()
	return true

## 沿著某個方向一格在畫面上的長度，玩家用來把蓄力比例換算成推動距離
func get_cell_length(direction: Vector2) -> float:
	var cell_size := _cell_size()
	var cardinal := _to_cardinal(direction)
	return absf(cell_size.x) if cardinal.x != 0.0 else absf(cell_size.y)

## 「目前踩著的格子」或「即將進入的前方第一格」有沒有鐵軌
func _has_rail_at_or_ahead(cardinal: Vector2) -> bool:
	if tile_map == null:
		return false
	var current_grid := _world_to_cell(global_position)
	var next_grid := current_grid + Vector2i(cardinal)
	return tile_map.get_cell_tile_data(current_grid) != null \
		or tile_map.get_cell_tile_data(next_grid) != null

## 腳下的鐵軌有沒有朝這個方向的開口。不在鐵軌上時不限制（讓礦車可以被推上對得上的鐵軌）
func _can_leave_current_cell(cardinal: Vector2) -> bool:
	var tile_data := tile_map.get_cell_tile_data(_world_to_cell(global_position))
	if tile_data == null:
		return true
	var connections = tile_data.get_custom_data(RAIL_DIRECTION_LAYER)
	return connections is Array and cardinal in connections

## 這一格裡屬於某個群組的東西（例如 breakable 的石頭、gate 的閘門），沒有就回傳 null
func _find_in_group(group: String, cell: Vector2i) -> Node:
	for node in get_tree().get_nodes_in_group(group):
		if node is Node2D and _world_to_cell(node.global_position) == cell:
			return node
	return null

## 沿著鐵軌預算直到末端的完整路線
func _calculate_slide_route(start_dir: Vector2, source_body: Node2D) -> Array[Vector2]:
	var route: Array[Vector2] = [global_position] # 放入起點
	_stop_reason = "end"

	if not tile_map:
		push_error("礦車腳本忘記指派 TileMapLayer 欄位了！")
		return route

	if tile_map.tile_set.get_custom_data_layer_by_name(RAIL_DIRECTION_LAYER) < 0:
		push_error("TileSet 缺少自訂資料層「%s」" % RAIL_DIRECTION_LAYER)
		return route

	var current_grid := _world_to_cell(global_position)
	var current_dir := start_dir
	# 記錄走過的「格子＋行進方向」。封閉的環狀軌道會回到同一個狀態，這時就停下，
	# 否則迴圈永遠不會結束，遊戲會卡死。結果是礦車繞一圈後停回原處。
	var visited := {}
	# 這趟滑行途中壓過開關的次數是不是奇數。壓過開關後，前面的閘門狀態要反過來算
	var gates_toggled := false

	while true:
		var state := Vector4i(current_grid.x, current_grid.y, int(current_dir.x), int(current_dir.y))
		if visited.has(state):
			_stop_reason = "loop"
			break
		visited[state] = true

		var next_grid: Vector2i = current_grid + Vector2i(current_dir)
		var next_pixel_pos := _cell_to_world(next_grid)

		# A0. 閘門：關著的擋路。閘門沒有碰撞形狀，用格子判斷
		var gate := _find_in_group("gate", next_grid)
		if gate != null and bool(gate.get("is_closed")) != gates_toggled:
			_stop_reason = "gate"
			break

		# A. 物理防撞檢查：每一格都檢查，但會自動無視推車的玩家，避免卡到玩家身體
		if not _is_cell_clear(next_pixel_pos, source_body):
			# 前方有牆壁、障礙物或其他礦車，在這一格停下；是可破壞的障礙物就記下來，停下時撞碎
			_ram_target = _find_in_group("breakable", next_grid)
			_stop_reason = "rock" if _ram_target != null else "blocked"
			break

		# B. 鐵軌檢查：讀取下一格的 Tile 資料
		var tile_data := tile_map.get_cell_tile_data(next_grid)
		if not tile_data:
			break # 沒鐵軌了，滑行到此結束

		# C. 連通性檢查：讀取在 TileSet 設定的「軌道方向」自訂資料
		var connections = tile_data.get_custom_data(RAIL_DIRECTION_LAYER)
		if connections is not Array or connections.is_empty():
			break # 這格沒有設定開口方向，視為不是鐵軌
		var entry_dir := -current_dir # 進入這格鐵軌的方向

		if not entry_dir in connections:
			_stop_reason = "misaligned"
			break # 軌道開口沒對齊（例如直直撞上橫向鐵軌的側面），撞擊停下

		# D. 自動轉向：找出「不是入口的另一個方向」當作新出口
		var next_dir := current_dir # 預設直行
		for conn in connections:
			if conn != entry_dir:
				next_dir = conn # 自動拐彎！
				break

		# E. 記錄這一格的像素座標，並更新狀態繼續往後搜尋
		current_grid = next_grid
		current_dir = next_dir
		route.append(next_pixel_pos)
		if _find_in_group("rail_switch", current_grid) != null:
			gates_toggled = not gates_toggled

	return route

## 目標位置能不能進入：沒有其他礦車、牆或實體障礙物。推車的玩家不算障礙。
func _is_cell_clear(world_pos: Vector2, exclude_body: Node2D = null) -> bool:
	# 其他礦車用格子判斷，不靠碰撞形狀：礦車的形狀比一格小，沒對齊格子中心時點探測會漏掉
	if _is_cell_occupied_by_other_cart(world_pos):
		return false

	var space_state := get_world_2d().direct_space_state
	var query := PhysicsPointQueryParameters2D.new()
	query.position = world_pos
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.collision_mask = BLOCKING_COLLISION_MASK

	# 設定物理排除名單：排除礦車自己與推車的玩家（避免玩家把第一格卡死）
	var exceptions: Array[RID] = [get_rid()]
	if exclude_body and exclude_body is CollisionObject2D:
		exceptions.append(exclude_body.get_rid())
	query.exclude = exceptions

	for hit in space_state.intersect_point(query):
		var collider = hit.collider
		if collider == null or collider == self or collider == exclude_body:
			continue
		if collider.is_in_group("player"):
			continue
		if collider.is_in_group("walls"):
			return false
		# 任何實體（牆、其他礦車、箱子）與有碰撞的 TileMapLayer 都會擋路；
		# 沒加進 walls 群組的 Area2D（例如之後的寶石）不擋路
		if collider is PhysicsBody2D or collider is TileMapLayer:
			return false

	return true

## 目標位置所在的格子裡有沒有別台礦車
func _is_cell_occupied_by_other_cart(world_pos: Vector2) -> bool:
	if tile_map == null:
		return false
	var cell := _world_to_cell(world_pos)
	for cart in get_tree().get_nodes_in_group("minecart"):
		if cart == self or not cart is Node2D:
			continue
		if _world_to_cell(cart.global_position) == cell:
			return true
	return false

## 利用 Tween 把所有預算好的路徑點串聯起來，做出不間斷的連續滑行與轉彎
func _start_route_tween(route: Array[Vector2]) -> void:
	is_moving = true
	AudioManager.start_held("cart_roll")
	var tween := create_tween()

	# 從第二個點（第一個移動目標）開始依序滑行
	for i in range(1, route.size()):
		var target_pos := route[i]
		# 每滑行一格消耗固定的 push_duration 時間，直線多格時會形成流暢的連續移動
		# 用 tween_method 移動，才能在同一個 frame 換圖（Tween 在 _process 之後才更新位置）
		tween.tween_method(_slide_to, route[i - 1], target_pos, push_duration)
		# 到達這一格後下一段換了方向，就是轉彎
		if i + 1 < route.size() and not (route[i + 1] - target_pos).normalized().is_equal_approx((target_pos - route[i - 1]).normalized()):
			tween.tween_callback(AudioManager.play_sfx.bind("cart_turn"))

	tween.finished.connect(func() -> void:
		is_moving = false
		AudioManager.stop_held("cart_roll")
		AudioManager.play_sfx("cart_stop")
		if is_instance_valid(_ram_target) and _ram_target.has_method("ram_hit"):
			_ram_target.ram_hit()
		_ram_target = null
		var last_direction := (route[route.size() - 1] - route[route.size() - 2]).normalized()
		impact.emit(global_position, last_direction, _stop_reason, route.size() - 1)
		stopped.emit()
	)

func _slide_to(pos: Vector2) -> void:
	global_position = pos
	_update_sprite()

## 把收到的寶石放進車斗，讓礦車看起來有載東西
func add_cargo(texture: Texture2D, region: Rect2) -> void:
	if _sprite == null:
		return
	if _cargo_holder == null:
		_cargo_holder = Sprite2D.new()
		_cargo_holder.name = "Cargo"
		_cargo_holder.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		# 遮罩比礦車圖案高出 CARGO_OVERFLOW，多出來的在上方
		_cargo_holder.offset = Vector2(0, -CARGO_OVERFLOW / 2.0)
		_sprite.add_child(_cargo_holder)
	var cargo := Sprite2D.new()
	cargo.texture = texture
	cargo.region_enabled = true
	cargo.region_rect = region
	cargo.scale = Vector2.ZERO
	_cargo_holder.add_child(cargo)
	_cargo_items.append(cargo)
	_layout_cargo()
	create_tween().tween_property(cargo, "scale", Vector2(CARGO_SCALE, CARGO_SCALE), 0.15)

## 依目前的礦車圖案換遮罩、把寶石排到開口裡；後排的先畫，前排的蓋在上面
func _layout_cargo() -> void:
	if _cargo_holder == null:
		return
	var layout := cargo_layout(_sprite.region_rect)
	_cargo_holder.texture = layout["mask"]
	var spots: Array = layout["spots"]
	var half := _sprite.region_rect.size / 2.0
	for i in _cargo_items.size():
		_cargo_items[i].position = spots[i % spots.size()] - half
	var ordered := _cargo_items.duplicate()
	ordered.sort_custom(func(a: Sprite2D, b: Sprite2D) -> bool: return a.position.y < b.position.y)
	for i in ordered.size():
		_cargo_holder.move_child(ordered[i], i)

## 某張礦車圖案的車斗開口：每一欄的 Vector3i(欄, 最上一列, 最下一列)
static func cargo_opening(region: Rect2) -> Array[Vector3i]:
	var columns: Array[Vector3i] = []
	match region:
		SPRITE_HORIZONTAL:
			for x in range(2, 14):
				columns.append(Vector3i(x, 2, 4))
		SPRITE_VERTICAL:
			for x in range(4, 12):
				columns.append(Vector3i(x, 2, 10))
		SPRITE_CURVE_RIGHT_DOWN, SPRITE_CURVE_LEFT_UP:
			columns = OPENING_SLASH
		SPRITE_CURVE_LEFT_DOWN, SPRITE_CURVE_RIGHT_UP:
			columns = OPENING_BACKSLASH
	return columns

## 某張礦車圖案的遮罩（ImageTexture）與寶石位置（圖案左上角起算的像素座標）
static func cargo_layout(region: Rect2) -> Dictionary:
	if _cargo_layouts.has(region):
		return _cargo_layouts[region]
	var columns := cargo_opening(region)
	var size := Vector2i(region.size)
	# 遮罩：開口每一欄從最下一列往上全部打開，再往上多開 CARGO_OVERFLOW 列，寶石可以從車斗露出頭
	var mask := Image.create(size.x, size.y + CARGO_OVERFLOW, false, Image.FORMAT_RGBA8)
	for column in columns:
		for y in column.z + 1 + CARGO_OVERFLOW:
			mask.set_pixel(column.x, y, Color.WHITE)
	var spots: Array[Vector2] = []
	if not columns.is_empty():
		for i in CARGO_SPOTS.size():
			var column: Vector3i = columns[roundi(CARGO_SPOTS[i] * (columns.size() - 1))]
			var depth := column.z - column.y + 1
			# 寶石中心放在開口下緣往上一點：開口淺的（橫向）寶石下緣剛好被前壁擋住，深的放在開口中間偏前
			var y := column.z + 1 - maxf(1.5, depth * 0.35)
			if i >= CARGO_BACK_ROW_FROM:
				y -= CARGO_BACK_ROW_RISE
			spots.append(Vector2(column.x + 0.5, y))
	else:
		spots.append(region.size / 2.0)
	var layout := {"mask": ImageTexture.create_from_image(mask), "spots": spots}
	_cargo_layouts[region] = layout
	return layout

## 某個世界座標落在哪一格。玩家用來判斷礦車是不是在自己面對的那一格
func cell_of(world_pos: Vector2) -> Vector2i:
	return _world_to_cell(world_pos)

## 世界座標 → 鐵軌圖層的格子座標（圖層有位移與縮放，要先轉成圖層的本地座標）
func _world_to_cell(world_pos: Vector2) -> Vector2i:
	return tile_map.local_to_map(tile_map.to_local(world_pos))

## 格子座標 → 該格中心的世界座標
func _cell_to_world(cell: Vector2i) -> Vector2:
	return tile_map.to_global(tile_map.map_to_local(cell))

## 一格在畫面上的大小：TileSet 的 tile_size 乘上圖層的全域縮放
func _cell_size() -> Vector2:
	if tile_map == null or tile_map.tile_set == null:
		return Vector2(FALLBACK_CELL_SIZE, FALLBACK_CELL_SIZE)
	return Vector2(tile_map.tile_set.tile_size) * tile_map.global_scale

## 把任意方向轉成上下左右其中之一
func _to_cardinal(direction: Vector2) -> Vector2:
	if absf(direction.x) >= absf(direction.y):
		return Vector2.RIGHT if direction.x > 0.0 else Vector2.LEFT
	return Vector2.DOWN if direction.y > 0.0 else Vector2.UP
