extends Node
class_name PlayerVisual

# --- 狀態與方向定義 ---
enum VisualState { IDLE, MOVE, CHARGE, PUSH }         # 視覺狀態：閒置、移動、蓄力、推
enum FacingBasis { LEFT, LEFT_UP, LEFT_DOWN }         # 美術素材基礎方向：左、左上、左下

signal push_finished # 當推的動作完全結束時發出的訊號

# --- 動畫庫對照表（對應 AnimationPlayer 內的名稱） ---
const IDLE_ANIM := {
	FacingBasis.LEFT_UP: "idel_left_up",     # 註：這裡原本拼音為 idel 喔
	FacingBasis.LEFT_DOWN: "idle_left_down",
}
const MOVE_ANIM := "move_left"                # 移動：統一用向左跑，靠翻轉做出向右跑
# 蓄力不播循環動畫，畫格跟著蓄力進度走（見 set_charge_ratio）
const CHARGE_FRAMES: Array[int] = [24, 25]   # 蓄力中：前半、後半
const CHARGE_BURST_FRAME := 26                # 剛蓄滿：光圈爆開
const CHARGE_FULL_FRAME := 27                 # 蓄滿後維持：發光
const CHARGE_BURST_TIME := 0.1
## 蓄滿後左右抖動的幅度（玩家節點的本地座標，畫面上是一半）與每一下的秒數
const CHARGE_SHAKE := 2.0
const CHARGE_SHAKE_STEP := 0.05
const PUSH_ANIM := {
	FacingBasis.LEFT: "atk_left",             # 推（攻擊）：正左
	FacingBasis.LEFT_UP: "atk_left_up",       # 推（攻擊）：左上
	FacingBasis.LEFT_DOWN: "atk_left_down",   # 推（攻擊）：左下
}
## 推的動作不用 AnimationPlayer 等速播放，畫格與節奏寫在這裡：frames 是畫格，impact 是撞擊那一格的位置。
## 節奏是「慢慢蓄勢 → 很快甩出去 → 撞擊那一格停一下 → 緩緩收回」，每一格的長度見 _push_frame_time()
const PUSH_FRAMES := {
	"atk_left": {"frames": [6, 7, 8, 9, 10, 11], "impact": 3},
	"atk_left_up": {"frames": [12, 13, 14, 15], "impact": 2},
	"atk_left_down": {"frames": [18, 19, 20, 21, 22], "impact": 3},
}
const PUSH_WINDUP_TIME := 0.07      # 蓄勢的畫格
const PUSH_SNAP_TIME := 0.04        # 撞擊前一格：甩出去，最短
const PUSH_HIT_HOLD := 0.14         # 撞擊那一格，有推動礦車時停久一點
const PUSH_MISS_HOLD := 0.07        # 沒推動時很快彈回來
const PUSH_RECOVER_TIME := 0.07     # 收回的畫格
const PUSH_SETTLE_TIME := 0.11      # 最後一格
## 撞擊時圖案往前衝（推動）或往後彈（沒推動）的距離，玩家節點的本地座標
const PUSH_NUDGE := 8.0

# 取得父節點（Player）身上的 Sprite 與 動畫播放器
@onready var sprite: Sprite2D = $"../Sprite2D"
@onready var animation_player: AnimationPlayer = $"../AnimationPlayer"

# --- 當前狀態變數 ---
var state := VisualState.IDLE
var basis := FacingBasis.LEFT_DOWN
var mirrored := false # 目前是否處於水平翻轉狀態

var _facing_vector := Vector2.DOWN
var _push_callback := Callable()        # 儲存推完動畫後的動態回呼函數
var _horizontal_mirror_pref := false   # 記憶上一次是朝左(false)還是朝右(true)
var _active_push_anim := ""            # 當前正在播放的推動畫名稱
var _charge_material: ShaderMaterial
var _impact_callback := Callable()      # 播到撞擊畫格時要做的事
var _push_frames: Array = []
var _push_impact_index := 0
var _push_index := 0
var _push_timer := 0.0
var _push_hit := false
var _nudge_tween: Tween
var _charge_full_for := -1.0            # 蓄滿之後經過的秒數，還沒蓄滿是 -1

## 蓄力畫格裡，P 和箭頭佔畫格上方這個比例（80 px 的畫格裡大約是最上面 28 px），以下才是角色
const CHARGE_ICON_SPLIT := 0.35
## mirror 開啟時，只把每個畫格 split 以下的部分左右翻轉
const CHARGE_SHADER := "shader_type canvas_item;
uniform vec2 frames = vec2(1.0, 1.0);
uniform float split = 0.35;
uniform bool mirror = false;
void fragment() {
	vec2 scaled = UV * frames;
	vec2 cell = floor(scaled);
	vec2 local = fract(scaled);
	if (mirror && local.y > split) {
		local.x = 1.0 - local.x;
	}
	COLOR = texture(TEXTURE, (cell + local) / frames) * COLOR.a;
}
"

func _ready() -> void:
	_apply_mirror()
	refresh_standing_facing(Vector2.DOWN) # 遊戲開始預設面向下方閒置

## 核心控制：根據輸入向量計算角色該面向哪裡、該不該翻轉
func set_facing_from_vector(direction: Vector2, is_moving: bool = false, for_push: bool = false) -> void:
	if direction == Vector2.ZERO:
		return
	_facing_vector = direction
	
	# 1. 透過演算法計算出該用哪張基礎素材(basis)以及要不要翻轉(mirrored)
	var resolved := _resolve_facing(direction, is_moving, for_push)
	var new_basis: FacingBasis = resolved["basis"]
	var new_mirrored: bool = resolved["mirrored"]
	
	# 檢查方向或鏡像有沒有改變
	var facing_changed: bool = new_basis != basis or new_mirrored != mirrored
	
	basis = new_basis
	mirrored = new_mirrored
	_apply_mirror() # 即時套用翻轉
	
	# 2. 如果在移動或蓄力中轉向了，立刻重新刷新播放對應動畫，避免動作卡住
	if facing_changed and state == VisualState.MOVE:
		_play_loop(MOVE_ANIM)

## 設定推東西時的面朝方向
func apply_push_facing(facing: Vector2) -> void:
	if facing == Vector2.ZERO:
		facing = _facing_vector
	if facing == Vector2.ZERO:
		return
	# 強制將斜向輸入轉換為純十字方向
	if absf(facing.x) >= absf(facing.y):
		facing = Vector2.RIGHT if facing.x > 0.0 else Vector2.LEFT
	else:
		facing = Vector2.DOWN if facing.y > 0.0 else Vector2.UP
	set_facing_from_vector(facing, false, true)

## 刷新站立（閒置）時的面朝方向，並進入閒置狀態
func refresh_standing_facing(facing: Vector2) -> void:
	if facing == Vector2.ZERO:
		facing = _facing_vector
	if facing == Vector2.ZERO:
		return
	if absf(facing.x) >= absf(facing.y):
		facing = Vector2.RIGHT if facing.x > 0.0 else Vector2.LEFT
	else:
		facing = Vector2.DOWN if facing.y > 0.0 else Vector2.UP
	set_facing_from_vector(facing, false)
	enter_idle()

func get_facing_vector() -> Vector2:
	return _facing_vector

# --- 狀態切換命令（供 player.gd 呼叫） ---

func enter_idle() -> void:
	state = VisualState.IDLE
	sprite.position.x = 0.0
	_apply_mirror()
	_play_still(IDLE_ANIM[basis]) # 播放單張靜止的 Idle 畫面

func enter_move() -> void:
	state = VisualState.MOVE
	sprite.position.x = 0.0
	_apply_mirror()
	_play_loop(MOVE_ANIM)         # 循環播放跑步

func enter_charge() -> void:
	state = VisualState.CHARGE
	_apply_mirror()
	animation_player.stop()
	if _nudge_tween != null:
		_nudge_tween.kill()
	sprite.position = Vector2.ZERO
	_charge_full_for = -1.0
	set_charge_ratio(0.0)

## 蓄力進度（0～1）→ 畫格。原本四格循環播放，看不出蓄到哪裡、蓄滿了沒；
## 現在前半、後半各一格，蓄滿的瞬間光圈爆開，之後停在發光的畫格並抖動
func set_charge_ratio(ratio: float) -> void:
	if state != VisualState.CHARGE:
		return
	if ratio < 1.0:
		_charge_full_for = -1.0
		sprite.position.x = 0.0
		sprite.frame = CHARGE_FRAMES[mini(int(ratio * CHARGE_FRAMES.size()), CHARGE_FRAMES.size() - 1)]
	elif _charge_full_for < 0.0:
		_charge_full_for = 0.0
		sprite.frame = CHARGE_BURST_FRAME

func _process(delta: float) -> void:
	if state == VisualState.CHARGE and _charge_full_for >= 0.0:
		_charge_full_for += delta
		sprite.frame = CHARGE_BURST_FRAME if _charge_full_for < CHARGE_BURST_TIME else CHARGE_FULL_FRAME
		sprite.position.x = CHARGE_SHAKE if int(_charge_full_for / CHARGE_SHAKE_STEP) % 2 == 0 else -CHARGE_SHAKE
	elif state == VisualState.PUSH:
		_push_timer -= delta
		while state == VisualState.PUSH and _push_timer <= 0.0:
			_push_index += 1
			if _push_index >= _push_frames.size():
				_finish_push()
				break
			_show_push_frame()

func _show_push_frame() -> void:
	sprite.frame = _push_frames[_push_index]
	if _push_index == _push_impact_index:
		_push_hit = _fire_impact()
		# 推動了就順勢往前衝一下，沒推動就被彈回來
		_nudge(_facing_vector * (PUSH_NUDGE if _push_hit else -PUSH_NUDGE), Tween.TRANS_BACK if _push_hit else Tween.TRANS_ELASTIC)
	_push_timer += _push_frame_time(_push_index)

func _push_frame_time(index: int) -> float:
	if index < _push_impact_index - 1:
		return PUSH_WINDUP_TIME
	if index == _push_impact_index - 1:
		return PUSH_SNAP_TIME
	if index == _push_impact_index:
		return PUSH_HIT_HOLD if _push_hit else PUSH_MISS_HOLD
	return PUSH_SETTLE_TIME if index == _push_frames.size() - 1 else PUSH_RECOVER_TIME

func _nudge(offset: Vector2, trans: Tween.TransitionType) -> void:
	if _nudge_tween != null:
		_nudge_tween.kill()
	sprite.position = offset
	_nudge_tween = sprite.create_tween()
	_nudge_tween.tween_property(sprite, "position", Vector2.ZERO, 0.22).set_trans(trans).set_ease(Tween.EASE_OUT)

## 執行撞擊時要做的事（推礦車），回傳有沒有推動
func _fire_impact() -> bool:
	var callback := _impact_callback
	_impact_callback = Callable()
	if callback.is_valid():
		return callback.call() == true
	return false

## 進入推車狀態。on_finished 在動畫播完時呼叫，on_impact 在播到撞擊畫格時呼叫（真正推動礦車的時機）。
## skip_windup 開啟時跳過動畫前段的前置動作，只留撞擊前一小段
func enter_push(on_finished: Callable = Callable(), on_impact: Callable = Callable(), skip_windup: bool = false) -> void:
	state = VisualState.PUSH
	sprite.position.x = 0.0
	_apply_mirror()
	_push_callback = on_finished
	_impact_callback = on_impact
	_active_push_anim = PUSH_ANIM[basis]
	animation_player.stop()
	_push_frames = PUSH_FRAMES[_active_push_anim]["frames"]
	_push_impact_index = PUSH_FRAMES[_active_push_anim]["impact"]
	_push_hit = false
	_push_index = maxi(_push_impact_index - 1, 0) if skip_windup else 0
	_push_timer = 0.0
	_show_push_frame()

## 結束推車狀態，呼叫回呼函數
func _finish_push() -> void:
	if state != VisualState.PUSH:
		return
	# 正常情況下早就播過撞擊畫格了；萬一沒有，結束前補上，不要漏掉這一推
	_fire_impact()
	state = VisualState.IDLE
	_active_push_anim = ""
	
	# 取出儲存的回呼函數並執行（這會通知 player.gd 把狀態改回 IDLE）
	var callback := _push_callback
	_push_callback = Callable() # 清空回呼
	if callback.is_valid():
		callback.call()
		
	push_finished.emit() # 廣播推車結束訊號
	refresh_standing_facing(_facing_vector) # 讓玩家轉回原本面向的方向站立

# --- 底層動畫播放控制 ---

## 播放靜止畫面（專門處理 Idle）
func _play_still(anim_name: String) -> void:
	var anim := animation_player.get_animation(anim_name)
	if anim == null:
		push_warning("PlayerVisual: 找不到 AnimationPlayer 動畫 '%s'" % anim_name)
		return
	animation_player.stop()
	anim.loop_mode = Animation.LOOP_NONE
	animation_player.play(anim_name)
	animation_player.seek(0.0, true) # 強制將時間軸拉回第 0 秒
	animation_player.pause()          # 凍結在第一格

## 循環播放動畫（用於跑、蓄力）
func _play_loop(anim_name: String) -> void:
	var anim := animation_player.get_animation(anim_name)
	if anim == null:
		push_warning("PlayerVisual: 找不到 AnimationPlayer 動畫 '%s'" % anim_name)
		return
	# 防重複播放：如果正在播這個動畫了，就不用重播
	if animation_player.is_playing() and animation_player.current_animation == anim_name:
		return
	animation_player.stop()
	anim.loop_mode = Animation.LOOP_LINEAR # 設定為線性循環
	animation_player.play(anim_name)

## 套用鏡像翻轉
## 蓄力動畫的頭上有「P」提示字，整張翻轉會讓 P 左右顛倒。
## 所以蓄力時不用 flip_h，改用 shader 只翻轉畫格下半部的角色，上面的 P 和箭頭維持原樣。
func _apply_mirror() -> void:
	var charging := state == VisualState.CHARGE
	sprite.flip_h = mirrored and not charging
	_ensure_charge_material()
	_charge_material.set_shader_parameter("mirror", mirrored and charging)

func _ensure_charge_material() -> void:
	if _charge_material != null:
		return
	var shader := Shader.new()
	shader.code = CHARGE_SHADER
	_charge_material = ShaderMaterial.new()
	_charge_material.shader = shader
	_charge_material.set_shader_parameter("frames", Vector2(sprite.hframes, sprite.vframes))
	_charge_material.set_shader_parameter("split", CHARGE_ICON_SPLIT)
	sprite.material = _charge_material

# --- 核心方向決策演算法 ---
## 根據傳入的 Vector2，算出應該用哪張素材與要不要翻轉翻轉
func _resolve_facing(direction: Vector2, is_moving: bool, for_push: bool = false) -> Dictionary:
	var cardinal := direction
	# 將搖桿/斜向向量轉換為絕對的上下左右
	if absf(direction.x) >= absf(direction.y):
		cardinal = Vector2.RIGHT if direction.x > 0.0 else Vector2.LEFT
	else:
		cardinal = Vector2.DOWN if direction.y > 0.0 else Vector2.UP

	match cardinal:
		Vector2.LEFT:
			_horizontal_mirror_pref = false # 記憶目前偏左
			if is_moving or for_push:
				return {"basis": FacingBasis.LEFT, "mirrored": false}
			return {"basis": FacingBasis.LEFT_DOWN, "mirrored": false}
		Vector2.RIGHT:
			_horizontal_mirror_pref = true  # 記憶目前偏右
			if is_moving or for_push:
				return {"basis": FacingBasis.LEFT, "mirrored": true}  # 使用 LEFT 圖，但水平鏡像
			return {"basis": FacingBasis.LEFT_DOWN, "mirrored": true}
		Vector2.UP:
			# 向上走時，保持先前的左右記憶，避免角色隨意轉頭
			if is_moving:
				return {"basis": FacingBasis.LEFT, "mirrored": _horizontal_mirror_pref}
			return {"basis": FacingBasis.LEFT_UP, "mirrored": _horizontal_mirror_pref}
		_: # Vector2.DOWN
			if is_moving:
				return {"basis": FacingBasis.LEFT, "mirrored": _horizontal_mirror_pref}
			return {"basis": FacingBasis.LEFT_DOWN, "mirrored": _horizontal_mirror_pref}
