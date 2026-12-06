# push-track-gem-20260620

Godot 4.6 製作的 GameJam 小遊戲：推礦車沿鐵軌滑行、收集寶石。玩法與規則見 [docs/game-design.md](docs/game-design.md)。

## 指令

- 這台電腦沒有安裝 Godot 的命令列版本，執行與匯出都在 Godot 編輯器裡進行。主場景是 `Assets/Scenes/node_2d.tscn`。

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

- 三個 TileMapLayer（`floor`、`rail`、`rail_textrue`）都放在 `(813, 455)`，並放大 3 倍。TileSet 的格子是預設的 16 px，畫面上一格是 48 px。程式碼裡寫的 `TILE_SIZE`／`PUSH_GRID_SIZE = 64` 和實際格子大小不符。
- 世界座標要先用 `tile_map.to_local()` 換算才能傳給 `local_to_map()`；`map_to_local()` 的結果也要經過 `to_global()` 才是世界座標。
- 鐵軌連通資料放在 TileSet 的自訂資料層「軌道方向」（`Array[Vector2]`，記錄兩個開口），但 `Minecart.gd` 讀的是 `connections`，兩者要一致。
- 礦車目前使用的鐵軌層是 `rail_textrue`（名稱拼錯，但場景和程式碼都用這個名字，改名要兩邊一起改）；`rail` 層是隱藏的舊資料。
- `.godot/` 是編輯器的快取，已經被 ignore，不要提交。
