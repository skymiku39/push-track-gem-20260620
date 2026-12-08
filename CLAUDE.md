# push-track-gem-20260620

Godot 4.6 製作的 GameJam 小遊戲：推礦車沿鐵軌滑行、收集寶石。玩法與規則見 [docs/game-design.md](docs/game-design.md)。

## 指令

- Godot 4.6.2（mono 版）在 `D:\MyProgramFiles\godot\Godot_v4.6.2-stable_mono_win64\`，沒有加進 PATH。命令列用同資料夾的 `_console.exe`，才看得到輸出。
- 載入主場景跑一個 frame 後結束（確認腳本能解析、場景能載入，有錯會印出 `SCRIPT ERROR`）：`& "D:\MyProgramFiles\godot\Godot_v4.6.2-stable_mono_win64\Godot_v4.6.2-stable_mono_win64_console.exe" --headless --path "X:\push-track-gem-20260620" --quit`
- 要測遊戲邏輯，可以寫一個 `extends SceneTree` 的腳本，載入 `node_2d.tscn` 後直接呼叫礦車的方法，再用 `--headless --path <專案> --script <腳本>` 執行。腳本放在專案外面，不要提交。
- 主場景是 `Assets/Scenes/node_2d.tscn`。沒有自動化測試，也沒有 CI。

## 結構

- `Assets/Script/player.gd`：玩家狀態機（IDLE／MOVE／CHARGE／PUSH）、蓄力，以及尋找相鄰的礦車。
- `Assets/Script/player_visual.gd`：玩家四向動畫，由 `player.gd` 驅動。
- `Assets/Scenes/Minecart.gd`：礦車的推動與沿鐵軌滑行。腳本放在 Scenes 資料夾，不在 Script。
- `Assets/Script/TrackTileMap.gd`：早期的鐵軌路徑寫法，目前沒有任何場景使用。
- `docs/`：遊戲設計文件。

## 協作與 Git

- 這個資料夾在 NAS 上（`\\192.168.1.103\雷歐的個人遊戲工作室`），leo 也直接在同一個資料夾工作。開始改之前先 `git status`，確認沒有對方還沒提交的修改。
- 本機已把這個 NAS 路徑加進全域的 `safe.directory`。
- remote：
  - `origin`：`skymiku39/push-track-gem-20260620`（公開，主要的 repo；leo 有 write 權限，可以直接推）。
  - `upstream`：`ChENCHONG-YU/push-track-gem-20260620`（leo 原本的 repo）。

## 注意事項

- 三個 TileMapLayer（`floor`、`rail`、`rail_textrue`）都放在 `(813, 455)`，並放大 3 倍。TileSet 的格子是預設的 16 px，所以畫面上一格是 48 px。礦車由 `_cell_size()` 從 TileSet 算出格子大小；`player.gd` 的 `PUSH_GRID_SIZE` 是寫死的 48，改縮放時要一起改。
- 世界座標和格子座標互換時，用 `Minecart.gd` 的 `_world_to_cell()`／`_cell_to_world()`，不要直接呼叫 `local_to_map()`／`map_to_local()`，因為那兩個用的是圖層的本地座標。
- 鐵軌連通資料放在 TileSet 的自訂資料層「軌道方向」（`Array[Vector2]`，記錄兩個開口方向）。Godot 的 y 軸往下為正：`Vector2(0, -1)` 是上，`Vector2(0, 1)` 是下。新增鐵軌圖塊時，對照圖案確認開口方向。
- 碰撞層：玩家在第 1 層，礦車在第 2 層。礦車判斷前方能不能走時，別台礦車用所在格子比對，其他障礙用點探測（遮罩涵蓋兩層）；要做會擋礦車的東西，用實體（PhysicsBody2D）或加進 `walls` 群組，不擋路的（例如寶石）用 Area2D。
- 礦車目前使用的鐵軌層是 `rail_textrue`（名稱拼錯，但場景和程式碼都用這個名字，改名要兩邊一起改）；`rail` 層是隱藏的舊資料。
- `.godot/` 是編輯器的快取，已經被 ignore，不要提交。
