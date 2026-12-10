extends Node2D

## 開關：礦車壓上去（經過或停在上面）時，全部的閘門（gate 群組）一起切換開與關。
## 每壓一次切換一次，所以同一次滑行壓過兩個開關會切回原狀。玩家踩上去沒有作用。
## 礦車在算路線時也會把途中壓到的開關算進去（Minecart.gd 找 rail_switch 群組）。
## 圖案用程式畫（素材裡沒有開關的圖）。

const PixelArt := preload("res://Assets/Script/pixel_art.gd")
const MINECART_LAYER := 2

## 被礦車壓到時發出，on 是壓完之後燈是不是綠的
signal pressed(on: bool)

## 一格在畫面上的大小，由關卡在建立時設定
var cell_size := Vector2(48, 48)
## 被壓過的次數是不是奇數，只影響燈的顏色
var is_pressed := false

const PIXELS := [
	"................",
	"................",
	"................",
	"....oooooooo....",
	"...oGGGGGGGGo...",
	"..oGGooooooGGo..",
	"..oGoCCCCCCoGo..",
	"..oGoCCWWCCoGo..",
	"..oGoCCWWCCoGo..",
	"..oGoCCCCCCoGo..",
	"..oGGooooooGGo..",
	"...oGGGGGGGGo...",
	"....oooooooo....",
	"................",
	"................",
	"................",
]

func _ready() -> void:
	add_to_group("rail_switch")
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = MINECART_LAYER
	area.monitorable = false
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = cell_size.x / 3.0
	shape.shape = circle
	area.add_child(shape)
	add_child(area)
	area.body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("minecart"):
		return
	is_pressed = not is_pressed
	queue_redraw()
	pressed.emit(is_pressed)
	AudioManager.play_sfx("switch")
	for gate in get_tree().get_nodes_in_group("gate"):
		gate.toggle()

func _draw() -> void:
	var colors := {
		"o": Color("2b2433"),
		"G": Color("8a8799"),
		"W": Color("f8ffff"),
		"C": Color("6be36b") if is_pressed else Color("d4355d"),
	}
	PixelArt.draw(self, PIXELS, colors, cell_size)
