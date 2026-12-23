# push-track-gem-20260620

Godot 4.6 製作的 GameJam 小遊戲：用有限的零件鋪鐵軌，推礦車沿鐵軌滑行、撞碎石頭、收集寶石。玩法與規則見 [docs/game-design.md](docs/game-design.md)。

## 指令

- Godot 4.6.2（mono 版）在 `D:\MyProgramFiles\godot\Godot_v4.6.2-stable_mono_win64\`，沒有加進 PATH。命令列用同資料夾的 `_console.exe`，才看得到輸出。
- 載入主場景跑一個 frame 後結束（確認腳本能解析、場景能載入，有錯會印出 `SCRIPT ERROR`）：`& "D:\MyProgramFiles\godot\Godot_v4.6.2-stable_mono_win64\Godot_v4.6.2-stable_mono_win64_console.exe" --headless --path "X:\push-track-gem-20260620" --quit`
- 要測遊戲邏輯，可以寫一個 `extends SceneTree` 的腳本，載入 `node_2d.tscn` 後直接呼叫礦車的方法，再用 `--headless --path <專案> --script <腳本>` 執行。臨時的腳本放在專案外面，不要提交；值得留下來的檢查加進 `tests/run_tests.gd`。
- 主場景是 `Assets/Scenes/node_2d.tscn`。
- 自動化測試：`--headless --fixed-fps 60 --path <專案> --script res://tests/run_tests.gd`（約 3 秒，全部通過時結束代碼是 0）。用模擬的鍵盤輸入測各種機關，並照 `tests/solutions.gd` 把每一關玩到過關；PR 與 main 的更新由 `.github/workflows/ci.yml` 自動執行。說明在 `tests/README.md`。改了遊戲邏輯或關卡後要跑一次。
- 驗證功能時用模擬的鍵盤輸入實際操作（`Input.action_press()` 走路與蓄力、`Input.parse_input_event()` 送 Z／X／C／Enter），不要只呼叫內部函式：只呼叫 `get_pushed()` 測不出「站偏一點就推不到」這類操作問題。要單獨測某個機關，把 `level.gd` 的 static 變數 `override_level` 設成一份關卡資料再載入主場景。
- 新增或更換音檔、圖片後要匯入才載得到：用 Godot 編輯器開啟專案，或執行 `--headless --path <專案> --import`。`--import` 同樣會啟動編輯器，有下一條的副作用。
- 不要用 `--headless --editor` 驗證：編輯器會把 `.godot/editor/` 記錄為開啟中的腳本重新存檔，並依本機的編輯器設定把 tab 縮排換成空白，造成整檔的 diff。真的用了，跑完要 `git status` 檢查。
- 測試某一關：腳本裡先設定 `load("res://Assets/Script/level.gd").level_index`（並把 `title_seen` 設成 true 跳過主選單），再載入主場景；`level_cell_to_world()` 把關卡資料的座標換成世界座標。遊戲中按 PageDown／PageUp 可以直接換關。
- 測試腳本要讓 `R` 重新開始能運作時，用 `change_scene_to_file()` 載入主場景（`reload_current_scene()` 需要 `current_scene`）。
- 網頁版：main 有更新時，`.github/workflows/deploy-web.yml` 自動用 `export_presets.cfg` 的「Web」設定（單執行緒，不需要 COOP／COEP）匯出並部署到 GitHub Pages：https://skymiku39.github.io/push-track-gem-20260620/ 。本機匯出要用一般版的編輯器（`D:\MyProgramFiles\godot\Godot_v4.6.2-stable_win64.exe\Godot_v4.6.2-stable_win64_console.exe`），並裝好 4.6.2 的匯出模板：`--headless --path <專案> --export-release "Web" build/web/index.html`。`build/` 已被 ignore。網頁上用 `OS.has_feature("web")` 判斷，例如主選單不顯示「離開遊戲」。

## 結構

- `Assets/Script/player.gd`：玩家狀態機（IDLE／MOVE／CHARGE／PUSH），以及尋找相鄰的礦車。按住空白鍵蓄滿、放開才推，沒蓄滿放開是取消；`require_charge` 關掉會變成按一下就推。真正推動礦車的時機是推的動畫播到撞擊畫格時（`_execute_push()` 由 `player_visual.gd` 回呼）。推礦車、放鐵軌的對象都是「面前那一點」（`reach_point()`）所在的格子。站著不動時輕點別的方向只會原地轉身（`TURN_TIME`）。繪製順序平常交給關卡根節點的 y_sort，蓄力與推的時候由 `_update_draw_order()` 提高一層，畫在礦車上面。
- `Assets/Script/player_visual.gd`：玩家四向動畫，由 `player.gd` 驅動。走路與站立用 AnimationPlayer；蓄力的畫格跟著蓄力進度走（`set_charge_ratio()`），推的畫格與每一格的長度寫在 `PUSH_FRAMES` 與 `_push_frame_time()`（不等長，撞擊那一格會停一下）。
- `Assets/Scenes/Minecart.gd`：礦車的推動與沿鐵軌滑行。腳本放在 Scenes 資料夾，不在 Script。成功推動時發出 `pushed` 訊號。`rails_only`（預設開啟）讓礦車只能沿著鐵軌的開口移動，關掉就是可以推離鐵軌的舊規則。滑行被 `breakable` 群組的東西擋下時，停下後呼叫它的 `ram_hit()`。滑行不是等速：路線由 `_build_path()` 換成直線加彎道的圓弧，`_advance()` 每個 frame 依 `_speed_limit()` 加減速（起步衝出、進彎減速、滑到盡頭自己煞停、撞到東西全速撞上再擠壓回彈），圖案依行進方向在八個方位間切換，途中用 `trail` 訊號發出火花與速度線。停下時發出 `stopped` 訊號；`add_cargo()` 把收到的寶石裝進車斗：寶石用車斗開口做的遮罩裁切，前壁以下看不到，開口的形狀記在 `cargo_opening()`。圖案依所在格子的鐵軌切換：直線用橫向或直向、彎道用斜向，對照在 `sprite_region_for()`；碰撞形狀跟著換成從中心往兩個鐵軌開口伸出的長方形（彎道是 L 形）。
- `Assets/Script/level.gd`：掛在主場景根節點。開始時依 `levels.gd` 建立目前的關卡（地板、鐵軌、起點終點、礦車、寶石、石頭與零件，並把鏡頭與背景圖對準關卡中央；蓋掉場景裡畫的地圖、礦車與寶石；根節點的 `use_level_data` 關掉就用場景原本的內容），計算寶石與推動次數、寶石全部收集且每台礦車都停在自己的終點時過關並依推動次數給星數，介面交給 `game_ui.gd`、特效交給 `fx.gd`，過關選單選「下一關」（`ui_action("next")`）進下一關、`R`（`reset_level`）重新開始，並在看得到的地板外圍產生看不見的牆（`FloorWalls`）。目前的關卡編號放在 static 變數 `level_index`，重新載入場景後仍保留。
- `Assets/Script/game_ui.gd`：全部的介面，由 `level.gd` 建立。HUD、零件列、可用 H 開關的提示與操作說明、主選單、暫停選單、選關、過關與全破畫面。選單用鍵盤、手把或滑鼠（移上去選取、按左鍵確定）操作，畫面上的按鍵說明跟著最後用的裝置切換（`using_pad`、`pad_text()`），開著時會暫停場景樹（這個節點設成暫停時照常運作）。選了會換關的項目時呼叫 `level.ui_action(id)`。
- `Assets/Script/fx.gd`：畫面震動、粒子、頓格。礦車停下時的 `impact` 訊號、石頭、寶石、零件、開關、過關都會接到這裡。
- `Assets/Script/debug_panel.gd`：工程用的除錯模式，由 `level.gd` 建立，網頁版也有。遊戲中按 `` ` ``（數字 1 左邊）或 F3 開關，用滑鼠操作：跳關、重來、立即過關（`level.debug_force_clear()`）、調整玩家速度／蓄滿秒數／是否需要蓄力／礦車每格秒數（`Minecart.gd` 的 static 變數 `push_duration`）、無限零件、顯示格子與碰撞範圍、解鎖全部關卡、全部三星、清除進度。參數和開關存在 static 變數，換關後保留但不寫進存檔；存檔相關的按鈕會寫進存檔。測試腳本送的滑鼠事件進不了 GUI，要測按鈕就直接觸發 `pressed`（或切換 `button_pressed`）。
- `Assets/Script/fonts.gd`：介面字型（俐方體 11 號、Fusion Pixel、Noto Sans TC），選單可切換。換掉預設主題的字型，所以 Label 不要另外指定字型。網頁版沒有系統字型可以借，字型裡沒有的字會變成方框。
- `Assets/Fonts/`：字型與授權，來源記在 `SOURCES.md`。Fusion Pixel 與 Noto 是子集：遊戲裡新增中文字後執行 `uv run tools/make_fonts.py` 重新產生，再匯入。
- `Assets/Script/progress.gd`：進度與設定的存檔（各關最佳星數、解鎖進度、說明與震動的開關、字型），存在 `user://progress.cfg`。測試腳本一開始要呼叫 `reset_for_test("user://test_progress.cfg")`，才不會動到玩家的存檔。
- `Assets/Script/levels.gd`：全部關卡的資料，每一關是地形與物件兩張文字地圖加上零件數量，符號說明在檔案開頭；鐵軌符號與圖集座標的對照（`RAIL_ATLAS`）也在這裡。新增或修改關卡後要確認解得開，並更新 `tests/solutions.gd` 的參考解法。
- `Assets/Script/rail_builder.gd`：放置鐵軌。關卡有零件時由 `level.gd` 建立，處理 `rail_act`／`rail_rotate`／`rail_cycle`（Z／X／C）的輸入、零件數量、預覽與已放零件的標記。目標格子是玩家面對的那一格（`target_cell()`），`act()` 等同按 Z。測試腳本也可以直接呼叫 `place(格子, 種類, 旋轉)`／`remove(格子)`，格子用圖層座標（`level.level_origin` 加上關卡座標）。
- `Assets/Script/gate.gd`、`Assets/Script/rail_switch.gd`：閘門與開關。閘門沒有碰撞形狀，只擋礦車（`Minecart.gd` 算路線時用格子判斷，並把途中壓到的開關算進去）。開關用 Area2D 偵測礦車，但同一台礦車要離開這一格夠遠才算離開（`_pressing`）：礦車換圖案時會換掉碰撞形狀，只看進出訊號會重複切換。
- `Assets/Script/pixel_art.gd`：用文字描述的像素圖，石頭、開關、閘門的圖案都靠它畫（素材圖集裡沒有這些圖）。
- `Assets/Script/breakable_rock.gd`：擋路的石頭（`breakable` 與 `walls` 群組），被滑行中的礦車撞到就碎。圖案用程式畫。
- `Assets/Script/gem.gd`：掛在寶石的 Sprite2D 上。開始時對齊格子，執行時建立只偵測礦車（第 2 層）的 Area2D，礦車經過就收集。新增寶石時把這個腳本掛上去即可。
- `Assets/Script/audio_manager.gd`：autoload「AudioManager」，負責背景音樂、環境音與全部音效。一次性音效用 `play_sfx(名稱)`，持續音效（蓄力、礦車滑行）用 `start_held()`／`stop_held()`。事件與檔名的對照表、音量都在這個檔案開頭。
- `Assets/Audio/`：音檔（`sfx/`、`music/`），來源記在 `Assets/Audio/SOURCES.md`。`tools/make_bgm.py` 是背景音樂的產生腳本，`tools/make_sfx.py` 合成撞碎石頭、放／拆鐵軌、開關四個音效。
- `tests/`：自動化測試（`run_tests.gd`）與每一關的參考解法（`solutions.gd`），不會匯出到網頁版。測試會讀 `level.gd`、`player.gd`、`rail_builder.gd`、`progress.gd` 的一些變數與函式，改名時要一起改。
- `docs/`：遊戲設計文件。

## 協作與 Git

- 這個資料夾在 NAS 上（`\\192.168.1.103\雷歐的個人遊戲工作室`），leo 也直接在同一個資料夾工作。開始改之前先 `git status`，確認沒有對方還沒提交的修改。
- 本機已把這個 NAS 路徑加進全域的 `safe.directory`。
- remote：
  - `origin`：`skymiku39/push-track-gem-20260620`（公開，主要的 repo；leo 有 write 權限，可以直接推）。
  - `upstream`：`ChENCHONG-YU/push-track-gem-20260620`（leo 原本的 repo）。

## 注意事項

- 輸入一律用 `project.godot` 的動作，鍵盤與手把（Xbox 排列）各綁一個：`push_charge`（空白鍵／A）、`rail_act`（Z／X）、`rail_rotate`（X／Y）、`rail_cycle`（C／B）、`reset_level`（R／Back）、`toggle_help`（H／LB）、`pause_menu`（Esc／Start）。Godot 內建的 `ui_accept`、`ui_cancel` 預設沒有手把按鍵，所以在 `project.godot` 覆寫加上 A、B。新增操作時兩種裝置都要綁，並更新 `game_ui.gd` 的按鍵說明。
- 視窗縮放用 `canvas_items`（不是 `viewport`）：介面文字依實際解析度繪製，高解析度螢幕才不會糊。

- 兩個 TileMapLayer（`floor`、`rail_textrue`）都放在 `(813, 455)`，並放大 3 倍。TileSet 的格子是預設的 16 px，所以畫面上一格是 48 px。礦車由 `_cell_size()` 從 TileSet 算出格子大小，玩家的推動距離與判定範圍用礦車的 `get_cell_length()`；`player.gd` 的 `PUSH_GRID_SIZE` 只在礦車沒有提供格子大小時使用。
- 地板的邊界由 `level.gd` 在執行時產生：`floor` 層裡完全透明的圖塊不算地板（目前 `(-6, 0)`、`(1, -3)` 是誤畫的透明格）。要讓某一格可以走，就在 `floor` 層畫上看得到的圖塊。
- 繪製順序：主場景的根節點（Node2D）開啟 `y_sort_enabled`，同一個 `z_index` 的節點依 y 座標排前後。地板與鐵軌 -3；起點終點圖示、寶石、開關 -2；放鐵軌的預覽與角框 -1；玩家、礦車、石頭、閘門這些站著的東西 0，彼此依位置遮擋（玩家蓄力與推的時候提高到 1）；起點終點的文字標示 2，玩家的圖案蓋到時會淡出；特效 3；背景 -4096。常數在 `level.gd` 開頭。新增站著的物件時用 0，貼在地上的用 -2。
- 世界座標和格子座標互換時，用 `Minecart.gd` 的 `_world_to_cell()`／`_cell_to_world()`，不要直接呼叫 `local_to_map()`／`map_to_local()`，因為那兩個用的是圖層的本地座標。
- 鐵軌連通資料放在 TileSet 的自訂資料層「軌道方向」（`Array[Vector2]`，記錄兩個開口方向）。Godot 的 y 軸往下為正：`Vector2(0, -1)` 是上，`Vector2(0, 1)` 是下。新增鐵軌圖塊時，對照圖案確認開口方向。
- 碰撞層：玩家在第 1 層，礦車在第 2 層。礦車判斷前方能不能走時，別台礦車用所在格子比對，其他障礙用點探測（遮罩涵蓋兩層）；要做會擋礦車的東西，用實體（PhysicsBody2D）或加進 `walls` 群組，不擋路的（例如寶石）用 Area2D。
- 礦車目前使用的鐵軌層是 `rail_textrue`（名稱拼錯，但場景和程式碼都用這個名字，改名要兩邊一起改）。
- `.godot/` 是編輯器的快取，已經被 ignore，不要提交。
