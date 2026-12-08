# 遊戲設計文件

GameJam 小遊戲（2026-06-20 開始）。用 Godot 4.6 製作的 2D 俯視角解謎遊戲。

> 標記說明：✅ 已實作　🚧 實作中或有已知問題　❓ 尚未決定，需要討論
>
> 待辦與討論都在 [GitHub Issues](https://github.com/skymiku39/push-track-gem-20260620/issues)；設計問題用 `design` 標籤。

## 1. 核心概念

玩家在礦坑裡推礦車。推上鐵軌的礦車會沿著軌道一路滑到底，途中會自動轉彎。利用推動的方向與軌道的走向，讓礦車收集寶石。

- **一句話**：推一下，礦車就沿著鐵軌滑到底。
- **核心樂趣**：在腦中預測礦車的路線，用最少的推動次數完成目標。
- ❓ 礦車和寶石的關係：要礦車「經過」寶石來收集，還是把礦車「送到」終點？（[#10](https://github.com/skymiku39/push-track-gem-20260620/issues/10)）

## 2. 操作

| 輸入 | 動作 | 狀態 |
|---|---|---|
| 方向鍵 | 自由移動（不鎖格子），速度 150 px/s | ✅ |
| 按住空白鍵 | 開始蓄力，玩家停住；這時方向鍵只改變瞄準方向 | ✅ |
| 放開空白鍵 | 朝瞄準方向推動前方相鄰的礦車 | ✅ |

### 蓄力規則 ✅

- 按住不到 0.05 秒：不推。
- 0.05～0.6 秒：推動距離依按住的時間線性增加，最多一格。
- 0.6 秒以上：推一整格。
- 這個距離只影響「普通推動」。礦車沿鐵軌滑行時，不論蓄力多久都會滑到底。
- ❓ 既然鐵軌上一律滑到底，蓄力要不要改成別的用途（例如決定滑行速度、推不推得動重的礦車），還是只保留在不在軌道上時的微調？（[#11](https://github.com/skymiku39/push-track-gem-20260620/issues/11)）

### 推動判定 ✅

- 礦車要在玩家前方 1.25 格以內，而且大致位在瞄準方向上（夾角約 56° 以內）。
- 推動動畫播放期間玩家不能移動。

## 3. 礦車

| 情況 | 行為 | 狀態 |
|---|---|---|
| 腳下或前方一格有鐵軌 | 沿軌道滑到底，每格 0.15 秒，遇到彎道自動轉向 | ✅（[PR #17](https://github.com/skymiku39/push-track-gem-20260620/pull/17)） |
| 都沒有鐵軌 | 像推箱子一樣，依蓄力距離最多推一格 | ✅ |
| 有鐵軌但這個方向走不通（側推、推出軌道末端、從側面撞上軌道） | 當成普通推動，最多推一格；礦車可以離開鐵軌，也可以再推回去 | ✅（[PR #18](https://github.com/skymiku39/push-track-gem-20260620/pull/18)） |
| 滑行或推動中 | 不能再被推 | ✅ |
| 關卡開始時 | 自動對齊所在格子的中心（`snap_to_cell_on_ready`） | ✅（[PR #18](https://github.com/skymiku39/push-track-gem-20260620/pull/18)） |

### 停下的條件

1. 前方一格有其他礦車、牆（`walls` 群組）、任何實體（PhysicsBody2D），或有碰撞的 TileMapLayer。推車的玩家不算；沒加進 `walls` 群組的 Area2D（例如寶石）也不擋路。
2. 前方一格沒有鐵軌。
3. 前方鐵軌的開口沒對準（例如從側面撞上橫向直軌）。
4. 在環狀軌道上繞完一圈，回到出發的格子。

### 多台礦車與脫軌

[PR #18](https://github.com/skymiku39/push-track-gem-20260620/pull/18) 先採用最簡單的規則，要改可以在 [#12](https://github.com/skymiku39/push-track-gem-20260620/issues/12) 討論：

- 礦車撞到別台礦車會停在它的前一格，不會推動對方，也不算失敗。
- 礦車可以被推離鐵軌，推離後還能推回去。
- ❓ 這樣會不會讓謎題太容易解（隨時可以把礦車搬下軌道）？要不要限制只有特定圖塊能上下軌道？

## 4. 鐵軌

每個鐵軌圖塊在 TileSet 的自訂資料層「軌道方向」記錄兩個開口方向（`Array[Vector2]`）。礦車從其中一個開口進入，從另一個開口離開。

| 種類 | 開口 | 圖塊（atlas 座標） |
|---|---|---|
| 橫向直軌 | 左、右 | `9:16`、`9:18` |
| 縱向直軌 | 上、下 | `8:17`、`10:17` |
| 彎道（左上角） | 右、下 | `8:16` |
| 彎道（右上角） | 左、下 | `10:16` |
| 彎道（左下角） | 右、上 | `8:18` |
| 彎道（右下角） | 左、上 | `10:18` |

這 8 個圖塊在圖集裡排成一組 3×3 的環形軌道，中間的 `9:17` 是空的。彎道的方向資料原本上下顛倒，已在 [PR #17](https://github.com/skymiku39/push-track-gem-20260620/pull/17) 修正（[#5](https://github.com/skymiku39/push-track-gem-20260620/issues/5)）。

- ❓ 要不要做岔路（三向或十字），和切換岔路的開關？
- ❓ 有沒有軌道終點（擋車器）、會斷掉的軌道之類的特殊圖塊？（[#13](https://github.com/skymiku39/push-track-gem-20260620/issues/13)）

## 5. 寶石與目標

- 目前場景裡有 3 顆寶石（`gem1`～`gem3`），只是 Sprite2D，還沒有收集判定。🚧（[#8](https://github.com/skymiku39/push-track-gem-20260620/issues/8)）
- ❓ 勝利條件：收集全部寶石？礦車抵達終點？限制推動次數？
- ❓ 失敗條件：有沒有？還是只要重來（例如按 R 重置關卡）？
- ❓ 要不要記錄推動次數或星等評分？（勝敗條件都在 [#10](https://github.com/skymiku39/push-track-gem-20260620/issues/10)）

## 6. 關卡

- 目前只有一個測試場景 `Assets/Scenes/node_2d.tscn`。
- 地圖由三個 TileMapLayer 組成：`floor`（地板）、`rail`（隱藏，舊的鐵軌層）、`rail_textrue`（目前使用的鐵軌層）。這三層都放大 3 倍，一格在畫面上是 48 px。
- ❓ 預計做幾關？關卡切換和選關畫面要不要做？
- ❓ 難度的推進：先教直線、再教彎道、再加障礙物與多台礦車？（[#14](https://github.com/skymiku39/push-track-gem-20260620/issues/14)）

## 7. 美術與音效

- 像素風，貼圖過濾設成 Nearest。
- 素材：`00_design_260620-Sheet.png`（場景圖塊）、`00_player-Sheet.png`（玩家）、`MineCar.png`（礦車與寶石）。
- 玩家有四向的待機、走路、蓄力、推動動畫（AnimationPlayer）。✅
- ❓ 音效：推動、滑行、轉彎、撞擊、收集寶石。
- ❓ UI：寶石計數、推動次數、操作提示。（音效與 UI 都在 [#15](https://github.com/skymiku39/push-track-gem-20260620/issues/15)）

## 8. 已知的技術問題

座標換算、格子大小等容易踩的坑，詳見 [CLAUDE.md](../CLAUDE.md) 的「注意事項」。

- 鐵軌滑行跑不起來的四個 bug（[#2](https://github.com/skymiku39/push-track-gem-20260620/issues/2)～[#5](https://github.com/skymiku39/push-track-gem-20260620/issues/5)）已在 [PR #17](https://github.com/skymiku39/push-track-gem-20260620/pull/17) 修正。
- 環狀軌道讓遊戲卡死、偵測不到別台礦車、上了鐵軌就無法側推，以及 [#6](https://github.com/skymiku39/push-track-gem-20260620/issues/6) 除錯輸出，已在 [PR #18](https://github.com/skymiku39/push-track-gem-20260620/pull/18) 修正。
- 還沒處理的：[#7](https://github.com/skymiku39/push-track-gem-20260620/issues/7) 未使用的檔案、[#9](https://github.com/skymiku39/push-track-gem-20260620/issues/9) 在編輯器手動驗證。
