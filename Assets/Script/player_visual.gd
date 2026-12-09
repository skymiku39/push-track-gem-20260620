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
const CHARGE_ANIM := "charge_left"            # 蓄力：統一用向左蓄力
const PUSH_ANIM := {
	FacingBasis.LEFT: "atk_left",             # 推（攻擊）：正左
	FacingBasis.LEFT_UP: "atk_left_up",       # 推（攻擊）：左上
	FacingBasis.LEFT_DOWN: "atk_left_down",   # 推（攻擊）：左下
}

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

## 蓄力畫格裡，P 和箭頭佔畫格上方這個比例（80 px 的畫格裡大約是最上面 28 px），以下才是角色
const CHARGE_ICON_SPLIT := 0.35
## 推的動畫播放速度（原本的動畫長 0.4～0.6 秒）
const PUSH_ANIM_SPEED := 1.8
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
	# 監聽動畫播放器：當任何動畫播完時，通知 _on_animation_finished
	animation_player.animation_finished.connect(_on_animation_finished)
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
	if facing_changed and state == VisualState.CHARGE:
		_play_loop(CHARGE_ANIM)
	elif facing_changed and state == VisualState.MOVE:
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
	_apply_mirror()
	_play_still(IDLE_ANIM[basis]) # 播放單張靜止的 Idle 畫面

func enter_move() -> void:
	state = VisualState.MOVE
	_apply_mirror()
	_play_loop(MOVE_ANIM)         # 循環播放跑步

func enter_charge() -> void:
	state = VisualState.CHARGE
	_apply_mirror()
	_play_loop(CHARGE_ANIM)       # 循環播放蓄力

## 進入推車狀態，並傳入一個「播完動畫後要做的事情」的函數
func enter_push(on_finished: Callable = Callable()) -> void:
	state = VisualState.PUSH
	_apply_mirror()
	_push_callback = on_finished
	_active_push_anim = PUSH_ANIM[basis]
	_play_once(_active_push_anim) # 只播放一次推車（攻擊）動作

# --- 內部動畫訊號處理 ---

## 當動畫播放結束時自動觸發
func _on_animation_finished(anim_name: StringName) -> void:
	if state != VisualState.PUSH:
		return
	# 確保播完的動畫正是我們當時發動的推車動畫
	if String(anim_name) != _active_push_anim:
		return
	_finish_push()

## 結束推車狀態，呼叫回呼函數
func _finish_push() -> void:
	if state != VisualState.PUSH:
		return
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

## 只播放一次的動畫（用於推）
func _play_once(anim_name: String) -> void:
	var anim := animation_player.get_animation(anim_name)
	if anim == null:
		push_warning("PlayerVisual: 找不到 AnimationPlayer 動畫 '%s'" % anim_name)
		return
	anim.loop_mode = Animation.LOOP_NONE
	# 推的動畫播完之前玩家不能動，播快一點操作才不會卡
	animation_player.play(anim_name, -1, PUSH_ANIM_SPEED)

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
