extends Sprite2D
class_name Gem

## 寶石：礦車經過時被收集。掛在寶石的 Sprite2D 上即可，碰撞區域在執行時自動建立。
## 只有礦車（第 2 層）會觸發，玩家走過去不會收集；寶石本身不在任何碰撞層，不會擋住礦車。

signal collected(gem: Gem)

const MINECART_LAYER := 2
## 收集範圍的半徑（畫面上的像素），不受 Sprite 縮放影響
@export var pickup_radius := 16.0
## 用來對齊格子的 TileMapLayer；沒指定時自動找兄弟節點裡的第一個 TileMapLayer
@export var tile_map: TileMapLayer
## 開始時把寶石對齊到所在格子的中心，礦車經過哪一格就收集哪一格的寶石，路線才好預測
@export var snap_to_cell_on_ready := true

var is_collected := false
## 收集這顆寶石的礦車
var collected_by: Node = null

func _ready() -> void:
	add_to_group("gems")
	if tile_map == null:
		tile_map = _find_tile_layer()
	if snap_to_cell_on_ready and tile_map != null:
		var cell := tile_map.local_to_map(tile_map.to_local(global_position))
		global_position = tile_map.to_global(tile_map.map_to_local(cell))
	var area := Area2D.new()
	area.name = "PickupArea"
	area.collision_layer = 0
	area.collision_mask = MINECART_LAYER
	area.monitorable = false
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	# Area2D 會繼承寶石的縮放，所以半徑要換回本地座標
	var s := global_scale.x if absf(global_scale.x) > 0.001 else 1.0
	circle.radius = pickup_radius / absf(s)
	shape.shape = circle
	area.add_child(shape)
	add_child(area)
	area.body_entered.connect(_on_body_entered)

func _find_tile_layer() -> TileMapLayer:
	var parent := get_parent()
	if parent == null:
		return null
	for child in parent.get_children():
		if child is TileMapLayer:
			return child
	return null

func _on_body_entered(body: Node) -> void:
	if is_collected or not body.is_in_group("minecart"):
		return
	is_collected = true
	collected_by = body
	collected.emit(self)
	# 收集動畫：往上飄並淡出，之後移除
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "position:y", position.y - 24.0, 0.3)
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	tween.chain().tween_callback(queue_free)
