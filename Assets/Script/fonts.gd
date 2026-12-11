extends RefCounted

## 介面字型。網頁版借不到系統的中文字型，所以遊戲自己帶三套，可在選單切換，選擇存在 progress.gd。
## 套用方式是換掉預設主題的字型：沒有指定字型的 Label 都會跟著換。
## Fusion Pixel 與 Noto Sans TC 是只含遊戲用到的字的子集（tools/make_fonts.py 產生），
## 缺字時由完整的俐方體補上；俐方體缺的符號由 Noto 補上。

const CHOICES: Array[Dictionary] = [
	{"id": "cubic", "name": "俐方體 11 號", "path": "res://Assets/Fonts/Cubic_11.ttf"},
	{"id": "fusion", "name": "Fusion Pixel", "path": "res://Assets/Fonts/FusionPixel12-zh_tw-subset.ttf"},
	{"id": "noto", "name": "Noto Sans TC", "path": "res://Assets/Fonts/NotoSansTC-Medium-subset.ttf"},
]
const DEFAULT_ID := "cubic"
## 缺字時依序找的字型
const FALLBACKS := {
	"cubic": ["noto"],
	"fusion": ["cubic", "noto"],
	"noto": ["cubic"],
}

static var _cache := {}

## 某個 id 在 CHOICES 裡的位置，找不到就用預設
static func index_of(id: String) -> int:
	for i in CHOICES.size():
		if CHOICES[i]["id"] == id:
			return i
	return index_of(DEFAULT_ID) if id != DEFAULT_ID else 0

static func display_name(id: String) -> String:
	return CHOICES[index_of(id)]["name"]

## 下一套字型的 id（選單切換用）
static func next_id(id: String) -> String:
	return CHOICES[(index_of(id) + 1) % CHOICES.size()]["id"]

## 把 id 這套字型設成全部介面的字型
static func apply(id: String) -> void:
	var font := get_font(id)
	ThemeDB.fallback_font = font
	# 預設主題自己帶著字型，要連它一起換，已經建立的 Label 才會跟著更新
	ThemeDB.get_default_theme().default_font = font

static func get_font(id: String) -> Font:
	var choice: Dictionary = CHOICES[index_of(id)]
	if _cache.has(choice["id"]):
		return _cache[choice["id"]]
	var file := _load_file(choice)
	var variation := FontVariation.new()
	variation.base_font = file
	# 補字用的字型直接用檔案本身（不是 FontVariation），避免互相補字形成循環
	var backups: Array[Font] = []
	for backup_id in FALLBACKS[choice["id"]]:
		backups.append(_load_file(CHOICES[index_of(backup_id)]))
	variation.fallbacks = backups
	_cache[choice["id"]] = variation
	return variation

## 像素字型也照一般字型在實際大小繪製並保留反鋸齒：介面的字級不是原生大小的整數倍，
## 畫面又會整體放大，用點陣放大的話筆畫粗細不均，反而難讀
static func _load_file(choice: Dictionary) -> FontFile:
	return load(choice["path"]) as FontFile
