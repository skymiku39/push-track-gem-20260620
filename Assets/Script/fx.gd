extends Node2D

## 畫面特效：鏡頭震動、粒子、短暫的頓格。由 level.gd 建立，各種事件發生時呼叫。
## 震動可以在選單裡關掉（Progress.shake_on）；粒子不受影響。

const Progress := preload("res://Assets/Script/progress.gd")

var camera: Camera2D

var _shake_strength := 0.0
var _shake_duration := 0.0
var _shake_left := 0.0

func _ready() -> void:
	z_index = 3

## 震動鏡頭：strength 是最大位移（像素），會在 duration 秒內衰減到 0
func shake(strength: float, duration: float) -> void:
	if not Progress.shake_on or camera == null:
		return
	# 正在震的話取比較強的那個，不要疊加到失控
	if strength * 1.0 >= _shake_strength * (_shake_left / maxf(_shake_duration, 0.001)):
		_shake_strength = strength
		_shake_duration = duration
		_shake_left = duration

func is_shaking() -> bool:
	return _shake_left > 0.0

func _process(delta: float) -> void:
	if camera == null:
		return
	if _shake_left <= 0.0:
		if camera.offset != Vector2.ZERO:
			camera.offset = Vector2.ZERO
		return
	_shake_left -= delta
	if _shake_left <= 0.0:
		camera.offset = Vector2.ZERO
		return
	var amount := _shake_strength * (_shake_left / _shake_duration)
	camera.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * amount

## 一次噴出一把方形粒子，播完自己消失
func burst(at: Vector2, color: Color, amount := 12, speed := 140.0, lifetime := 0.45,
		size := 5.0, direction := Vector2.UP, spread := 180.0, gravity := 420.0) -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	particles.position = to_local(at)
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = amount
	particles.lifetime = lifetime
	particles.direction = direction
	particles.spread = spread
	particles.initial_velocity_min = speed * 0.45
	particles.initial_velocity_max = speed
	particles.gravity = Vector2(0, gravity)
	particles.scale_amount_min = size * 0.6
	particles.scale_amount_max = size
	particles.color = color
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	particles.color_ramp = fade
	add_child(particles)
	particles.emitting = true
	particles.finished.connect(particles.queue_free)
	return particles

## 短暫放慢時間，讓重擊有「頓一下」的感覺
func hit_stop(seconds := 0.06) -> void:
	if not Progress.shake_on:
		return
	Engine.time_scale = 0.05
	await get_tree().create_timer(seconds, true, false, true).timeout
	Engine.time_scale = 1.0

# ---------- 各種事件 ----------

## 礦車停下：依原因決定力道。at 是礦車的位置，direction 是它原本前進的方向
func cart_impact(at: Vector2, direction: Vector2, reason: String, cells: int) -> void:
	var power := clampf(float(cells) / 3.0, 0.4, 1.0)
	var front := at + direction * 22.0
	match reason:
		"rock":
			shake(9.0, 0.3)
			hit_stop(0.07)
		"blocked", "gate":
			shake(6.0 * power, 0.2)
			burst(front, Color("ffd166"), 10, 170.0, 0.3, 4.0, -direction, 70.0, 200.0)
		"misaligned":
			shake(4.5 * power, 0.18)
			burst(front, Color("ffd166"), 8, 150.0, 0.3, 4.0, -direction, 70.0, 200.0)
		_:
			shake(2.5 * power, 0.12)
			burst(at + Vector2(0, 14), Color("b8a79c"), 6, 70.0, 0.3, 4.0, -direction, 60.0, 120.0)

## 鐵軌摩擦的火花：轉彎、煞車時從車輪往行進的反方向噴
func rail_sparks(at: Vector2, direction: Vector2, strength := 1.0) -> void:
	burst(at, Color("ffd166"), 3, 190.0 * strength, 0.22, 3.0, -direction, 35.0, 260.0)
	burst(at, Color("ff9b54"), 2, 130.0 * strength, 0.3, 3.0, -direction, 50.0, 260.0)

## 速度線：礦車後方一條沿著行進方向的細線，很快淡掉
func speed_line(at: Vector2, direction: Vector2, length: float) -> void:
	var line := Line2D.new()
	line.width = 2.0
	line.default_color = Color(1, 1, 1, 0.55)
	var start := to_local(at)
	line.points = PackedVector2Array([start, start - direction * length])
	add_child(line)
	var tween := line.create_tween()
	tween.tween_property(line, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(line.queue_free)

func rock_break(at: Vector2) -> void:
	burst(at, Color("a9a3b8"), 18, 230.0, 0.6, 7.0)
	burst(at, Color("56516a"), 12, 170.0, 0.5, 5.0)
	burst(at, Color("f8ffff"), 8, 260.0, 0.25, 4.0, Vector2.UP, 180.0, 0.0)

func gem_pickup(at: Vector2, color: Color) -> void:
	burst(at, color, 10, 150.0, 0.45, 4.0, Vector2.UP, 180.0, 160.0)
	burst(at, Color("f8ffff"), 6, 190.0, 0.3, 3.0, Vector2.UP, 180.0, 0.0)

func rail_changed(at: Vector2, placed: bool) -> void:
	burst(at, Color("d9c8b4") if placed else Color("8a8799"), 8 if placed else 6, 90.0, 0.3, 4.0, Vector2.UP, 180.0, 180.0)
	if placed:
		shake(1.5, 0.08)

func push_puff(at: Vector2, direction: Vector2) -> void:
	burst(at - direction * 18.0 + Vector2(0, 12), Color("d9c8b4"), 7, 110.0, 0.3, 4.0, -direction, 50.0, 120.0)

func switch_pressed(at: Vector2, on: bool) -> void:
	burst(at, Color("6be36b") if on else Color("d4355d"), 10, 130.0, 0.35, 4.0, Vector2.UP, 180.0, 0.0)
	shake(2.0, 0.1)

func level_clear(at: Vector2) -> void:
	for color in [Color("ffd166"), Color("6be36b"), Color("8fc2ff"), Color("ff8fa3")]:
		burst(at + Vector2(randf_range(-90, 90), randf_range(-20, 20)), color, 14, 330.0, 1.0, 6.0, Vector2.UP, 55.0, 520.0)
