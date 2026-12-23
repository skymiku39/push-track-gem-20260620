extends CanvasLayer

## 遊戲介面：HUD、可開關的提示與操作說明、主選單、暫停選單、選關、過關與全破畫面。
## 由 level.gd 建立並呼叫 setup()。選單用鍵盤或手把操作：方向鍵（搖桿、十字鍵）選、Enter／空白鍵（A）確定、Esc（B）返回。
## 畫面上的按鍵說明跟著最後用的裝置切換（using_pad）。
## 選單開著的時候遊戲會暫停，所以這個節點設成暫停時照常運作。
## 選了會影響關卡的項目時呼叫 level.ui_action(id)。

const Progress := preload("res://Assets/Script/progress.gd")
const LevelData := preload("res://Assets/Script/levels.gd")
const Fonts := preload("res://Assets/Script/fonts.gd")
const OBJECT_TEXTURE := preload("res://Assets/Image/MineCar.png")
const SHEET_TEXTURE := preload("res://Assets/Image/00_design_260620-Sheet.png")

const GAME_TITLE := "礦坑推推車"
const GAME_TAGLINE := "鋪好鐵軌，把礦車推出去，收集寶石並送到終點"

const C_PANEL := Color("2b2433e8")
const C_PANEL_SOLID := Color("2b2433")
const C_BORDER := Color("8a8799")
const C_TEXT := Color("f8ffff")
const C_DIM := Color("b9b4c6")
const C_GOLD := Color("ffd166")
const C_GREEN := Color("6be36b")
const C_SLOT := Color("3a3346")
const C_SELECTED := Color("4b425c")
const C_DISABLED := Color("6c6779")

## 手把的按鍵名稱用 Xbox 的排列（依位置：A 在下、B 在右、X 在左、Y 在上）
const PAD_HELP := [["左搖桿", "移動"], ["按住 A", "蓄力，蓄滿放開推"], ["提早放開", "取消蓄力"]]
const PAD_HELP_PARTS := [["X", "放置／拆除鐵軌"], ["Y", "旋轉零件"], ["B", "切換零件"]]
const PAD_HELP_SYSTEM := [["Back", "重來這一關"], ["LB", "說明 開／關"], ["Start", "選單"]]
## 提示與選單文字裡的鍵盤按鍵 → 手把按鍵，依序取代（「按 X」要先換掉，才不會和「按 Z」換成的「按 X」混在一起）
const PAD_WORDS := [["按住空白鍵", "按住 A"], ["空白鍵", "A"], ["按 X", "按 Y"], ["按 Z", "按 X"], ["按 C", "按 B"],
	["按 R", "按 Back"], ["R 重來", "Back 重來"], ["Enter", "A"], ["Esc", "B"]]
const MENU_ACTIONS: Array[String] = ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept", "ui_cancel", "pause_menu", "reset_level"]
const GAME_ACTIONS: Array[String] = ["pause_menu", "reset_level", "toggle_help"]

var level: Node
## 最後一次輸入是不是來自手把。static：換關後保留
static var using_pad := false
## 搖桿的每個方向目前有沒有推到底，用來把搖桿當成「按一下」
var _axis_held := {}
var _menu_footer_text := ""

## 目前開著的選單："" 表示沒有，其他是 main、pause、levels、help、clear、ending
var menu_id := ""
var _menu_stack: Array[String] = []
var _items: Array = [] # 每一項是 {id, text, disabled, panel, label}
var _selected := 0
var _columns := 1
var _accept_locked_until := 0

var _root: Control
var _level_label: Label
var _name_label: Label
var _gem_label: Label
var _push_label: Label
var _stars_label: Label
var _keys_label: Label
var _objective: PanelContainer
var _objective_label: Label
var _parts_bar: PanelContainer
var _parts_row: HBoxContainer
var _tip: PanelContainer
var _tip_label: Label
var _help_card: PanelContainer
var _help_rows: VBoxContainer
var _dim: ColorRect
var _menu_title: Label
var _menu_accent: Label
var _menu_subtitle: Label
var _menu_items: GridContainer
var _menu_footer: Label

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS

func setup(p_level: Node) -> void:
	level = p_level
	Progress.load_once()
	Fonts.apply(Progress.font_id)
	_build()
	refresh()

# ---------- 小工具 ----------

func _style(bg: Color, border: Color, border_width := 3, padding := 12) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_content_margin_all(padding)
	return box

func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	return label

func _panel(bg: Color, border: Color, border_width := 3, padding := 12) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(bg, border, border_width, padding))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel

## 按鍵的小標籤
func _key_badge(text: String) -> PanelContainer:
	var badge := _panel(C_SLOT, C_BORDER, 2, 3)
	var style := badge.get_theme_stylebox("panel") as StyleBoxFlat
	style.content_margin_left = 8
	style.content_margin_right = 8
	var label := _label(text, 14, C_TEXT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_child(label)
	badge.custom_minimum_size = Vector2(34, 0)
	return badge

func _icon(texture: Texture2D, region: Rect2, size: float) -> TextureRect:
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = region
	var rect := TextureRect.new()
	rect.texture = atlas
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(size, size)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect

func stars_text(count: int) -> String:
	return "★".repeat(count) + "☆".repeat(3 - count)

# ---------- 建立 ----------

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_hud()
	_build_bottom()
	_build_help_card()
	_build_menu()

func _build_hud() -> void:
	# 左上：關卡名稱、寶石、推動次數
	var hud := _panel(C_PANEL, C_BORDER)
	hud.name = "Hud"
	hud.position = Vector2(14, 12)
	_root.add_child(hud)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	hud.add_child(column)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	column.add_child(title_row)
	_level_label = _label("", 15, C_DIM)
	_name_label = _label("", 20, C_TEXT)
	title_row.add_child(_level_label)
	title_row.add_child(_name_label)
	var stat_row := HBoxContainer.new()
	stat_row.add_theme_constant_override("separation", 8)
	column.add_child(stat_row)
	stat_row.add_child(_icon(OBJECT_TEXTURE, Rect2(80, 32, 16, 16), 26))
	_gem_label = _label("", 18, C_TEXT)
	stat_row.add_child(_gem_label)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(10, 0)
	stat_row.add_child(gap)
	_push_label = _label("", 18, C_TEXT)
	stat_row.add_child(_push_label)
	_stars_label = _label("", 18, C_GOLD)
	stat_row.add_child(_stars_label)

	# 右上：怎麼開說明與選單
	_keys_label = _label("H 說明　　Esc 選單", 14, C_DIM)
	_keys_label.name = "KeysHint"
	_keys_label.anchor_left = 1.0
	_keys_label.anchor_right = 1.0
	_keys_label.offset_left = -14
	_keys_label.offset_right = -14
	_keys_label.offset_top = 14
	_keys_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_root.add_child(_keys_label)

	# 上方中央：目前該做什麼
	_objective = _panel(C_PANEL, C_GOLD, 2, 8)
	_objective.name = "Objective"
	_objective.anchor_left = 0.5
	_objective.anchor_right = 0.5
	_objective.offset_top = 14
	_objective.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_objective_label = _label("", 17, C_GOLD)
	_objective.add_child(_objective_label)
	_root.add_child(_objective)

func _build_bottom() -> void:
	# 下方中央由下往上疊：提示、零件列
	var stack := VBoxContainer.new()
	stack.name = "Bottom"
	stack.anchor_left = 0.5
	stack.anchor_right = 0.5
	stack.anchor_top = 1.0
	stack.anchor_bottom = 1.0
	stack.offset_bottom = -14
	stack.grow_horizontal = Control.GROW_DIRECTION_BOTH
	stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.add_theme_constant_override("separation", 8)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(stack)

	_parts_bar = _panel(C_PANEL, C_BORDER, 3, 8)
	_parts_bar.name = "PartsBar"
	_parts_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_parts_row = HBoxContainer.new()
	_parts_row.add_theme_constant_override("separation", 10)
	_parts_bar.add_child(_parts_row)
	stack.add_child(_parts_bar)

	_tip = _panel(C_PANEL, C_BORDER, 2, 8)
	_tip.name = "Tip"
	_tip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var tip_row := HBoxContainer.new()
	tip_row.add_theme_constant_override("separation", 10)
	_tip.add_child(tip_row)
	tip_row.add_child(_label("提示", 15, C_GOLD))
	_tip_label = _label("", 16, C_TEXT)
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.custom_minimum_size = Vector2(560, 0)
	tip_row.add_child(_tip_label)
	stack.add_child(_tip)

func _build_help_card() -> void:
	_help_card = _panel(C_PANEL, C_BORDER)
	_help_card.name = "HelpCard"
	_help_card.anchor_left = 1.0
	_help_card.anchor_right = 1.0
	_help_card.anchor_top = 0.5
	_help_card.anchor_bottom = 0.5
	_help_card.offset_left = -14
	_help_card.offset_right = -14
	_help_card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_help_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_help_rows = VBoxContainer.new()
	_help_rows.add_theme_constant_override("separation", 7)
	_help_card.add_child(_help_rows)
	_root.add_child(_help_card)

## 操作說明的內容：[按鍵, 說明]。有零件的關卡才列出放置鐵軌的按鍵；
## 只有一種零件時切換沒有作用，can_cycle 傳 false 就不列切換
func help_entries(with_parts: bool, can_cycle := true) -> Array:
	var entries := _all_help_entries(with_parts)
	if not can_cycle:
		entries = entries.filter(func(entry: Array) -> bool: return entry[1] != "切換零件")
	return entries

func _all_help_entries(with_parts: bool) -> Array:
	if using_pad:
		return PAD_HELP + (PAD_HELP_PARTS if with_parts else []) + PAD_HELP_SYSTEM
	var entries := [["方向鍵", "移動"], ["按住空白鍵", "蓄力，蓄滿放開推"], ["提早放開", "取消蓄力"]]
	if with_parts:
		entries.append_array([["Z", "放置／拆除鐵軌"], ["X", "旋轉零件"], ["C", "切換零件"]])
	entries.append_array([["R", "重來這一關"], ["H", "說明 開／關"], ["Esc", "選單"]])
	return entries

func _fill_help_rows(container: VBoxContainer, with_parts: bool, can_cycle := true) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
	container.add_child(_label("操作", 15, C_GOLD))
	for entry in help_entries(with_parts, can_cycle):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(_key_badge(entry[0]))
		row.add_child(_label(entry[1], 15, C_TEXT))
		container.add_child(row)

func _build_menu() -> void:
	_dim = ColorRect.new()
	_dim.name = "Menu"
	_dim.color = Color(0.05, 0.03, 0.06, 0.78)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	_root.add_child(_dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.add_child(center)
	var card := _panel(C_PANEL_SOLID, C_GOLD, 4, 26)
	center.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	card.add_child(column)
	_menu_title = _label("", 44, C_GOLD)
	_menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_menu_title)
	_menu_accent = _label("", 40, C_GOLD)
	_menu_accent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_menu_accent)
	_menu_subtitle = _label("", 17, C_TEXT)
	_menu_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_menu_subtitle)
	_menu_items = GridContainer.new()
	_menu_items.add_theme_constant_override("h_separation", 10)
	_menu_items.add_theme_constant_override("v_separation", 8)
	_menu_items.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_menu_items)
	_menu_footer = _label("", 14, C_DIM)
	_menu_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_menu_footer)

# ---------- 更新 HUD ----------

func refresh() -> void:
	if level == null or _root == null:
		return
	var data: Dictionary = level.level_data()
	var in_menu := menu_id != ""
	_level_label.text = "第 %d 關" % (level.level_index + 1) if not data.is_empty() else ""
	_name_label.text = data.get("name", "")
	_gem_label.text = "%d / %d" % [level.gems_collected, level.gems_total]
	var par := int(data.get("par", 0))
	_push_label.text = "推動 %d / %d" % [level.push_count, par] if par > 0 else "推動 %d" % level.push_count
	_stars_label.text = stars_text(level.stars if level.is_cleared else level.stars_for(maxi(level.push_count, 1))) if par > 0 else ""

	var objective := ""
	if not level.is_cleared and level.gems_total > 0 and level.gems_collected >= level.gems_total and not level.goals.is_empty():
		objective = "寶石收齊了，把礦車送到終點"
	_objective_label.text = objective
	_objective.visible = objective != "" and not in_menu

	var builder: Node = level.rail_builder
	_parts_bar.visible = builder != null
	if builder != null:
		_refresh_parts(builder)
	var tip: String = data.get("hint", "")
	_tip_label.text = pad_text(tip)
	_keys_label.text = "LB 說明　　Start 選單" if using_pad else "H 說明　　Esc 選單"
	_menu_footer.text = pad_text(_menu_footer_text)
	_tip.visible = Progress.help_on and tip != "" and not in_menu
	_help_card.visible = Progress.help_on and not in_menu
	_fill_help_rows(_help_rows, builder != null, builder != null and builder.available_kinds().size() > 1)

func _refresh_parts(builder: Node) -> void:
	for child in _parts_row.get_children():
		_parts_row.remove_child(child)
		child.queue_free()
	for kind: String in builder.available_kinds():
		var selected: bool = kind == builder.selected_kind
		var slot := _panel(C_SELECTED if selected else C_SLOT, C_GOLD if selected else C_BORDER, 3, 6)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		slot.add_child(row)
		var options: Array = builder.SHAPES[kind]
		var symbol: String = options[builder.rotations[kind] % options.size()]
		var atlas: Vector2i = LevelData.RAIL_ATLAS[symbol]
		row.add_child(_icon(SHEET_TEXTURE, Rect2(Vector2(atlas) * 16.0, Vector2(16, 16)), 40))
		var count := _label("×%d" % builder.inventory[kind], 20, C_TEXT if builder.inventory[kind] > 0 else C_DISABLED)
		count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(count)
		_parts_row.add_child(slot)
	if Progress.help_on:
		var keys := HBoxContainer.new()
		keys.add_theme_constant_override("separation", 6)
		keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var part_keys := ["X", "Y", "B"] if using_pad else ["Z", "X", "C"]
		var key_entries := [[part_keys[0], "放／拆"], [part_keys[1], "旋轉"]]
		# 只有一種零件時切換沒有作用
		if builder.available_kinds().size() > 1:
			key_entries.append([part_keys[2], "切換"])
		for entry in key_entries:
			keys.add_child(_key_badge(entry[0]))
			keys.add_child(_label(entry[1], 14, C_DIM))
		_parts_row.add_child(keys)

## 用手把時，把文字裡的鍵盤按鍵換成手把按鍵
func pad_text(text: String) -> String:
	if not using_pad:
		return text
	for pair in PAD_WORDS:
		text = text.replace(pair[0], pair[1])
	return text

func toggle_help() -> void:
	Progress.help_on = not Progress.help_on
	Progress.save()
	refresh()

# ---------- 選單 ----------

func is_menu_open() -> bool:
	return menu_id != ""

## 開啟一個選單。items 的每一項是 {"id", "text"}，可以加 "disabled": true
func open_menu(id: String, title: String, accent: String, subtitle: String, items: Array,
		columns := 1, footer := "↑↓ 選擇　　Enter 確定　　Esc 返回") -> void:
	menu_id = id
	_columns = maxi(columns, 1)
	_menu_title.text = title
	_menu_title.visible = title != ""
	_menu_accent.text = accent
	_menu_accent.visible = accent != ""
	_menu_subtitle.text = subtitle
	_menu_subtitle.visible = subtitle != ""
	_menu_footer_text = footer
	_menu_footer.text = pad_text(footer)
	for child in _menu_items.get_children():
		_menu_items.remove_child(child)
		child.queue_free()
	_menu_items.columns = _columns
	_items = []
	for item: Dictionary in items:
		var panel := _panel(C_SLOT, C_BORDER, 3, 8)
		panel.custom_minimum_size = Vector2(132, 86) if _columns > 1 else Vector2(300, 0)
		var label := _label(item["text"], 16 if _columns > 1 else 20, C_TEXT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		panel.add_child(label)
		_menu_items.add_child(panel)
		_items.append({"id": item["id"], "text": item["text"], "disabled": item.get("disabled", false), "panel": panel, "label": label})
	_selected = 0
	for i in _items.size():
		if not _items[i]["disabled"]:
			_selected = i
			break
	_dim.visible = true
	get_tree().paused = true
	_update_selection()
	refresh()

func close_menu() -> void:
	menu_id = ""
	_menu_stack.clear()
	_items = []
	_dim.visible = false
	get_tree().paused = false
	# 用空白鍵／A 確定選單時，同一下不要讓玩家開始蓄力
	Input.action_release("push_charge")
	refresh()

func _update_selection() -> void:
	for i in _items.size():
		var item: Dictionary = _items[i]
		var panel: PanelContainer = item["panel"]
		var label: Label = item["label"]
		var selected := i == _selected
		panel.add_theme_stylebox_override("panel", _style(C_SELECTED if selected else C_SLOT, C_GOLD if selected else C_BORDER, 3, 8))
		label.add_theme_color_override("font_color", C_DISABLED if item["disabled"] else (C_GOLD if selected else C_TEXT))

func selected_id() -> String:
	if _items.is_empty():
		return ""
	return _items[_selected]["id"]

func item_ids() -> Array:
	var ids := []
	for item in _items:
		ids.append(item["id"])
	return ids

func _move_selection(step: int) -> void:
	if _items.is_empty():
		return
	var index := _selected
	for attempt in _items.size():
		index += step
		if index < 0 or index >= _items.size():
			return
		if not _items[index]["disabled"]:
			_selected = index
			_update_selection()
			AudioManager.play_sfx("footstep")
			return

func show_main_menu() -> void:
	_menu_stack.clear()
	var items := [
		{"id": "start", "text": "繼續遊戲" if Progress.has_progress() else "開始遊戲"},
		{"id": "levels", "text": "選擇關卡"},
		{"id": "help", "text": "操作說明"},
		{"id": "toggle_help", "text": _toggle_text("遊戲中顯示說明", Progress.help_on)},
		{"id": "toggle_shake", "text": _toggle_text("畫面震動", Progress.shake_on)},
		{"id": "cycle_font", "text": _font_text()},
	]
	# 網頁版關不掉分頁，離開只會讓畫面停住
	if not OS.has_feature("web"):
		items.append({"id": "quit", "text": "離開遊戲"})
	open_menu("main", GAME_TITLE, "", GAME_TAGLINE, items, 1, "↑↓ 選擇　　Enter 確定")

func show_pause_menu() -> void:
	_menu_stack.clear()
	var items := [
		{"id": "resume", "text": "繼續"},
		{"id": "restart", "text": "重新開始這一關"},
		{"id": "levels", "text": "選擇關卡"},
		{"id": "help", "text": "操作說明"},
		{"id": "toggle_help", "text": _toggle_text("遊戲中顯示說明", Progress.help_on)},
		{"id": "toggle_shake", "text": _toggle_text("畫面震動", Progress.shake_on)},
		{"id": "cycle_font", "text": _font_text()},
		{"id": "main_menu", "text": "回主選單"},
	]
	open_menu("pause", "暫停", "", "第 %d 關　%s" % [level.level_index + 1, level.level_data().get("name", "")], items)

func show_levels() -> void:
	var items := []
	for i in LevelData.LEVELS.size():
		var unlocked := Progress.is_unlocked(i)
		var stars := int(Progress.best.get(i, 0))
		var status := stars_text(stars) if stars > 0 else ("未過關" if unlocked else "未解鎖")
		items.append({"id": "level:%d" % i, "text": "%d\n%s\n%s" % [i + 1, LevelData.LEVELS[i]["name"], status], "disabled": not unlocked})
	# 排成兩列：12 關是 6×2
	open_menu("levels", "選擇關卡", "", "過關就會解鎖下一關", items, ceili(items.size() / 2.0), "←→↑↓ 選擇　　Enter 確定　　Esc 返回")
	# 預設停在目前這一關
	var current: int = level.level_index
	if current < _items.size() and not _items[current]["disabled"]:
		_selected = current
		_update_selection()

func show_help() -> void:
	var lines := []
	for entry in help_entries(true):
		lines.append("%s　　%s" % [entry[0], entry[1]])
	lines.append("")
	lines.append("礦車只能沿著鐵軌走，推一下就滑到底。")
	lines.append("收集全部寶石，並讓礦車停在終點上就過關。")
	lines.append("零件不夠用時，鋪一段、推過去、拆掉再鋪下一段。")
	open_menu("help", "操作說明", "", "\n".join(lines), [{"id": "back", "text": "返回"}], 1, "Enter 或 Esc 返回")

func show_clear() -> void:
	_menu_stack.clear()
	var par := int(level.level_data().get("par", 0))
	var detail := "推動 %d 次" % level.push_count
	if par > 0:
		detail += "（目標 %d 次）" % par
	var items := []
	if level.is_last_level():
		items.append({"id": "ending", "text": "看結果"})
	else:
		items.append({"id": "next", "text": "下一關"})
	items.append({"id": "restart", "text": "再挑戰一次"})
	items.append({"id": "levels", "text": "選擇關卡"})
	open_menu("clear", "過關！", stars_text(level.stars), detail, items, 1, "↑↓ 選擇　　Enter 確定　　R 重來")
	# 過關畫面是自己跳出來的：剛好在按空白鍵蓄力的話，不要馬上被當成選了「下一關」
	_accept_locked_until = Time.get_ticks_msec() + 400

func show_ending() -> void:
	_menu_stack.clear()
	var total := LevelData.LEVELS.size() * 3
	var earned := 0
	var missing := 0
	for index in LevelData.LEVELS.size():
		var best := int(Progress.best.get(index, 0))
		earned += best
		if best < 3:
			missing += 1
	# 推動次數只記在這次開啟遊戲以後過的關卡（不存檔）。從存檔繼續、沒有每一關都重過的話，總數會少算，所以不顯示
	var detail := ""
	if level.results.size() >= LevelData.LEVELS.size():
		detail = "這一輪總共推動 %d 次\n" % level.total_pushes()
	if missing == 0:
		detail += "每一關都拿到三顆星！"
	else:
		detail += "還有 %d 關沒拿到三顆星" % missing
	open_menu("ending", "全部過關！", "★ %d / %d" % [earned, total], detail,[{"id": "main_menu", "text": "回主選單"}, {"id": "levels", "text": "選擇關卡"}], 1, "↑↓ 選擇　　Enter 確定")

func _toggle_text(name: String, on: bool) -> String:
	return "%s：%s" % [name, "開" if on else "關"]

func _font_text() -> String:
	return "字型：%s" % Fonts.display_name(Progress.font_id)

func _reopen(id: String) -> void:
	var keep := _selected
	match id:
		"main":
			show_main_menu()
		"pause":
			show_pause_menu()
		"clear":
			show_clear()
		"ending":
			show_ending()
		_:
			close_menu()
			return
	_selected = clampi(keep, 0, _items.size() - 1)
	_update_selection()

func _activate() -> void:
	if _items.is_empty() or _items[_selected]["disabled"]:
		return
	var id: String = _items[_selected]["id"]
	AudioManager.play_sfx("rail_place")
	match id:
		"levels", "help":
			var stack := _menu_stack.duplicate()
			stack.append(menu_id)
			var keep := _selected
			if id == "levels":
				show_levels()
			else:
				show_help()
			_menu_stack = stack
			_return_selection = keep
		"back":
			_back()
		"toggle_help":
			Progress.help_on = not Progress.help_on
			Progress.save()
			_reopen(menu_id)
		"toggle_shake":
			Progress.shake_on = not Progress.shake_on
			Progress.save()
			_reopen(menu_id)
		"cycle_font":
			Progress.font_id = Fonts.next_id(Progress.font_id)
			Progress.save()
			Fonts.apply(Progress.font_id)
			_reopen(menu_id)
		"resume":
			close_menu()
		"ending":
			show_ending()
		_:
			# 會換關或離開的項目交給關卡處理
			close_menu()
			level.ui_action(id)

var _return_selection := 0

## Esc：回上一層選單；沒有上一層時，暫停選單會關掉，其他選單不動
func _back() -> void:
	if not _menu_stack.is_empty():
		var previous: String = _menu_stack.pop_back()
		var stack := _menu_stack.duplicate()
		_selected = _return_selection
		_reopen(previous)
		_menu_stack = stack
	elif menu_id == "pause":
		close_menu()

# ---------- 輸入 ----------

## 這個事件是不是「按下」某個動作。搖桿的事件只要有在動就會一直送，所以要自己記住上一次的狀態，
## 從沒推到推過一半才算按一下。同一個事件要對每個動作都問一次，狀態才會更新（見 _pressed_action）
func _just_pressed(event: InputEvent, action: String) -> bool:
	if event is InputEventJoypadMotion:
		if not event.is_action(action):
			return false
		var now := event.get_action_strength(action) >= 0.5
		var before: bool = _axis_held.get(action, false)
		_axis_held[action] = now
		return now and not before
	return event.is_action_pressed(action)

## 事件按下了 actions 裡的哪一個動作，都不是就回傳空字串
func _pressed_action(event: InputEvent, actions: Array[String]) -> String:
	var found := ""
	for action in actions:
		if _just_pressed(event, action) and found == "":
			found = action
	return found

## 記住最後用的是鍵盤還是手把，換了就更新畫面上的按鍵說明
func _note_device(event: InputEvent) -> void:
	var pad := using_pad
	if event is InputEventKey:
		pad = false
	elif event is InputEventJoypadButton:
		pad = true
	elif event is InputEventJoypadMotion and absf(event.axis_value) >= 0.5:
		pad = true
	if pad != using_pad:
		using_pad = pad
		refresh()
		if menu_id == "help":
			# 操作說明的內容就是按鍵表，重開一次才會換
			var stack := _menu_stack.duplicate()
			show_help()
			_menu_stack = stack

## 滑鼠在選單裡：移到項目上就選取，按左鍵確定（網頁版的玩家常會直接用滑鼠點）
func _mouse_input(event: InputEventMouse) -> void:
	var hovered := -1
	for i in _items.size():
		var panel: Control = _items[i]["panel"]
		if not _items[i]["disabled"] and panel.get_global_rect().has_point(event.position):
			hovered = i
			break
	if hovered < 0:
		return
	if hovered != _selected:
		_selected = hovered
		_update_selection()
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_activate()

func _input(event: InputEvent) -> void:
	if level == null:
		return
	if event is InputEventMouse:
		if menu_id != "":
			_mouse_input(event)
		return
	if event is InputEventKey:
		if not event.pressed or event.echo:
			return
	elif not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	_note_device(event)
	# 換關會把這個節點移出場景樹，之後就拿不到 viewport，所以先拿好
	var viewport := get_viewport()
	if menu_id != "":
		var menu_action := _pressed_action(event, MENU_ACTIONS)
		if menu_action == "":
			return
		viewport.set_input_as_handled()
		match menu_action:
			"ui_up":
				_move_selection(-_columns)
			"ui_down":
				_move_selection(_columns)
			"ui_left":
				_move_selection(-1)
			"ui_right":
				_move_selection(1)
			"ui_accept":
				if Time.get_ticks_msec() >= _accept_locked_until:
					_activate()
			"ui_cancel", "pause_menu":
				_back()
			"reset_level":
				if menu_id in ["clear", "pause"]:
					close_menu()
					level.ui_action("restart")
		return

	var action := _pressed_action(event, GAME_ACTIONS)
	var key := event as InputEventKey
	if action == "" and key != null:
		if key.keycode == KEY_PAGEDOWN:
			action = "skip:1"
		elif key.keycode == KEY_PAGEUP:
			action = "skip:-1"
	if action == "":
		return
	viewport.set_input_as_handled()
	match action:
		"pause_menu":
			if level.is_cleared:
				show_clear()
			else:
				show_pause_menu()
		"reset_level":
			level.ui_action("restart")
		"toggle_help":
			toggle_help()
		_:
			level.ui_action(action)
