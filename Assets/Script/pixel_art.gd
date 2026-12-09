extends RefCounted

## 用文字描述的像素圖：每個字元是一個像素，對照 colors 上色，沒列在 colors 裡的字元是透明。
## 素材圖集裡沒有的東西（石頭、開關、閘門）先用這個畫，之後有圖可以換成 Sprite2D。

## 把 rows 畫在 canvas 上，以原點為中心、佔滿 size 的範圍
static func draw(canvas: CanvasItem, rows: Array, colors: Dictionary, size: Vector2) -> void:
	if rows.is_empty():
		return
	var pixel := Vector2(size.x / float(String(rows[0]).length()), size.y / float(rows.size()))
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if colors.has(row[x]):
				canvas.draw_rect(Rect2(-size / 2.0 + Vector2(x, y) * pixel, pixel), colors[row[x]])
