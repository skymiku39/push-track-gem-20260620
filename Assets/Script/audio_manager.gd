extends Node

## 音效與音樂的統一入口，在 project.godot 註冊為 autoload「AudioManager」。
## 因為是 autoload，按 R 重新載入場景時背景音樂不會中斷。
## 音檔來源見 Assets/Audio/SOURCES.md。要換成備選音效（*_alt）時，改下面的對照表即可。

const SFX_DIR := "res://Assets/Audio/sfx/"
const MUSIC_DIR := "res://Assets/Audio/music/"
const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"
## 同時可以播放的一次性音效數量，超過時最早開始播的那個會被蓋掉
const SFX_VOICES := 8
## 停止持續音效時的淡出時間，避免直接切斷產生爆音
const HELD_FADE_TIME := 0.08
const SILENT_DB := -60.0
## 音效匯流排的低通濾波截止頻率。蓄力、轉彎等音檔的高頻很重，聽起來刺耳，用它壓掉
const SFX_LOWPASS_HZ := 3200.0

## 一次性音效：事件名稱 → 檔名。寫成陣列時輪流播放，不會連續兩次播同一個
const SFX_FILES := {
	"push": "push.wav",
	"push_fail": "push_fail.wav",
	"cart_stop": "cart_stop.wav",
	"cart_turn": "cart_turn.wav",
	"gem_pickup": "gem_pickup.wav",
	"level_clear": "level_clear.wav",
	"transition": "transition.wav",
	"footstep": ["footstep_1.wav", "footstep_2.wav"],
	# 以下四個由 tools/make_sfx.py 合成
	"rock_break": "rock_break.wav",
	"rail_place": "rail_place.wav",
	"rail_remove": "rail_remove.wav",
	"switch": "switch.wav",
}

## 持續音效：用 start_held() 開始、stop_held() 結束。loop 為 true 的會循環到被停止為止
const HELD_FILES := {
	"charge": {"file": "charge.wav", "loop": false},
	"cart_roll": {"file": "cart_roll.wav", "loop": true},
}

## 各音效的音量（dB），沒列出的用 0
const VOLUME_DB := {
	"push": -3.0,
	"push_fail": -6.0,
	"cart_stop": -6.0,
	"cart_turn": -14.0,
	"gem_pickup": -9.0,
	"level_clear": -3.0,
	"transition": -6.0,
	"footstep": -14.0,
	"rock_break": -2.0,
	"rail_place": -14.0,
	"rail_remove": -12.0,
	"switch": -10.0,
	"charge": -18.0,
	"cart_roll": -6.0,
}

## 同一個音效兩次播放之間至少要隔多久（秒）。連續彎道會很快地重複觸發，不限制會疊成一片
const MIN_INTERVAL := {
	"cart_turn": 0.3,
}

const BGM_FILE := "bgm_mine_loop.ogg"
const AMBIENCE_FILE := "amb_cave_drips_loop.ogg"
const BGM_VOLUME_DB := -8.0
const AMBIENCE_VOLUME_DB := -12.0

var _sfx_streams := {}        # 名稱 → Array[AudioStream]
var _sfx_last_index := {}     # 名稱 → 上次播的是第幾個
var _sfx_players: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _sfx_last_played_at := {} # 名稱 → 上次播放的時間（秒）

var _held_players := {}       # 名稱 → AudioStreamPlayer
var _held_counts := {}        # 名稱 → 目前有幾個使用者（例如同時在滑行的礦車數）
var _held_tweens := {}        # 名稱 → 淡出用的 Tween

var _bgm_player: AudioStreamPlayer
var _ambience_player: AudioStreamPlayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus(MUSIC_BUS)
	_ensure_bus(SFX_BUS)
	_ensure_lowpass(SFX_BUS, SFX_LOWPASS_HZ)
	_load_sfx()
	_load_held()
	_bgm_player = _make_music_player(BGM_FILE, BGM_VOLUME_DB)
	_ambience_player = _make_music_player(AMBIENCE_FILE, AMBIENCE_VOLUME_DB)

## 播放一次性音效。delay 大於 0 時延後播放（例如過關音效接在寶石音效後面）
func play_sfx(sfx_name: String, delay := 0.0) -> void:
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(play_sfx.bind(sfx_name))
		return
	var streams: Array = _sfx_streams.get(sfx_name, [])
	if streams.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_sfx_last_played_at.get(sfx_name, -1000.0)) < float(MIN_INTERVAL.get(sfx_name, 0.0)):
		return
	_sfx_last_played_at[sfx_name] = now
	var index := 0
	if streams.size() > 1:
		index = (int(_sfx_last_index.get(sfx_name, -1)) + 1) % streams.size()
	_sfx_last_index[sfx_name] = index

	var player := _sfx_players[_next_voice]
	_next_voice = (_next_voice + 1) % _sfx_players.size()
	player.stream = streams[index]
	player.volume_db = VOLUME_DB.get(sfx_name, 0.0)
	player.play()

## 開始持續音效。可以重複呼叫，每呼叫一次就要對應一次 stop_held()
func start_held(held_name: String) -> void:
	var player: AudioStreamPlayer = _held_players.get(held_name)
	if player == null:
		return
	_held_counts[held_name] = int(_held_counts.get(held_name, 0)) + 1
	_kill_held_tween(held_name)
	player.volume_db = VOLUME_DB.get(held_name, 0.0)
	if not player.playing or _held_counts[held_name] == 1:
		player.play()

## 結束持續音效；所有使用者都結束後才會真的淡出停止
func stop_held(held_name: String) -> void:
	var player: AudioStreamPlayer = _held_players.get(held_name)
	if player == null:
		return
	var count := maxi(int(_held_counts.get(held_name, 0)) - 1, 0)
	_held_counts[held_name] = count
	if count > 0 or not player.playing:
		return
	_kill_held_tween(held_name)
	var tween := create_tween()
	tween.tween_property(player, "volume_db", SILENT_DB, HELD_FADE_TIME)
	tween.tween_callback(player.stop)
	_held_tweens[held_name] = tween

## 立刻停止全部持續音效。重新載入場景前呼叫，避免滑行到一半的礦車被移除後聲音停不下來
func stop_all_held() -> void:
	for held_name in _held_players:
		_kill_held_tween(held_name)
		_held_counts[held_name] = 0
		_held_players[held_name].stop()

func is_held_playing(held_name: String) -> bool:
	var player: AudioStreamPlayer = _held_players.get(held_name)
	return player != null and player.playing and int(_held_counts.get(held_name, 0)) > 0

func _kill_held_tween(held_name: String) -> void:
	var tween: Tween = _held_tweens.get(held_name)
	if tween != null and tween.is_valid():
		tween.kill()
	_held_tweens.erase(held_name)

func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)

func _ensure_lowpass(bus_name: String, cutoff_hz: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectLowPassFilter:
			return
	var filter := AudioEffectLowPassFilter.new()
	filter.cutoff_hz = cutoff_hz
	AudioServer.add_bus_effect(bus, filter)

func _load_stream(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		push_warning("找不到音檔：%s（第一次要先用 Godot 編輯器開啟專案完成匯入）" % path)
		return null
	return load(path) as AudioStream

func _load_sfx() -> void:
	for sfx_name in SFX_FILES:
		var files = SFX_FILES[sfx_name]
		if files is String:
			files = [files]
		var streams: Array[AudioStream] = []
		for file in files:
			var stream := _load_stream(SFX_DIR + file)
			if stream != null:
				streams.append(stream)
		_sfx_streams[sfx_name] = streams

	for i in SFX_VOICES:
		var player := AudioStreamPlayer.new()
		player.bus = SFX_BUS
		add_child(player)
		_sfx_players.append(player)

func _load_held() -> void:
	for held_name in HELD_FILES:
		var config: Dictionary = HELD_FILES[held_name]
		var stream := _load_stream(SFX_DIR + config["file"])
		if stream == null:
			continue
		if config["loop"] and stream is AudioStreamWAV:
			# 複製一份再設定循環，不去改匯入的資源
			var wav := stream.duplicate() as AudioStreamWAV
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = int(wav.get_length() * wav.mix_rate)
			stream = wav
		var player := AudioStreamPlayer.new()
		player.name = "Held_" + held_name
		player.bus = SFX_BUS
		player.stream = stream
		# 這個節點暫停時照常運作；持續音效要跟著遊戲暫停，不然開著選單時礦車的滑行聲會一直響
		player.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(player)
		_held_players[held_name] = player

func _make_music_player(file: String, volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = MUSIC_BUS
	player.volume_db = volume_db
	add_child(player)
	var stream := _load_stream(MUSIC_DIR + file)
	if stream == null:
		return player
	if stream is AudioStreamOggVorbis:
		# 在程式裡開啟循環，不依賴匯入設定
		stream.loop = true
	player.stream = stream
	player.play()
	return player
