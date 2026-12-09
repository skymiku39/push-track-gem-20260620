extends Node2D

## 閘門：關著的時候擋住礦車，玩家可以直接走過去。礦車壓過開關（rail_switch.gd）時全部的閘門一起切換。
## 沒有碰撞形狀：礦車在算路線時用所在格子判斷（Minecart.gd），這樣閘門關上時不會把玩家夾住。
## 圖案用程式畫（素材裡沒有閘門的圖）。

const PixelArt := preload("res://Assets/Script/pixel_art.gd")

## 一格在畫面上的大小，由關卡在建立時設定
var cell_size := Vector2(48, 48)
var is_closed := true

const CLOSED := [
	"................",
	".ooo........ooo.",
	".oPo........oPo.",
	".oPo........oPo.",
	".oPooooooooooPo.",
	".oPRRWWRRWWRRPo.",
	".oPRRWWRRWWRRPo.",
	".oPooooooooooPo.",
	".oPo........oPo.",
	".oPooooooooooPo.",
	".oPWWRRWWRRWWPo.",
	".oPWWRRWWRRWWPo.",
	".oPooooooooooPo.",
	".oPo........oPo.",
	".ooo........ooo.",
	"................",
]
const OPEN := [
	"................",
	".ooo........ooo.",
	".oPo........oPo.",
	".oPo........oPo.",
	".oPo........oPo.",
	".oGo........oGo.",
	".oGo........oGo.",
	".oPo........oPo.",
	".oPo........oPo.",
	".oPo........oPo.",
	".oGo........oGo.",
	".oGo........oGo.",
	".oPo........oPo.",
	".oPo........oPo.",
	".ooo........ooo.",
	"................",
]
const COLORS := {
	"o": Color("2b2433"),
	"P": Color("8a8799"),
	"R": Color("d4355d"),
	"W": Color("f8ffff"),
	"G": Color("6be36b"),
}

func _ready() -> void:
	add_to_group("gate")

func toggle() -> void:
	is_closed = not is_closed
	queue_redraw()

func _draw() -> void:
	PixelArt.draw(self, CLOSED if is_closed else OPEN, COLORS, cell_size)
