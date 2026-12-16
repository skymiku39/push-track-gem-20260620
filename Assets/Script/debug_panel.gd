extends CanvasLayer

## 工程用的除錯模式，由 level.gd 建立。按 `（Esc 下面、數字 1 左邊的鍵）或 F3 開關面板，用滑鼠操作。
## - 參數：玩家速度、蓄滿秒數、是否需要蓄力、礦車每格滑行秒數，改了立刻生效
## - 開關：無限零件（每關都能放直軌和彎道各 99 個，切換時重新開始這一關）、顯示格子與碰撞範圍
## - 動作：跳到任一關、重來、立即過關、解鎖全部關卡、全部三星、清除進度
## 參數和開關只在這次執行有效（static 變數，換關後保留），不寫進存檔；解鎖、三星、清除進度會寫進存檔。

const LevelData := preload("res://Assets/Script/levels.gd")
const Progress := preload("res://Assets/Script/progress.gd")
const MinecartScript := preload("res://Assets/Scenes/Minecart.gd")

## 可以調整的數值參數。id 對應 _read()／_write()
const PARAMS := [
	{"id": "speed", "name": "玩家移動速度", "step": 25.0, "min": 25.0, "max": 600.0, "format": "%.0f"},
	{"id": "charge_time", "name": "蓄滿所需秒數", "step": 0.05, "min": 0.05, "max": 2.0, "format": "%.2f"},
	{"id": "slide_time", "name": "礦車每格秒數", "step": 0.025, "min": 0.025, "max": 1.0, "format": "%.3f"},
]
const FONT_SIZE := 13
const PANEL_WIDTH := 340.0
const PLAYER_STATES := ["待機", "走路", "蓄力", "推動"]

static var panel_open := false
static var show_overlay := false
static var infinite_parts := false
## 調整過的參數（id → 值），沒調整過的用預設值
static var params := {}
## 第一次建立時記下的預設值
static var defaults := {}

var level: Node
var _panel: PanelContainer
var _info: Label
var _value_labels := {}
var _charge_toggle: Button
var _overlay: Node2D

func setup(p_level: Node) -> void:
	level = p_level
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var player := _player()
	if defaults.is_empty() and player != null:
		defaults = {
			"speed": float(player.get("SPEED")),
			"charge_time": float(player.get("CHARGE_TIME_FULL")),
			"slide_time": MinecartScript.push_duration,
			"require_charge": bool(player.get("require_charge")),
		}
	for id in params:
		_write(id, params[id])
	_build()
	_overlay = Overlay.new()
	_overlay.name = "DebugOverlay"
	_overlay.level = level
	_overlay.z_index = 200
	_overlay.visible = show_overlay
	level.add_child(_overlay)
	_panel.visible = panel_open
	_refresh_values()

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_QUOTELEFT or key.keycode == KEY_F3:
		panel_open = not panel_open
		_panel.visible = panel_open
		_refresh_values()
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if panel_open:
		_info.text = _info_text()

# ---------- 參數 ----------

func _player() -> Node:
	return level.get_tree().get_first_node_in_group("player") if level != null and level.is_inside_tree() else null

func _read(id: String) -> Variant:
	var player := _player()
	match id:
		"speed":
			return player.get("SPEED") if player != null else 0.0
		"charge_time":
			return player.get("CHARGE_TIME_FULL") if player != null else 0.0
		"slide_time":
			return MinecartScript.push_duration
		"require_charge":
			return player.get("require_charge") if player != null else true
	return null

func _write(id: String, value: Variant) -> void:
	var player := _player()
	match id:
		"speed":
			if player != null:
				player.set("SPEED", value)
		"charge_time":
			if player != null:
				player.set("CHARGE_TIME_FULL", value)
		"slide_time":
			MinecartScript.push_duration = value
		"require_charge":
			if player != null:
				player.set("require_charge", value)

func _adjust(spec: Dictionary, direction: int) -> void:
	var value := clampf(float(_read(spec.id)) + spec.step * direction, spec.min, spec.max)
	params[spec.id] = value
	_write(spec.id, value)
	_refresh_values()

func _reset_params() -> void:
	params.clear()
	for id in defaults:
		_write(id, defaults[id])
	_refresh_values()

func _refresh_values() -> void:
	for spec in PARAMS:
		if _value_labels.has(spec.id):
			var value := float(_read(spec.id))
			var changed := params.has(spec.id) and not is_equal_approx(value, float(defaults.get(spec.id, value)))
			_value_labels[spec.id].text = (spec.format % value) + ("＊" if changed else "")
	if _charge_toggle != null:
		_charge_toggle.set_pressed_no_signal(bool(_read("require_charge")))
		_update_toggle_text(_charge_toggle)

# ---------- 動作 ----------

func _go_to(index: int) -> void:
	level.go_to_level(index)

func _unlock_all() -> void:
	Progress.load_once()
	Progress.unlocked = LevelData.LEVELS.size()
	Progress.save()
	_refresh_ui()

func _all_three_stars() -> void:
	Progress.load_once()
	for index in LevelData.LEVELS.size():
		Progress.best[index] = 3
	Progress.unlocked = LevelData.LEVELS.size()
	Progress.save()
	_refresh_ui()

func _clear_progress() -> void:
	Progress.load_once()
	Progress.best.clear()
	Progress.unlocked = 1
	Progress.save()
	level.results.clear()
	_refresh_ui()

func _refresh_ui() -> void:
	if level.ui != null:
		level.ui.refresh()

func _set_infinite_parts(on: bool) -> void:
	infinite_parts = on
	level.restart()

func _set_overlay(on: bool) -> void:
	show_overlay = on
	_overlay.visible = on

func _set_require_charge(on: bool) -> void:
	params["require_charge"] = on
	_write("require_charge", on)

# ---------- 資訊 ----------

func _info_text() -> String:
	var lines: Array[String] = []
	var data: Dictionary = level.level_data()
	lines.append("FPS %d　關卡 %d / %d「%s」" % [Engine.get_frames_per_second(), level.level_index + 1, LevelData.LEVELS.size(), data.get("name", "")])
	lines.append("推動 %d 次（目標 %d）　寶石 %d / %d　%s" % [level.push_count, int(data.get("par", 0)), level.gems_collected, level.gems_total, "已過關" if level.is_cleared else "未過關"])
	var player := _player()
	if player != null:
		var state := int(player.get("_state"))
		lines.append("玩家 格子 %s　狀態 %s　面向 %s" % [_level_cell(player.global_position + Vector2(0, 8)), PLAYER_STATES[state] if state < PLAYER_STATES.size() else str(state), player.call("get_facing")])
	for cart in level.get_tree().get_nodes_in_group("minecart"):
		lines.append("礦車 %d 格子 %s %s" % [int(cart.get_meta("cart_id", 1)), _level_cell(cart.global_position), "滑行中" if cart.get("is_moving") else "停著"])
	if level.rail_builder != null:
		lines.append("零件 直軌 %d　彎道 %d" % [int(level.rail_builder.inventory.get("straight", 0)), int(level.rail_builder.inventory.get("curve", 0))])
	lines.append("存檔 已解鎖 %d 關　星數 %s" % [Progress.unlocked, Progress.best])
	return "\n".join(lines)

## 世界座標 → 關卡資料的座標（levels.gd 文字地圖的第幾欄、第幾列）
func _level_cell(world_pos: Vector2) -> Vector2i:
	var floor_layer: TileMapLayer = level.floor_layer
	return floor_layer.local_to_map(floor_layer.to_local(world_pos)) - level.level_origin

# ---------- 介面 ----------

func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.theme = _make_theme()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.09, 0.96)
	style.border_color = Color("ff9f43")
	style.set_border_width_all(2)
	style.set_content_margin_all(8)
	_panel.add_theme_stylebox_override("panel", style)
	# 貼著畫面右側、上下留 8 px；內容比畫面高時可以用滑鼠滾輪捲動
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -PANEL_WIDTH - 8
	_panel.offset_right = -8
	_panel.offset_top = 8
	_panel.offset_bottom = -8
	add_child(_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = false
	_panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 4)
	scroll.add_child(column)
	column.add_child(_title("除錯模式（` 或 F3 關閉）"))

	column.add_child(_title("跳到關卡"))
	var levels := GridContainer.new()
	levels.columns = LevelData.LEVELS.size()
	levels.add_theme_constant_override("h_separation", 3)
	for index in LevelData.LEVELS.size():
		levels.add_child(_button(str(index + 1), _go_to.bind(index)))
	column.add_child(levels)
	column.add_child(_row([_button("重來", level.restart), _button("立即過關", level.debug_force_clear)]))

	column.add_child(_title("參數"))
	for spec in PARAMS:
		var row := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = spec.name
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		row.add_child(_button("－", _adjust.bind(spec, -1)))
		var value_label := Label.new()
		value_label.custom_minimum_size = Vector2(64, 0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(value_label)
		_value_labels[spec.id] = value_label
		row.add_child(_button("＋", _adjust.bind(spec, 1)))
		column.add_child(row)
	_charge_toggle = _toggle("需要蓄力（關掉就按一下直接推）", bool(_read("require_charge")), _set_require_charge)
	column.add_child(_charge_toggle)
	column.add_child(_toggle("無限零件（切換時重新開始）", infinite_parts, _set_infinite_parts))
	column.add_child(_toggle("顯示格子與碰撞範圍", show_overlay, _set_overlay))
	column.add_child(_button("參數全部恢復預設", _reset_params))

	column.add_child(_title("存檔"))
	column.add_child(_row([_button("解鎖全部關卡", _unlock_all), _button("全部三星", _all_three_stars), _button("清除進度", _clear_progress)]))

	column.add_child(_title("狀態"))
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(PANEL_WIDTH - 30, 0)
	column.add_child(_info)

func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = FONT_SIZE
	var colors := {"normal": Color("2b3142"), "hover": Color("3c4560"), "pressed": Color("8a5a20"), "disabled": Color("1d212c")}
	for state in colors:
		var box := StyleBoxFlat.new()
		box.bg_color = colors[state]
		box.border_color = Color("566080")
		box.set_border_width_all(1)
		box.set_corner_radius_all(3)
		box.content_margin_left = 6
		box.content_margin_right = 6
		box.content_margin_top = 2
		box.content_margin_bottom = 2
		theme.set_stylebox(state, "Button", box)
	# 開著的開關（toggle 按鈕按下的狀態）用橘色
	var on_box := theme.get_stylebox("pressed", "Button").duplicate() as StyleBoxFlat
	on_box.border_color = Color("ff9f43")
	theme.set_stylebox("pressed", "Button", on_box)
	theme.set_stylebox("hover_pressed", "Button", on_box)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	return theme

func _title(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color("ffcf6e"))
	return label

func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	# 不拿鍵盤焦點，空白鍵和方向鍵才不會被按鈕吃掉
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	return button

## 開關：按下去是開（橘框），文字後面寫目前是開還是關
func _toggle(text: String, on: bool, action: Callable) -> Button:
	var toggle := Button.new()
	toggle.toggle_mode = true
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.set_meta("caption", text)
	toggle.set_pressed_no_signal(on)
	_update_toggle_text(toggle)
	toggle.toggled.connect(func(pressed: bool) -> void:
		_update_toggle_text(toggle)
		action.call(pressed))
	return toggle

func _update_toggle_text(toggle: Button) -> void:
	toggle.text = "%s：%s" % [toggle.get_meta("caption"), "開" if toggle.button_pressed else "關"]

func _row(children: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	for child in children:
		row.add_child(child)
	return row

## 畫出關卡格子、玩家腳下與面對的格子，以及所有碰撞形狀（礦車紅、玩家綠、其他灰）
class Overlay extends Node2D:
	var level: Node

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		if level == null or level.floor_layer == null:
			return
		var floor_layer: TileMapLayer = level.floor_layer
		var cell_size := Vector2(floor_layer.tile_set.tile_size) * floor_layer.global_scale
		var inverse := get_global_transform().affine_inverse()
		draw_set_transform_matrix(inverse)
		for cell in floor_layer.get_used_cells():
			_cell_rect(floor_layer, cell, cell_size, Color(1, 1, 1, 0.18), 1.0)
		var player := level.get_tree().get_first_node_in_group("player") as Node2D
		if player != null:
			var feet := floor_layer.local_to_map(floor_layer.to_local(player.global_position + Vector2(0, 8)))
			_cell_rect(floor_layer, feet, cell_size, Color("4dd0e1"), 2.0)
			var facing: Vector2 = player.call("get_facing")
			_cell_rect(floor_layer, feet + Vector2i(facing.round()), cell_size, Color("ff6bd6"), 2.0)
		for cart in level.get_tree().get_nodes_in_group("minecart"):
			_cell_rect(floor_layer, floor_layer.local_to_map(floor_layer.to_local(cart.global_position)), cell_size, Color("ffd166"), 2.0)
		for shape_node in level.find_children("*", "CollisionShape2D", true, false):
			var cs := shape_node as CollisionShape2D
			var rect := cs.shape as RectangleShape2D
			if cs.disabled or rect == null:
				continue
			var owner_node := cs.get_parent()
			var color := Color(0.7, 0.7, 0.7, 0.5)
			if owner_node.is_in_group("minecart"):
				color = Color("ff5252")
			elif owner_node.is_in_group("player"):
				color = Color("69f0ae")
			var scale_x := cs.global_transform.get_scale().x
			draw_set_transform_matrix(inverse * cs.global_transform)
			draw_rect(Rect2(-rect.size / 2.0, rect.size), color, false, 2.0 / maxf(scale_x, 0.01))
		draw_set_transform_matrix(Transform2D.IDENTITY)

	func _cell_rect(floor_layer: TileMapLayer, cell: Vector2i, cell_size: Vector2, color: Color, width: float) -> void:
		var center := floor_layer.to_global(floor_layer.map_to_local(cell))
		draw_rect(Rect2(center - cell_size / 2.0, cell_size), color, false, width)
