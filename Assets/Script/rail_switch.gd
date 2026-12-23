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
## 停在開關上的礦車會把開關整個蓋住，這時在格子右上角另外畫一顆蓋在礦車上面的小燈。
## z_index 是相對開關本身（貼在地上的那一層，-2）的，加 3 之後在礦車（0）上面
const LAMP_Z_INDEX := 3
var _carts_on := 0
## 正壓著開關的礦車。礦車換圖案時會換掉碰撞形狀（等於離開又進來一次），掉格時前後兩塊形狀也可能
## 一出一進，所以不靠 body_exited 判斷離開：礦車的中心離開這一格夠遠才算，不然一次經過會切換好幾次
var _pressing: Array[Node2D] = []
var _lamp: Node2D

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
	area.body_exited.connect(_on_body_exited)
	_lamp = Node2D.new()
	_lamp.name = "Lamp"
	_lamp.z_index = LAMP_Z_INDEX
	_lamp.visible = false
	_lamp.draw.connect(_draw_lamp)
	add_child(_lamp)

func _on_body_exited(body: Node) -> void:
	if body.is_in_group("minecart"):
		_carts_on = maxi(_carts_on - 1, 0)
		_lamp.visible = _carts_on > 0

func _physics_process(_delta: float) -> void:
	for i in range(_pressing.size() - 1, -1, -1):
		var cart := _pressing[i]
		if not is_instance_valid(cart) or cart.global_position.distance_to(global_position) > cell_size.x * 0.9:
			_pressing.remove_at(i)

func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("minecart"):
		return
	_carts_on += 1
	_lamp.visible = true
	if body in _pressing:
		return
	_pressing.append(body)
	is_pressed = not is_pressed
	queue_redraw()
	_lamp.queue_redraw()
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

## 格子右上角的小燈：外框加上目前燈號的顏色
func _draw_lamp() -> void:
	var px := cell_size.x / 16.0
	var center := Vector2(cell_size.x / 2.0 - px * 2.5, -cell_size.y / 2.0 + px * 2.5)
	_lamp.draw_rect(Rect2(center - Vector2(px * 2.5, px * 2.5), Vector2(px * 5, px * 5)), Color("2b2433"))
	_lamp.draw_rect(Rect2(center - Vector2(px * 1.5, px * 1.5), Vector2(px * 3, px * 3)), Color("6be36b") if is_pressed else Color("d4355d"))
