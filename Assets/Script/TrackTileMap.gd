extends TileMapLayer

const TILE_SIZE = 64

# 定義每種軌道編號（Atlas 坐標）對應的內部 5 點路徑順序
# 假設你在 TileSet 編輯器中：
# (0, 0) 是橫向直軌，(1, 0) 是縱向直軌，(0, 1) 是左入下出的彎道
var track_paths = {
	Vector2i(0, 0): ["L", "C", "R"],  # 橫向直軌
	Vector2i(1, 0): ["U", "C", "D"],  # 縱向直軌
	Vector2i(0, 1): ["L", "C", "D"]   # 左入下出的彎道
}

# 根據格子中心點 (0,0) 算出 5 個判定點的相對位移
var local_points = {
	"C": Vector2.ZERO,
	"U": Vector2(0, -TILE_SIZE / 2),
	"D": Vector2(0, TILE_SIZE / 2),
	"L": Vector2(-TILE_SIZE / 2, 0),
	"R": Vector2(TILE_SIZE / 2, 0)
}

# 🚀 核心函數：外部（礦車）傳入目前它所在的網格坐標（Grid Position）
# 這個函數會回傳這格鐵軌在遊戲世界中的 5 點全域坐標路徑
func get_path_for_cell(grid_pos: Vector2i) -> Array:
	# 1. 取得該網格坐標上的 Tile 資訊 (Atlas 坐標)
	var atlas_coords = get_cell_atlas_coords(grid_pos)
	
	# 如果這一格根本沒有填鐵軌，回傳空陣列
	if atlas_coords == Vector2i(-1, -1):
		return []
		
	var global_path = []
	
	# 2. 檢查我們的字典裡有沒有定義這種軌道的路徑
	if track_paths.has(atlas_coords):
		var point_sequence = track_paths[atlas_coords] # 例如 ["L", "C", "D"]
		
		# 3. 算出這一格在遊戲世界中的「中心點全域坐標」
		var cell_global_center = map_to_local(grid_pos) + global_position
		
		# 4. 把 L, C, D 換算成全域坐標並打包
		for p_key in point_sequence:
			var offset = local_points[p_key]
			global_path.append(cell_global_center + offset)
			
	return global_path
