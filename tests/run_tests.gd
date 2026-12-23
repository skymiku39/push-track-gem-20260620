extends SceneTree

## 自動化回歸測試。不需要任何外掛，直接用 Godot 執行：
##   godot --headless --fixed-fps 60 --path <專案> --script res://tests/run_tests.gd
## 全部通過時結束代碼是 0，有任何一項失敗（或執行途中印出錯誤）就是 1。說明見 tests/README.md。
##
## 測試都是載入真正的主場景，用模擬的鍵盤輸入操作：方向鍵走路、按住空白鍵蓄力再放開、Z／X／C 放鐵軌。
## 遊戲的腳本一律在執行時用 load() 載入：它們用到 autoload（AudioManager），這個腳本編譯時 autoload 還不存在。

const Solutions := preload("res://tests/solutions.gd")
const MAIN_SCENE := "res://Assets/Scenes/node_2d.tscn"
const TEST_SAVE := "user://test_progress.cfg"
## 每一項測試最多跑這麼多個 physics frame（60 個是遊戲裡的 1 秒）或這麼多秒，超過就當成卡住
const TEST_FRAME_BUDGET := 9000
const TEST_SECONDS_BUDGET := 90.0
## 沒有加 --fixed-fps 時遊戲照實際時間跑（全部要兩分多鐘），改用這個倍率加快
const REALTIME_SPEED := 8.0

const DIRS := {"L": Vector2i.LEFT, "R": Vector2i.RIGHT, "U": Vector2i.UP, "D": Vector2i.DOWN}
const DIR_ACTIONS := {"L": "ui_left", "R": "ui_right", "U": "ui_up", "D": "ui_down"}
const RAIL_SYMBOLS := "-_|!r7LJ"
const THING_SYMBOLS := ".PCDGH*XoT"

## 單獨測機關用的小關卡（格式同 levels.gd），用 level.gd 的 override_level 載入
const MAP_STRAIGHT := {
	"par": 1,
	"tiles": [".......", ".-----.", "......."],
	"things": [".......", "PC..*G.", "......."],
}
const MAP_CURVE := {
	"par": 1,
	"tiles": [".....", ".r-7.", ".|.!.", "....."],
	"things": [".....", "..*..", ".C.G.", ".P..."],
}
const MAP_ROCK := {
	"par": 2,
	"tiles": [".......", ".-----.", "......."],
	"things": [".......", "PC.X*G.", "......."],
}
const MAP_ROCK_ADJACENT := {
	"tiles": [".......", ".-----.", "......."],
	"things": [".......", "PCX.*G.", "......."],
}
const MAP_GATE := {
	"par": 3,
	"tiles": [".........", ".-------.", "........."],
	"things": [".........", ".o.C.T*G.", "....P...."],
}
const MAP_BUILD := {
	"par": 1,
	"parts": {"straight": 1},
	"tiles": [".......", ".-.---.", "......."],
	"things": [".......", ".C..*G.", "P......"],
}
## 終點放在礦車到不了的地方，推完也不會過關（過關畫面會暫停遊戲）
const MAP_RESET := {
	"parts": {"straight": 1},
	"tiles": [".......", ".-.---.", "......."],
	"things": [".......", ".C..*.G", "P......"],
}

## 執行途中引擎印出的錯誤（SCRIPT ERROR、push_error 等）。Godot 遇到腳本錯誤不會自己結束，所以要另外接
class ErrorCatcher extends Logger:
	var errors: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			errors.append("%s（%s:%d %s）" % [rationale if rationale != "" else code, file, line, function])

var LevelScript: GDScript
var LevelData: GDScript
var Progress: GDScript
var level: Node
var player: Node2D

var _catcher := ErrorCatcher.new()
var _failures: Array[String] = []
var _current := ""
var _frames := 0
var _started_msec := 0
var _failed_tests: Array[String] = []
var _passed := 0
var _realtime := false

func _initialize() -> void:
	_run()

## 看門狗：某一項測試卡住時直接結束，不讓整個流程掛著
func _physics_process(_delta: float) -> bool:
	_frames += 1
	return false

func _process(_delta: float) -> bool:
	if _current != "" and (_frames > TEST_FRAME_BUDGET or Time.get_ticks_msec() - _started_msec > TEST_SECONDS_BUDGET * 1000.0):
		print("FAIL  %s\n      卡住了：超過 %d 個 frame 或 %d 秒" % [_current, TEST_FRAME_BUDGET, int(TEST_SECONDS_BUDGET)])
		for message in _failures:
			print("      " + message)
		print("\n測試中斷：%s 沒有結束" % _current)
		quit(1)
		_current = ""
	return false

func _run() -> void:
	await process_frame
	var suite_started := Time.get_ticks_msec()
	OS.add_logger(_catcher)
	# 加了 --fixed-fps 時不會等實際時間，30 個 physics frame 一下就跑完
	await _wait(30)
	_realtime = Time.get_ticks_msec() - suite_started > 300
	if _realtime:
		print("（沒有加 --fixed-fps 60：改用 %d 倍速執行，會比較慢）" % int(REALTIME_SPEED))
		# physics frame 的 delta 是「每秒次數的倒數 × time_scale」，兩個一起調，遊戲裡的每一步才會和平常一樣大
		Engine.physics_ticks_per_second = int(60 * REALTIME_SPEED)
		Engine.max_physics_steps_per_frame = int(REALTIME_SPEED) * 4
	LevelScript = load("res://Assets/Script/level.gd")
	LevelData = load("res://Assets/Script/levels.gd")
	Progress = load("res://Assets/Script/progress.gd")
	_reset_progress()

	await _test("關卡資料格式", _test_level_data)
	await _test("機關：直線滑到底、收集寶石、側推推不動", _test_straight)
	await _test("機關：彎道自動轉向", _test_curve)
	await _test("機關：撞碎石頭後停下", _test_rock)
	await _test("機關：緊貼石頭推不動", _test_rock_adjacent)
	await _test("機關：閘門要壓開關才通過", _test_gate)
	await _test("機關：滑行中不能再推", _test_no_push_while_sliding)
	await _test("鐵軌：放置、旋轉、拆除", _test_rail_build)
	await _test("R 重新開始會還原關卡", _test_reset)
	await _test("進度：過關解鎖下一關並存檔", _test_progress)
	for index in LevelData.LEVELS.size():
		await _test("第 %d 關「%s」照參考解法過關" % [index + 1, LevelData.LEVELS[index].get("name", "")], _test_solution.bind(index))

	_release_all()
	OS.remove_logger(_catcher)
	var seconds := (Time.get_ticks_msec() - suite_started) / 1000.0
	print("\n%d 項通過，%d 項失敗（%.1f 秒）" % [_passed, _failed_tests.size(), seconds])
	for test_name in _failed_tests:
		print("  失敗：" + test_name)
	quit(0 if _failed_tests.is_empty() else 1)

func _test(test_name: String, body: Callable) -> void:
	_failures.clear()
	_catcher.errors.clear()
	_frames = 0
	_started_msec = Time.get_ticks_msec()
	_current = test_name
	await body.call()
	_current = ""
	_release_all()
	for message in _catcher.errors:
		_failures.append("執行時印出錯誤：" + message)
	if _failures.is_empty():
		_passed += 1
		print("PASS  " + test_name)
	else:
		_failed_tests.append(test_name)
		print("FAIL  " + test_name)
		for message in _failures:
			print("      " + message)

# ---------------------------------------------------------------- 斷言與等待

func _fail(message: String) -> void:
	_failures.append(message)

func _ok() -> bool:
	return _failures.is_empty()

func _check(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
	return condition

func _equal(actual: Variant, expected: Variant, what: String) -> bool:
	return _check(actual == expected, "%s：預期 %s，實際 %s" % [what, expected, actual])

func _wait(count: int) -> void:
	for i in count:
		await physics_frame

## 等到條件成立。測試已經失敗時不再等，讓剩下的步驟很快跑完
func _wait_until(condition: Callable, max_frames: int, what: String) -> bool:
	if not _ok():
		return false
	for i in max_frames:
		if condition.call():
			return true
		await physics_frame
	if condition.call():
		return true
	_fail("等不到：" + what)
	return false

# ---------------------------------------------------------------- 場景與座標

func _reset_progress() -> void:
	Progress.reset_for_test(TEST_SAVE)
	# 頓格會改 Engine.time_scale，測試時關掉
	Progress.shake_on = false
	if FileAccess.file_exists(TEST_SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))

## 載入主場景的某一關；override 不是空的時候改用那份資料
func _load_level(index: int, override := {}) -> bool:
	_release_all()
	LevelScript.level_index = index
	LevelScript.title_seen = true
	LevelScript.override_level = override
	var old_id := current_scene.get_instance_id() if current_scene != null else 0
	change_scene_to_file(MAIN_SCENE)
	return await _wait_for_scene(old_id)

func _wait_for_scene(old_id: int) -> bool:
	level = null
	player = null
	if not await _wait_until(func() -> bool:
			return current_scene != null and current_scene.get_instance_id() != old_id and current_scene.is_node_ready(),
			300, "主場景載入"):
		return false
	level = current_scene
	# level.gd 開始時會把 time_scale 設回 1，所以每次載入後重設
	if _realtime:
		Engine.time_scale = REALTIME_SPEED
	player = get_first_node_in_group("player") as Node2D
	# 等物理伺服器把新建立的碰撞形狀登記好
	await _wait(3)
	return _check(player != null, "場景裡找不到玩家") and _check(level.get("floor_layer") != null, "根節點不是 level.gd")

func _cell_of(world_pos: Vector2) -> Vector2i:
	var layer: TileMapLayer = level.floor_layer
	return layer.local_to_map(layer.to_local(world_pos)) - level.level_origin

func _cart(cart_id: int) -> Node2D:
	for cart in get_nodes_in_group("minecart"):
		if int(cart.get_meta("cart_id", 1)) == cart_id:
			return cart
	return null

func _cart_cell(cart_id: int) -> Vector2i:
	var cart := _cart(cart_id)
	return _cell_of(cart.global_position) if cart != null else Vector2i(-99, -99)

func _any_cart_moving() -> bool:
	for cart in get_nodes_in_group("minecart"):
		if cart.is_moving:
			return true
	return false

func _has_rail(cell: Vector2i) -> bool:
	return level.rail_layer.get_cell_source_id(level.level_origin + cell) != -1

## 玩家走得進去的格子：有地板，而且沒有礦車或石頭
func _walkable(cell: Vector2i) -> bool:
	if level.floor_layer.get_cell_source_id(level.level_origin + cell) == -1:
		return false
	for group in ["minecart", "breakable"]:
		for node in get_nodes_in_group(group):
			if _cell_of(node.global_position) == cell:
				return false
	return true

## 從 from 走到 targets 其中一格的最短路線（不含起點）；走不到回傳 null
func _find_path(from: Vector2i, targets: Array) -> Variant:
	var previous := {from: from}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell in targets:
			var path: Array[Vector2i] = []
			while cell != from:
				path.push_front(cell)
				cell = previous[cell]
			return path
		for offset: Vector2i in DIRS.values():
			var next := cell + offset
			if not previous.has(next) and _walkable(next):
				previous[next] = cell
				queue.append(next)
	return null

# ---------------------------------------------------------------- 模擬輸入

func _release_all() -> void:
	for action: String in DIR_ACTIONS.values() + ["push_charge"]:
		Input.action_release(action)

func _release_directions() -> void:
	for action: String in DIR_ACTIONS.values():
		Input.action_release(action)

## 送出某個動作綁定的鍵盤按鍵（按下再放開），走 _input／_unhandled_input
func _tap(action: String) -> void:
	if not _ok():
		return
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			for pressed in [true, false]:
				var key := event.duplicate() as InputEventKey
				key.pressed = pressed
				Input.parse_input_event(key)
				Input.flush_buffered_events()
				await process_frame
			return
	_fail("動作 %s 沒有綁鍵盤按鍵" % action)

## 用方向鍵走到 targets 其中一格（最近的那一格）的中央
func _walk_to(targets: Array) -> bool:
	if not _ok():
		return false
	var path: Variant = _find_path(_cell_of(player.global_position), targets)
	if path == null:
		_fail("玩家從 %s 走不到 %s" % [_cell_of(player.global_position), targets])
		return false
	for cell: Vector2i in path:
		var goal: Vector2 = level.level_cell_to_world(cell)
		var arrived := false
		for i in 240:
			var offset := goal - player.global_position
			_release_directions()
			if absf(offset.x) <= 3.0 and absf(offset.y) <= 3.0:
				arrived = true
				break
			if absf(offset.x) >= absf(offset.y):
				Input.action_press("ui_right" if offset.x > 0.0 else "ui_left")
			else:
				Input.action_press("ui_down" if offset.y > 0.0 else "ui_up")
			await physics_frame
		if not arrived:
			_release_directions()
			_fail("玩家走不到 %s，卡在 %s（世界座標 %s）" % [cell, _cell_of(player.global_position), player.global_position])
			return false
	_release_directions()
	return await _wait_until(func() -> bool: return player.velocity.length() < 1.0, 60, "玩家停下")

## 走到目標格子旁邊並面對它（輕點方向鍵只會原地轉身）
func _face_cell(cell: Vector2i) -> bool:
	var stands: Array = []
	for offset: Vector2i in DIRS.values():
		stands.append(cell + offset)
	if not await _walk_to(stands):
		return false
	var direction := cell - _cell_of(player.global_position)
	if Vector2i(player.get_facing()) != direction:
		Input.action_press(DIR_ACTIONS[DIRS.find_key(direction)])
		await _wait(2)
		_release_directions()
		await _wait(3)
	return _equal(Vector2i(player.get_facing()), direction, "玩家面對的方向")

## 走到礦車後面，按住空白鍵蓄滿再放開。回傳礦車有沒有被推動（推動次數有沒有增加）
func _push(cart_id: int, dir: String) -> bool:
	if not _ok():
		return false
	var cart := _cart(cart_id)
	if not _check(cart != null, "找不到 %d 號礦車" % cart_id):
		return false
	if not await _walk_to([_cell_of(cart.global_position) - DIRS[dir]]):
		return false
	var before: int = level.push_count
	Input.action_press("push_charge")
	Input.action_press(DIR_ACTIONS[dir])
	await _wait_until(player.is_charge_full, 180, "蓄滿")
	_release_all()
	# 推的動畫播到撞擊畫格才真的推；等玩家回到站立（State.IDLE），再等礦車停下
	await _wait(2)
	await _wait_until(func() -> bool: return player.get("_state") == 0, 300, "推的動畫結束")
	await _wait_until(func() -> bool: return not _any_cart_moving(), 1800, "礦車停下")
	# 多等幾個 frame，讓停下那一格的寶石、開關收到碰撞
	await _wait(3)
	return _ok() and level.push_count > before

## 面對那一格，用 C／X 選好零件與方向，按 Z 放下
func _place(cell: Vector2i, symbol: String) -> bool:
	var builder: Node = level.rail_builder
	if not _check(builder != null, "這一關沒有零件") or not await _face_cell(cell):
		return false
	var kind := "straight" if symbol in "-|" else "curve"
	for i in 2:
		if builder.selected_kind != kind:
			await _tap("rail_cycle")
	for i in 4:
		if builder.selected_symbol() != symbol:
			await _tap("rail_rotate")
	if not _equal(builder.selected_symbol(), symbol, "選到的零件"):
		return false
	var layer_cell: Vector2i = level.level_origin + cell
	_equal(builder.target_cell(), layer_cell, "放置的目標格子")
	var before: int = builder.inventory[kind]
	await _tap("rail_act")
	return _ok() and builder.placed.has(layer_cell) and builder.inventory[kind] == before - 1 and _has_rail(cell)

## 面對自己放的零件按 Z 拆掉
func _remove(cell: Vector2i) -> bool:
	var builder: Node = level.rail_builder
	if not _check(builder != null, "這一關沒有零件") or not await _face_cell(cell):
		return false
	var layer_cell: Vector2i = level.level_origin + cell
	if not _check(builder.placed.has(layer_cell), "%s 沒有自己放的零件" % cell):
		return false
	var kind: String = builder.placed[layer_cell]
	var before: int = builder.inventory[kind]
	await _tap("rail_act")
	return _ok() and not builder.placed.has(layer_cell) and builder.inventory[kind] == before + 1 and not _has_rail(cell)

## 照 solutions.gd 的步驟玩
func _play(steps: Array) -> void:
	for step: Array in steps:
		if not _ok():
			return
		match step[0]:
			"push":
				_check(await _push(step[1], step[2]), "步驟 %s：礦車沒有被推動" % [step])
			"place":
				_check(await _place(Vector2i(step[1], step[2]), step[3]), "步驟 %s：零件沒有放上去" % [step])
			"remove":
				_check(await _remove(Vector2i(step[1], step[2])), "步驟 %s：零件沒有拆下來" % [step])
			_:
				_fail("步驟 %s：不認得的動作" % [step])

func _expect_cleared(pushes: int) -> void:
	if not _ok():
		return
	_check(level.is_cleared, "沒有過關（寶石 %d／%d）" % [level.gems_collected, level.gems_total])
	_equal(level.push_count, pushes, "推動次數")
	_equal(level.stars, 3, "星數")

# ---------------------------------------------------------------- 測試

## 不載入場景，只檢查 levels.gd 的資料和 solutions.gd 對不對得上
func _test_level_data() -> void:
	var levels: Array = LevelData.LEVELS
	_check(levels.size() > 0, "沒有任何關卡")
	_equal(Solutions.SOLUTIONS.size(), levels.size(), "solutions.gd 的解法數量（要和關卡數一樣）")
	for index in levels.size():
		var data: Dictionary = levels[index]
		var label := "第 %d 關" % (index + 1)
		_check(str(data.get("name", "")) != "", label + "沒有 name")
		_check(str(data.get("hint", "")) != "", label + "沒有 hint")
		_check(data.get("par") is int and data.get("par", 0) > 0, label + "沒有 par")
		var tiles: Array = data.get("tiles", [])
		var things: Array = data.get("things", [])
		if not _check(tiles.size() > 0 and tiles.size() == things.size(), label + "的 tiles 和 things 列數不一樣"):
			continue
		var counts := {}
		var width := str(tiles[0]).length()
		for y in tiles.size():
			var tile_row: String = tiles[y]
			var thing_row: String = things[y]
			if not _check(tile_row.length() == width and thing_row.length() == width, "%s第 %d 列的寬度不一樣" % [label, y]):
				continue
			for x in width:
				var tile := tile_row[x]
				var thing := thing_row[x]
				_check(tile in "#." or tile in RAIL_SYMBOLS, "%s的 tiles (%d, %d) 有不認得的符號 %s" % [label, x, y, tile])
				_check(thing in THING_SYMBOLS, "%s的 things (%d, %d) 有不認得的符號 %s" % [label, x, y, thing])
				counts[thing] = int(counts.get(thing, 0)) + 1
				if thing != ".":
					_check(tile != "#", "%s的 %s (%d, %d) 放在坑洞上" % [label, thing, x, y])
				if thing in "CD":
					_check(tile in RAIL_SYMBOLS, "%s的礦車 (%d, %d) 不在鐵軌上" % [label, x, y])
		_equal(counts.get("P", 0), 1, label + "的玩家起點數量")
		_equal(counts.get("C", 0), 1, label + "的 1 號礦車數量")
		_equal(counts.get("G", 0), 1, label + "的 1 號終點數量")
		_check(counts.get("D", 0) <= 1, label + "有超過一台 2 號礦車")
		_equal(counts.get("H", 0), counts.get("D", 0), label + "的 2 號終點數量（要和 2 號礦車一樣）")
		_check(counts.get("*", 0) >= 1, label + "沒有寶石（沒有寶石的關卡不會過關）")
		_check(counts.get("T", 0) == 0 or counts.get("o", 0) > 0, label + "有閘門但沒有開關")
		for kind: String in data.get("parts", {}):
			_check(kind in ["straight", "curve"] and int(data["parts"][kind]) > 0, "%s的 parts 有問題：%s" % [label, kind])
		if index < Solutions.SOLUTIONS.size():
			var pushes := 0
			for step: Array in Solutions.SOLUTIONS[index]:
				if step[0] == "push":
					pushes += 1
			_equal(pushes, data.get("par", 0), label + "參考解法的推動次數（要等於 par）")

func _test_straight() -> void:
	if not await _load_level(0, MAP_STRAIGHT):
		return
	_equal(level.gems_total, 1, "寶石數量")
	# 側推：礦車只能沿著鐵軌的開口走
	_check(not await _push(1, "D"), "從側面推，礦車不應該動")
	_equal(_cart_cell(1), Vector2i(1, 1), "側推後礦車的位置")
	_equal(level.push_count, 0, "側推後的推動次數")
	_check(await _push(1, "R"), "礦車沒有被推動")
	_equal(_cart_cell(1), Vector2i(5, 1), "礦車停下的位置（鐵軌盡頭）")
	_equal(level.gems_collected, 1, "收集到的寶石")
	_equal(get_nodes_in_group("minecart").size(), 1, "礦車數量")
	_expect_cleared(1)
	_check(Progress.best.is_empty(), "override_level 的測試關卡不應該寫進進度")

func _test_curve() -> void:
	if not await _load_level(0, MAP_CURVE):
		return
	_check(await _push(1, "U"), "礦車沒有被推動")
	_equal(_cart_cell(1), Vector2i(3, 2), "礦車停下的位置（轉兩個彎之後）")
	_expect_cleared(1)

func _test_rock() -> void:
	if not await _load_level(0, MAP_ROCK):
		return
	_equal(get_nodes_in_group("breakable").size(), 1, "石頭數量")
	_check(await _push(1, "R"), "礦車沒有被推動")
	_equal(_cart_cell(1), Vector2i(2, 1), "礦車停下的位置（石頭前一格）")
	_equal(get_nodes_in_group("breakable").size(), 0, "撞過之後剩下的石頭")
	_check(not level.is_cleared, "還沒到終點就過關了")
	_check(await _push(1, "R"), "石頭碎了之後礦車沒有被推動")
	_equal(_cart_cell(1), Vector2i(5, 1), "第二次推之後礦車的位置")
	_expect_cleared(2)

func _test_rock_adjacent() -> void:
	if not await _load_level(0, MAP_ROCK_ADJACENT):
		return
	_check(not await _push(1, "R"), "緊貼著石頭的礦車不應該推得動")
	_equal(_cart_cell(1), Vector2i(1, 1), "礦車的位置")
	_equal(get_nodes_in_group("breakable").size(), 1, "石頭數量（沒有滑行就撞不碎）")
	_equal(level.push_count, 0, "推動次數")

func _test_gate() -> void:
	if not await _load_level(0, MAP_GATE):
		return
	var gate: Node = get_first_node_in_group("gate")
	var switch: Node = get_first_node_in_group("rail_switch")
	if not _check(gate != null and switch != null, "找不到閘門或開關"):
		return
	_check(await _push(1, "R"), "礦車沒有被推動")
	_equal(_cart_cell(1), Vector2i(4, 1), "礦車停下的位置（關著的閘門前一格）")
	_check(gate.is_closed, "閘門應該還關著")
	# 玩家站在閘門那一格往回推：閘門只擋礦車，不擋人
	_check(await _push(1, "L"), "礦車沒有被推回去")
	_equal(_cart_cell(1), Vector2i(1, 1), "礦車停下的位置（開關上）")
	_check(switch.is_pressed, "開關應該被壓下")
	_check(not gate.is_closed, "壓到開關後閘門應該打開")
	_check(await _push(1, "R"), "礦車沒有被推動")
	_equal(_cart_cell(1), Vector2i(7, 1), "礦車停下的位置（通過閘門到終點）")
	_expect_cleared(3)

func _test_no_push_while_sliding() -> void:
	if not await _load_level(0, MAP_STRAIGHT):
		return
	var cart := _cart(1)
	# 玩家追不上滑行中的礦車，所以這裡直接呼叫礦車的方法
	_check(cart.get_pushed(Vector2.RIGHT, 48.0, player), "礦車沒有被推動")
	await _wait(2)
	_check(cart.is_moving, "礦車應該在滑行")
	_check(not cart.get_pushed(Vector2.LEFT, 48.0, player), "滑行中的礦車不應該能再推")
	_check(not cart.get_pushed(Vector2.RIGHT, 48.0, player), "滑行中的礦車不應該能再推")
	await _wait_until(func() -> bool: return not cart.is_moving, 600, "礦車停下")
	await _wait(3)
	_equal(_cart_cell(1), Vector2i(5, 1), "礦車停下的位置")
	_equal(level.push_count, 1, "推動次數")

func _test_rail_build() -> void:
	if not await _load_level(0, MAP_BUILD):
		return
	var builder: Node = level.rail_builder
	if not _check(builder != null, "有零件的關卡應該有 rail_builder"):
		return
	var gap := Vector2i(2, 1)
	_equal(builder.inventory["straight"], 1, "一開始的直軌數量")
	_check(not await _push(1, "R"), "前面是缺口，礦車不應該動")
	# 放錯方向（直的）：礦車進不去
	_check(await _place(gap, "|"), "直的直軌沒有放上去")
	_equal(builder.inventory["straight"], 0, "放下後剩下的直軌")
	_check(not await _push(1, "R"), "前方鐵軌的開口沒對準，礦車不應該動")
	_check(await _remove(gap), "零件沒有拆下來")
	_equal(builder.inventory["straight"], 1, "拆掉後拿回來的直軌")
	_check(await _place(gap, "-"), "橫的直軌沒有放上去")
	# 用完了、已經有鐵軌的格子、關卡原本的鐵軌都不能動
	_check(not builder.place(level.level_origin + Vector2i(2, 0), "straight", 0), "零件用完了不應該還能放")
	_check(not builder.remove(level.level_origin + Vector2i(3, 1)), "關卡原本的鐵軌不應該能拆")
	_check(await _push(1, "R"), "缺口補上後礦車沒有被推動")
	_equal(_cart_cell(1), Vector2i(5, 1), "礦車停下的位置")
	_expect_cleared(1)

func _test_reset() -> void:
	if not await _load_level(0, MAP_RESET):
		return
	_check(await _place(Vector2i(2, 1), "-"), "零件沒有放上去")
	_check(await _push(1, "R"), "礦車沒有被推動")
	_equal(_cart_cell(1), Vector2i(5, 1), "礦車停下的位置")
	_equal(level.gems_collected, 1, "收集到的寶石")
	_check(not level.is_cleared, "這一關不應該過關")
	if not _ok():
		return
	var old_id := level.get_instance_id()
	await _tap("reset_level")
	if not await _wait_for_scene(old_id):
		return
	_equal(level.push_count, 0, "重來後的推動次數")
	_equal(level.gems_collected, 0, "重來後收集到的寶石")
	_equal(get_nodes_in_group("gems").size(), 1, "重來後場上的寶石")
	_equal(_cart_cell(1), Vector2i(1, 1), "重來後礦車的位置")
	_equal(_cell_of(player.global_position), Vector2i(0, 2), "重來後玩家的位置")
	_check(not _has_rail(Vector2i(2, 1)), "重來後放過的零件應該不見")
	_equal(level.rail_builder.inventory["straight"], 1, "重來後的直軌數量")

func _test_progress() -> void:
	_reset_progress()
	_check(Progress.is_unlocked(0) and not Progress.is_unlocked(1), "一開始應該只解鎖第 1 關")
	if not await _load_level(0):
		return
	await _play(Solutions.SOLUTIONS[0])
	_expect_cleared(LevelData.LEVELS[0]["par"])
	_check(Progress.is_unlocked(1) and not Progress.is_unlocked(2), "過第 1 關後應該解鎖第 2 關（只到第 2 關）")
	_equal(Progress.best.get(0, 0), 3, "第 1 關的最佳星數")
	var config := ConfigFile.new()
	if _check(config.load(TEST_SAVE) == OK, "存檔沒有寫到 " + TEST_SAVE):
		_equal(config.get_value("progress", "unlocked", 0), 2, "存檔裡的解鎖進度")
		_equal(config.get_value("progress", "best", {}).get(0, 0), 3, "存檔裡第 1 關的星數")
	# 成績比較差的重玩不會蓋掉最佳星數
	Progress.record(0, 1)
	_equal(Progress.best.get(0, 0), 3, "重玩拿 1 顆星之後的最佳星數")
	_reset_progress()

func _test_solution(index: int) -> void:
	if not await _load_level(index):
		return
	var data: Dictionary = LevelData.LEVELS[index]
	var things := "".join(data["things"])
	_equal(level.level_data(), data, "載入的關卡資料")
	_equal(get_nodes_in_group("minecart").size(), things.count("C") + things.count("D"), "礦車數量")
	_equal(level.goals.size(), things.count("G") + things.count("H"), "終點數量")
	_equal(level.gems_total, things.count("*"), "寶石數量")
	_equal(get_nodes_in_group("breakable").size(), things.count("X"), "石頭數量")
	_equal(level.rail_builder != null, data.has("parts"), "有沒有放鐵軌的功能")
	if index >= Solutions.SOLUTIONS.size():
		_fail("solutions.gd 沒有這一關的解法")
		return
	await _play(Solutions.SOLUTIONS[index])
	_expect_cleared(data["par"])
	_equal(Progress.best.get(index, 0), 3, "記錄下來的星數")
