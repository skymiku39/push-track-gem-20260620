extends RefCounted

## 進度與設定的存檔：各關最佳星數、解鎖到第幾關、說明與畫面震動的開關。
## 存在 user://（Windows 上是 %APPDATA%\Godot\app_userdata\<專案名稱>\）。

static var save_path := "user://progress.cfg"
## 關卡編號 → 最佳星數
static var best := {}
## 已經解鎖的關卡數（第 1 關一開始就解鎖，過一關解鎖下一關）
static var unlocked := 1
## 是否顯示提示與操作說明
static var help_on := true
## 是否開啟畫面震動
static var shake_on := true
## 介面字型（fonts.gd 的 CHOICES 裡的 id）
static var font_id := "cubic"
static var _loaded := false

static func load_once() -> void:
	if _loaded:
		return
	_loaded = true
	var config := ConfigFile.new()
	if config.load(save_path) != OK:
		return
	unlocked = maxi(1, int(config.get_value("progress", "unlocked", 1)))
	help_on = _as_bool(config.get_value("settings", "help_on", true), true)
	shake_on = _as_bool(config.get_value("settings", "shake_on", true), true)
	font_id = str(config.get_value("settings", "font", "cubic"))
	best.clear()
	var saved: Variant = config.get_value("progress", "best", {})
	if saved is Dictionary:
		for key in saved:
			best[int(key)] = clampi(int(saved[key]), 0, 3)

## 存檔被手動改壞（型別不對）時用預設值，不要讓腳本出錯
static func _as_bool(value: Variant, fallback: bool) -> bool:
	return value if value is bool else fallback

static func save() -> void:
	var config := ConfigFile.new()
	config.set_value("progress", "unlocked", unlocked)
	config.set_value("progress", "best", best)
	config.set_value("settings", "help_on", help_on)
	config.set_value("settings", "shake_on", shake_on)
	config.set_value("settings", "font", font_id)
	config.save(save_path)

## 記錄某一關過關的星數，並解鎖下一關
static func record(index: int, stars: int) -> void:
	load_once()
	best[index] = maxi(stars, int(best.get(index, 0)))
	unlocked = maxi(unlocked, index + 2)
	save()

static func is_unlocked(index: int) -> bool:
	load_once()
	return index < unlocked

static func has_progress() -> bool:
	load_once()
	return not best.is_empty()

## 把狀態清回預設值並指定存檔位置（測試用，不會動到玩家的存檔）
static func reset_for_test(path: String) -> void:
	save_path = path
	best = {}
	unlocked = 1
	help_on = true
	shake_on = true
	font_id = "cubic"
	_loaded = true
