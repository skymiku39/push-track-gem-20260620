extends Node
class_name PlayerVisual

enum VisualState { IDLE, MOVE, CHARGE, PUSH }
enum FacingBasis { LEFT, LEFT_UP, LEFT_DOWN }

signal push_finished

# 動畫名稱對應 player.tscn → AnimationPlayer 內的 AnimationLibrary
const IDLE_ANIM := {
    FacingBasis.LEFT_UP: "idel_left_up",
    FacingBasis.LEFT_DOWN: "idle_left_down",
}
const MOVE_ANIM := "move_left"
const CHARGE_ANIM := "charge_left"
const PUSH_ANIM := {
    FacingBasis.LEFT: "atk_left",
    FacingBasis.LEFT_UP: "atk_left_up",
    FacingBasis.LEFT_DOWN: "atk_left_down",
}

@onready var sprite: Sprite2D = $"../Sprite2D"
@onready var animation_player: AnimationPlayer = $"../AnimationPlayer"

var state := VisualState.IDLE
var basis := FacingBasis.LEFT_DOWN
var mirrored := false

var _facing_vector := Vector2.DOWN
var _push_callback := Callable()
var _horizontal_mirror_pref := false
var _active_push_anim := ""

func _ready() -> void:
    animation_player.animation_finished.connect(_on_animation_finished)
    _apply_mirror()
    refresh_standing_facing(Vector2.DOWN)

func set_facing_from_vector(direction: Vector2, is_moving: bool = false, for_push: bool = false) -> void:
    if direction == Vector2.ZERO:
        return
    _facing_vector = direction
    var resolved := _resolve_facing(direction, is_moving, for_push)
    var new_basis: FacingBasis = resolved["basis"]
    var new_mirrored: bool = resolved["mirrored"]
    var facing_changed: bool = new_basis != basis or new_mirrored != mirrored
    basis = new_basis
    mirrored = new_mirrored
    _apply_mirror()
    if facing_changed and state == VisualState.CHARGE:
        _play_loop(CHARGE_ANIM)
    elif facing_changed and state == VisualState.MOVE:
        _play_loop(MOVE_ANIM)

func apply_push_facing(facing: Vector2) -> void:
    if facing == Vector2.ZERO:
        facing = _facing_vector
    if facing == Vector2.ZERO:
        return
    if absf(facing.x) >= absf(facing.y):
        facing = Vector2.RIGHT if facing.x > 0.0 else Vector2.LEFT
    else:
        facing = Vector2.DOWN if facing.y > 0.0 else Vector2.UP
    set_facing_from_vector(facing, false, true)

func refresh_standing_facing(facing: Vector2) -> void:
    if facing == Vector2.ZERO:
        facing = _facing_vector
    if facing == Vector2.ZERO:
        return
    # 水平方向用完整 Vector2，確保 LEFT / RIGHT 鏡像正確
    if absf(facing.x) >= absf(facing.y):
        facing = Vector2.RIGHT if facing.x > 0.0 else Vector2.LEFT
    else:
        facing = Vector2.DOWN if facing.y > 0.0 else Vector2.UP
    set_facing_from_vector(facing, false)
    enter_idle()

func get_facing_vector() -> Vector2:
    return _facing_vector

func enter_idle() -> void:
    state = VisualState.IDLE
    _apply_mirror()
    _play_still(IDLE_ANIM[basis])

func enter_move() -> void:
    state = VisualState.MOVE
    _apply_mirror()
    _play_loop(MOVE_ANIM)

func enter_charge() -> void:
    state = VisualState.CHARGE
    _apply_mirror()
    _play_loop(CHARGE_ANIM)

func enter_push(on_finished: Callable = Callable()) -> void:
    state = VisualState.PUSH
    _apply_mirror()
    _push_callback = on_finished
    _active_push_anim = PUSH_ANIM[basis]
    _play_once(_active_push_anim)

func _on_animation_finished(anim_name: StringName) -> void:
    if state != VisualState.PUSH:
        return
    if String(anim_name) != _active_push_anim:
        return
    _finish_push()

func _finish_push() -> void:
    if state != VisualState.PUSH:
        return
    state = VisualState.IDLE
    _active_push_anim = ""
    var callback := _push_callback
    _push_callback = Callable()
    if callback.is_valid():
        callback.call()
    push_finished.emit()
    refresh_standing_facing(_facing_vector)

func _play_still(anim_name: String) -> void:
    var anim := animation_player.get_animation(anim_name)
    if anim == null:
        push_warning("PlayerVisual: 找不到 AnimationPlayer 動畫 '%s'" % anim_name)
        return
    # 從 move_left 循環切回 idle 時，必須先 stop 才能正確 seek 到第 0 格
    animation_player.stop()
    anim.loop_mode = Animation.LOOP_NONE
    animation_player.play(anim_name)
    animation_player.seek(0.0, true)
    animation_player.pause()

func _play_loop(anim_name: String) -> void:
    var anim := animation_player.get_animation(anim_name)
    if anim == null:
        push_warning("PlayerVisual: 找不到 AnimationPlayer 動畫 '%s'" % anim_name)
        return
    if animation_player.is_playing() and animation_player.current_animation == anim_name:
        return
    animation_player.stop()
    anim.loop_mode = Animation.LOOP_LINEAR
    animation_player.play(anim_name)

func _play_once(anim_name: String) -> void:
    var anim := animation_player.get_animation(anim_name)
    if anim == null:
        push_warning("PlayerVisual: 找不到 AnimationPlayer 動畫 '%s'" % anim_name)
        return
    anim.loop_mode = Animation.LOOP_NONE
    animation_player.play(anim_name)

func _apply_mirror() -> void:
    sprite.flip_h = mirrored

func _resolve_facing(direction: Vector2, is_moving: bool, for_push: bool = false) -> Dictionary:
    var cardinal := direction
    if absf(direction.x) >= absf(direction.y):
        cardinal = Vector2.RIGHT if direction.x > 0.0 else Vector2.LEFT
    else:
        cardinal = Vector2.DOWN if direction.y > 0.0 else Vector2.UP

    match cardinal:
        Vector2.LEFT:
            _horizontal_mirror_pref = false
            if is_moving or for_push:
                return {"basis": FacingBasis.LEFT, "mirrored": false}
            return {"basis": FacingBasis.LEFT_DOWN, "mirrored": false}
        Vector2.RIGHT:
            _horizontal_mirror_pref = true
            if is_moving or for_push:
                return {"basis": FacingBasis.LEFT, "mirrored": true}
            return {"basis": FacingBasis.LEFT_DOWN, "mirrored": true}
        Vector2.UP:
            if is_moving:
                return {"basis": FacingBasis.LEFT, "mirrored": _horizontal_mirror_pref}
            return {"basis": FacingBasis.LEFT_UP, "mirrored": _horizontal_mirror_pref}
        _:
            if is_moving:
                return {"basis": FacingBasis.LEFT, "mirrored": _horizontal_mirror_pref}
            return {"basis": FacingBasis.LEFT_DOWN, "mirrored": _horizontal_mirror_pref}
