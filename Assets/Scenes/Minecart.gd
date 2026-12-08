extends CharacterBody2D

# --- 常數與屬性設定 ---
const FALLBACK_CELL_SIZE := 48.0 # 找不到鐵軌圖層時使用；實際格子大小由 TileSet 與圖層縮放算出
const RAIL_DIRECTION_LAYER := "軌道方向" # TileSet 自訂資料層名稱，內容是兩個開口方向 Array[Vector2]
const PUSH_DURATION := 0.15 # 一溜到底時，每一格的滑行時間（調快一點比較流暢）

## 請在屬性面板中，指派你的鐵軌 TileMapLayer 節點（例如 rail_textrue）
@export var tile_map: TileMapLayer 

var is_moving := false

func _ready() -> void:
	add_to_group("minecart")
	
	# 💡 【智慧防呆】如果編輯器面板中沒有指派 tile_map，程式自動幫你找
	if tile_map == null:
		# 1. 先找看看有沒有叫 "rail_textrue" 的兄弟節點（對照你之前的截圖）
		if get_parent().has_node("rail_textrue"):
			tile_map = get_parent().get_node("rail_textrue") as TileMapLayer
			print("有rail_textrue")
		# 2. 如果沒有，找看看有沒有叫 "rail" 的節點
		elif get_parent().has_node("rail"):
			tile_map = get_parent().get_node("rail") as TileMapLayer
			print("有rail")
		# 3. 再沒有，就在上一層父節點中，找第一個型態是 TileMapLayer 的節點
		else:
			for child in get_parent().get_children():
				if child is TileMapLayer:
					tile_map = child
					break
			print("有什麼都沒有")
					
	# 如果自動找完還是空的，跳出嚴重警告提示
	if tile_map == null:
		push_error("錯誤：礦車找不到鐵軌圖層(TileMapLayer)！請確認場景中是否有鐵軌節點。")



## 外部呼叫入口：當玩家推動礦車時觸發
## 【重要提醒】玩家腳本呼叫時，請記得把玩家自己(self)傳進來，例如：collider.get_pushed(direction, 64, self)
func get_pushed(direction: Vector2, distance: float = FALLBACK_CELL_SIZE, source_body: Node2D = null) -> bool:
	if is_moving:
		return false

	# 將任意方向轉換為絕對的上下左右
	var cardinal := _to_cardinal(direction)

	# 推動距離最多一格；格子大小依推動方向的軸取得
	var cell_size := _cell_size()
	var cell_length: float = absf(cell_size.x) if cardinal.x != 0.0 else absf(cell_size.y)
	var push_distance := clampf(distance, 0.0, cell_length)
	if push_distance <= 0.0:
		return false

	# 建立一個陣列來儲存滑行路徑點
	var move_route: Array[Vector2] = []

	# 檢查「目前踩著的格子」或「即將進入的前方第一格」是不是鐵軌
	var current_tile_has_rail := false
	var next_tile_has_rail := false
	if tile_map:
		var current_grid := _world_to_cell(global_position)
		var next_grid := current_grid + Vector2i(cardinal)
		current_tile_has_rail = tile_map.get_cell_tile_data(current_grid) != null
		next_tile_has_rail = tile_map.get_cell_tile_data(next_grid) != null
	
	# 🛑 【新增這段除錯 Print】 🛑
	print("--- 礦車尋軌除錯資訊 ---")
	print("礦車當前像素位置: ", global_position)

	print("推動方向: ", cardinal)

	print("------------------------")
	
	if current_tile_has_rail or next_tile_has_rail:
		# 🚂 【鐵軌模式】前方或腳下有鐵軌，啟動一溜到底演算法（預算整條軌道線路）
		move_route = _calculate_slide_route(cardinal, source_body)
		print("前方或腳下有鐵軌，啟動一溜到底演算法")
	else:
		# 📦 【普通推箱子模式】前方沒鐵軌，維持原本的只推一格邏輯
		var target_pos := global_position + cardinal * push_distance
		if _is_cell_clear(target_pos, source_body):
			move_route = [global_position, target_pos]
		print("前方沒鐵軌，維持原本的只推一格邏輯")

	# 如果路徑點小於或等於 1，代表被阻擋或無法移動
	if move_route.size() <= 1:
		return false

	# 執行連續滑行動畫
	_start_route_tween(move_route)
	return true

## 【新演算法】沿著鐵軌預算直到末端的完整路線
func _calculate_slide_route(start_dir: Vector2, source_body: Node2D) -> Array[Vector2]:
	var route: Array[Vector2] = [global_position] # 放入起點
	
	if not tile_map:
		push_error("礦車腳本忘記指派 TileMapLayer 欄位了！")
		return route
		
	var current_grid := _world_to_cell(global_position)
	var current_dir := start_dir

	while true:
		var next_grid: Vector2i = current_grid + Vector2i(current_dir)
		var next_pixel_pos := _cell_to_world(next_grid)
		
		# A. 物理防撞檢查：每一格都檢查，但會自動無視推車的玩家，避免卡到玩家身體
		if not _is_cell_clear(next_pixel_pos, source_body):
			break # 前方有牆壁、障礙物或其他礦車，在這一格停下
			
		# B. 鐵軌檢查：讀取下一格的 Tile 資料
		var tile_data := tile_map.get_cell_tile_data(next_grid)
		if not tile_data:
			break # 沒鐵軌了，滑行到此結束
			
		# C. 連通性檢查：讀取在 TileSet 設定的「軌道方向」自訂資料
		if tile_map.tile_set.get_custom_data_layer_by_name(RAIL_DIRECTION_LAYER) < 0:
			push_error("TileSet 缺少自訂資料層「%s」" % RAIL_DIRECTION_LAYER)
			break
		var connections = tile_data.get_custom_data(RAIL_DIRECTION_LAYER)
		if connections is not Array or connections.is_empty():
			break # 這格沒有設定開口方向，視為不是鐵軌
		var entry_dir := -current_dir # 進入這格鐵軌的方向

		if not entry_dir in connections:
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
		
	return route

## 【原本的物理點探測】優化版：加入了排除推車者的機制，防呆更全面
func _is_cell_clear(world_pos: Vector2, exclude_body: Node2D = null) -> bool:
	var space_state := get_world_2d().direct_space_state
	var query := PhysicsPointQueryParameters2D.new()
	query.position = world_pos
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.collision_mask = 1
	
	# 設定物理排除名單：排除礦車自己與推車的玩家（避免玩家把第一格卡死）
	var exceptions = [get_rid()]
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
		if collider.is_in_group("minecart"):
			return false
		if collider is CharacterBody2D:
			return false

	return true

## 【優化後的動畫系統】利用 Tween 把所有預算好的路徑點串聯起來，做出不間斷的連續滑行與轉彎
func _start_route_tween(route: Array[Vector2]) -> void:
	is_moving = true
	var tween := create_tween()
	
	# 從第二個點（第一個移動目標）開始依序滑行
	for i in range(1, route.size()):
		var target_pos := route[i]
		# 每滑行一格消耗固定的 PUSH_DURATION 時間，直線多格時會形成流暢的連續移動
		tween.tween_property(self, "global_position", target_pos, PUSH_DURATION)

	tween.finished.connect(func() -> void:
		is_moving = false
	)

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

## 【原本的方向轉換】完整保留
func _to_cardinal(direction: Vector2) -> Vector2:
	if absf(direction.x) >= absf(direction.y):
		return Vector2.RIGHT if direction.x > 0.0 else Vector2.LEFT
	return Vector2.DOWN if direction.y > 0.0 else Vector2.UP
