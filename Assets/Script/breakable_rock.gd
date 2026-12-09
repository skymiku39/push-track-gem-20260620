extends StaticBody2D

## 擋路的石頭：玩家和礦車都過不去，要用滑行中的礦車撞一次才會碎。
## 礦車撞上時停在石頭的前一格，石頭碎掉後再推一次才能通過。
## 緊貼著石頭的礦車沒有移動就沒有撞擊力，撞不碎。
## 圖案用程式畫（素材裡沒有石頭的圖），之後有圖可以換成 Sprite2D。

signal broken

const PixelArt := preload("res://Assets/Script/pixel_art.gd")

## 一格在畫面上的大小，由關卡在建立時設定
var cell_size := Vector2(48, 48)

const PIXELS := [
	"................",
	".....oooooo.....",
	"...ooLLLLLMoo...",
	"..oLLLLLMMMMDo..",
	".oLLLWLLMMMMMDo.",
	".oLLWLLMMMoMMDo.",
	"oLLLLLMMMoMMMDDo",
	"oLLLLMMMMoMMDDDo",
	"oLLMMMMMMMoMDDDo",
	"oLMMMoMMMMMDDDDo",
	"oMMMMMoMMMDDDDDo",
	"oMMMMMMoMDDDDDDo",
	".oMMMMMMDDDDDDo.",
	".oDMMMDDDDDDDDo.",
	"..ooDDDDDDDDoo..",
	"....oooooooo....",
]
const COLORS := {
	"o": Color("2b2433"),
	"L": Color("a9a3b8"),
	"M": Color("7d7890"),
	"D": Color("56516a"),
	"W": Color("d9d5e3"),
}

var _is_broken := false

func _ready() -> void:
	add_to_group("breakable")
	add_to_group("walls")
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = cell_size
	shape.shape = rect
	add_child(shape)

func _draw() -> void:
	PixelArt.draw(self, PIXELS, COLORS, cell_size)

## 被滑行中的礦車撞上：碎掉並讓出這一格
func ram_hit() -> void:
	if _is_broken:
		return
	_is_broken = true
	remove_from_group("breakable")
	remove_from_group("walls")
	collision_layer = 0
	broken.emit()
	AudioManager.play_sfx("rock_break")
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "scale", Vector2(1.5, 1.5), 0.18)
	tween.tween_property(self, "modulate:a", 0.0, 0.18)
	tween.chain().tween_callback(queue_free)
