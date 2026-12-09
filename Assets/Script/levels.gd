extends RefCounted

## 關卡資料。每一關用兩張一樣大的文字地圖描述，由 level.gd 在開始時畫到 TileMapLayer 上。
##
## tiles（地形）：
##   #  坑洞（沒有地板，玩家和礦車都過不去，也不能放鐵軌）
##   .  地板
##   -  橫向鐵軌　　|  縱向鐵軌（_ 和 ! 是同樣的東西，只是圖案偏另一邊；
##      實際用哪一張圖由 refresh_straights() 依相鄰的彎道自動決定，寫哪一個都可以）
##   r  彎道：開口朝右、下　　7  彎道：開口朝左、下
##   L  彎道：開口朝右、上　　J  彎道：開口朝左、上
##   鐵軌底下一律有地板。
##
## things（物件）：
##   P  玩家起點　　C  礦車（所在的格子就是起點）　　G  終點　　*  寶石
##   D  第二台礦車　　H  第二台礦車的終點（有兩台時，C 是紅色、D 是藍色，各自要停在同色的終點）
##   X  石頭（要用礦車撞碎）　　o  開關（礦車壓到就切換全部的閘門）　　T  閘門（一開始是關的，只擋礦車）
##   .  沒有東西
##   過關條件：收集全部寶石，而且礦車停在終點上。終點要放在礦車會停下來的格子（例如鐵軌的盡頭）。
##   每一關都要有終點，而且終點要在地板的範圍內，不要做成凸出去的單獨一格。
##   鐵軌通到最外圈時，外面沒有地方站，一樣是推不回來的死路。
##
## par（選填）：目標推動次數。不超過就是 3 顆星，多 1～2 次 2 顆星，其餘 1 顆星。
##   填的是驗證過的解法的次數，不保證是最少。
##
## parts（選填）：玩家可以放的零件數量，"straight" 是直軌、"curve" 是彎道。
##   設計原則：零件要比缺口少，讓玩家得鋪一段、推過去、拆掉再鋪下一段。
##   零件是玩家走到旁邊、面對空格放下的，所以缺口旁邊要有玩家站得到的地板。
##
## 新增關卡：在 LEVELS 加一筆，並確認真的解得開。礦車只能沿著鐵軌走，寶石只有礦車經過才會收集。

## 鐵軌符號 → TileSet 圖集座標
const RAIL_ATLAS := {
	"-": Vector2i(9, 16), "_": Vector2i(9, 18),
	"|": Vector2i(8, 17), "!": Vector2i(10, 17),
	"r": Vector2i(8, 16), "7": Vector2i(10, 16),
	"L": Vector2i(8, 18), "J": Vector2i(10, 18),
}

const _HORIZONTAL := [Vector2i(9, 16), Vector2i(9, 18)]
const _VERTICAL := [Vector2i(8, 17), Vector2i(10, 17)]

## 直軌的圖有兩個版本，鐵軌的位置差 1 像素，分別對得上不同的彎道。
## 這裡沿著每一段直軌往兩端找最近的彎道，換成對得上的那一張，接縫才不會歪。
static func refresh_straights(rail_layer: TileMapLayer) -> void:
	for cell in rail_layer.get_used_cells():
		var atlas := rail_layer.get_cell_atlas_coords(cell)
		var horizontal := atlas in _HORIZONTAL
		if not horizontal and not atlas in _VERTICAL:
			continue
		var step := Vector2i(1, 0) if horizontal else Vector2i(0, 1)
		var family: Array = _HORIZONTAL if horizontal else _VERTICAL
		var chosen: Vector2i = family[0]
		var best_distance := 9999
		for direction in [-1, 1]:
			var distance := 1
			var other := rail_layer.get_cell_atlas_coords(cell + step * direction)
			while other in family:
				distance += 1
				other = rail_layer.get_cell_atlas_coords(cell + step * distance * direction)
			# 彎道在圖集裡排成 3×3 的環：橫軌看彎道在上排還是下排，縱軌看在左欄還是右欄
			if other.x in [8, 10] and other.y in [16, 18] and distance < best_distance:
				best_distance = distance
				chosen = Vector2i(9, other.y) if horizontal else Vector2i(other.x, 17)
		if chosen != atlas:
			rail_layer.set_cell(cell, 0, chosen)

const LEVELS: Array[Dictionary] = [
	{
		"name": "第一台礦車",
		"par": 1,
		"hint": "方向鍵移動。走到礦車旁邊按空白鍵推出去，收集全部寶石，把礦車送到紅色的終點",
		"tiles": [
			".........",
			".-------.",
			".........",
		],
		"things": [
			".........",
			".C..*.*G.",
			"P........",
		],
	},
	{
		"name": "轉彎",
		"par": 1,
		"hint": "礦車只能沿著鐵軌走，遇到彎道會自己轉向，一路滑到底",
		"tiles": [
			".......",
			".r---7.",
			".|...!.",
			".|...!.",
			".......",
		],
		"things": [
			".......",
			"...*...",
			".....*.",
			".C...G.",
			"..P....",
		],
	},
	{
		"name": "撞角",
		"par": 2,
		"hint": "礦車撞上石頭會停下來，把石頭撞碎。再推一次就能通過",
		"tiles": [
			".........",
			".-------.",
			".........",
		],
		"things": [
			".........",
			".C.*.X*G.",
			"P........",
		],
	},
	{
		"name": "鋪了再拆",
		"par": 2,
		"hint": "面對空格按 Z 放下零件，面對放好的零件再按 Z 拆掉拿回來。零件不夠，要輪流用",
		"parts": {"straight": 1},
		"tiles": [
			"...........",
			".--.---.--.",
			"...........",
		],
		"things": [
			"...........",
			".C...*..*G.",
			"P..........",
		],
	},
	{
		"name": "轉對方向",
		"par": 3,
		"hint": "按 X 旋轉零件。彎道的方向決定礦車往哪裡去",
		"parts": {"curve": 1},
		"tiles": [
			".......",
			"....|..",
			"....|..",
			".---...",
			"....|..",
			"....|..",
			".......",
		],
		"things": [
			".......",
			"....*..",
			".......",
			".C.....",
			"P...*..",
			"....G..",
			".......",
		],
	},
	{
		"name": "岔路",
		"par": 3,
		"hint": "按 C 切換直軌和彎道。礦車滑進死路就推不回來了，卡住時按 R 重來",
		"parts": {"straight": 1, "curve": 1},
		"tiles": [
			".........",
			".....|...",
			".....|...",
			".--.-....",
			".....|...",
			".....|...",
			".....|...",
		],
		"things": [
			".........",
			".....*...",
			".........",
			".C.......",
			"P....X...",
			".....*...",
			".....G...",
		],
	},
	{
		"name": "環狀礦坑",
		"par": 3,
		"hint": "環狀軌道有兩個缺口，零件卻只有兩塊，終點還在中間的支線上",
		"parts": {"straight": 1, "curve": 1},
		"tiles": [
			"...........",
			".r---.---7.",
			".|###|###!.",
			".|###|###!.",
			".|#######!.",
			".L___.___J.",
			"...........",
		],
		"things": [
			"...........",
			"...*.......",
			".....*...X.",
			".C...G.....",
			".........*.",
			"...*...*...",
			"..P........",
		],
	},
	{
		"name": "交叉",
		"par": 2,
		"hint": "兩台礦車要各自停到同顏色的終點。零件可以拆下來轉個方向再用",
		"parts": {"curve": 2},
		"tiles": [
			".........",
			".---.---.",
			"....|....",
			".---.---.",
			".........",
		],
		"things": [
			".........",
			".C...*.H.",
			"....*....",
			".D...*.G.",
			"P........",
		],
	},
	{
		"name": "開關",
		"par": 3,
		"hint": "礦車壓到開關，閘門就會打開。閘門只擋礦車，人可以直接走過去",
		"parts": {"straight": 1, "curve": 1},
		"tiles": [
			"..........",
			"....|.....",
			"....|.....",
			".---.----.",
			"..........",
		],
		"things": [
			"..........",
			"....o.....",
			"....*.....",
			".C....T*G.",
			"P.........",
		],
	},
	{
		"name": "接力",
		"par": 3,
		"hint": "每壓一次開關，閘門就切換一次。兩台礦車誰先走、走到哪裡，要先想好",
		"parts": {"straight": 1},
		"tiles": [
			"...........",
			".-.-------.",
			"...........",
			".---.-----.",
			"...........",
		],
		"things": [
			"...........",
			".D.*o.Xo*H.",
			"...........",
			".C...*T*.G.",
			"P..........",
		],
	},
]
