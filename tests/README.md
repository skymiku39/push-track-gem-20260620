# 自動化測試

`run_tests.gd` 是一支不需要外掛的測試腳本（`extends SceneTree`）：載入真正的主場景，用模擬的鍵盤輸入實際玩——方向鍵走路、按住空白鍵蓄滿再放開、Z／X／C 放鐵軌、R 重來。PR 和 main 的更新會由 `.github/workflows/ci.yml` 自動執行。

## 怎麼跑

Windows（Godot 的位置見 [CLAUDE.md](../CLAUDE.md)）：

```powershell
& "D:\MyProgramFiles\godot\Godot_v4.6.2-stable_mono_win64\Godot_v4.6.2-stable_mono_win64_console.exe" --headless --fixed-fps 60 --path "X:\push-track-gem-20260620" --script res://tests/run_tests.gd
```

其他平台：

```sh
godot --headless --fixed-fps 60 --path <專案> --script res://tests/run_tests.gd
```

- 每一項印一行 `PASS` 或 `FAIL`（失敗時底下列出原因），最後是總結。全部通過時結束代碼是 0，否則是 1。
- `--fixed-fps 60` 讓遊戲不等實際時間，全部大約 3 秒跑完。沒加也能跑，腳本會自己改用 8 倍速，大約 20 秒。
- 剛 clone 下來、還沒用編輯器開過專案時，先執行一次 `--headless --path <專案> --import`（副作用見 CLAUDE.md）。
- 結束時的 `ObjectDB instances leaked`、`resources still in use at exit` 是用 `--script` 執行時都會有的訊息，不是測試失敗。
- 進度存檔用的是 `user://test_progress.cfg`，不會動到玩家的存檔。
- 執行途中引擎印出的錯誤（`SCRIPT ERROR`、`push_error()`）也算失敗。某一項卡住超過 9000 個 frame 或 90 秒會直接中斷。

## 測了什麼

- **關卡資料格式**：`levels.gd` 每一關的兩張地圖一樣大、符號都認得、玩家／礦車／終點／寶石的數量合理、有 `par`，而且 `solutions.gd` 每一關都有解法、推動次數等於 `par`。
- **機關**：用 `level.gd` 的 `override_level` 載入小地圖（寫在 `run_tests.gd` 開頭的 `MAP_*`），測直線滑到底、彎道、石頭、閘門與開關、寶石、滑行中不能推、放／拆鐵軌、R 重來。
- **進度**：過關會解鎖下一關並把最佳星數寫進存檔。
- **每一關的參考解法**：照 `solutions.gd` 把 12 關各玩一次，要過關、推動次數等於 `par`、拿到 3 顆星。

## 改了關卡之後

新增或修改 `levels.gd` 的關卡後，`solutions.gd` 也要跟著改，兩邊的順序和數量要一樣（少了會被「關卡資料格式」抓到）。每一步是一個陣列，座標是關卡資料的（欄, 列），從 0 算：

```gdscript
["push", 1, "R"]        # 推 1 號礦車（C；2 是 D），方向 L／R／U／D
["place", 3, 1, "-"]    # 在 (3, 1) 放零件，符號和 tiles 一樣：- | r 7 L J
["remove", 3, 1]        # 拆掉自己放在 (3, 1) 的零件
```

玩家站的位置不用寫：推的時候會走到礦車後面那一格，放和拆的時候走到旁邊最近的一格。走不到就是失敗，所以解法一定是玩家實際做得到的。解法的推動次數要等於這一關的 `par`；找到更少次數的解法時，`par`、`docs/game-design.md` 第 6 節的表格和這裡一起改。

## 新增測試

在 `run_tests.gd` 加一個 `_test_xxx()`，並在 `_run()` 裡用 `await _test("名稱", _test_xxx)` 登記。常用的輔助函式：

- `_load_level(編號, 地圖)`：載入主場景；第二個參數給一份關卡資料就是測試用的小地圖。
- `_push(礦車編號, 方向)`、`_place(格子, 符號)`、`_remove(格子)`：用鍵盤輸入操作，回傳有沒有成功。
- `_check(條件, 訊息)`、`_equal(實際, 預期, 名稱)`：斷言。失敗後同一項測試剩下的等待都會直接跳過。
- 等待一律用 `_wait(frame 數)`、`_wait_until(條件, 最多幾個 frame, 說明)`，不要直接 `await` 可能不會發出的訊號。

遊戲的腳本要在執行時用 `load()` 取得（`LevelScript`、`LevelData`、`Progress`），不能在測試腳本開頭 `preload`：它們用到 autoload，測試腳本編譯時 autoload 還沒建立。
