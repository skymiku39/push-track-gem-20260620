# 礦坑推推車（push-track-gem-20260620）

Godot 4.6 製作的 GameJam 小遊戲：用有限的零件鋪鐵軌，推礦車沿鐵軌滑行、撞碎石頭，收集寶石並把礦車送到終點。

**線上試玩：https://skymiku39.github.io/push-track-gem-20260620/** （電腦瀏覽器，鍵盤或手把）

## 操作

| 鍵盤 | 手把（Xbox 排列） | 動作 |
|---|---|---|
| 方向鍵 | 左搖桿／十字鍵 | 移動 |
| 按住空白鍵 | 按住 A | 蓄力（方向鍵改變瞄準方向） |
| 放開空白鍵 | 放開 A | 蓄滿了就推動前方的礦車，沒蓄滿就是取消 |
| Z | X | 在面對的格子放置鐵軌零件；面對自己放的零件時拆除 |
| X | Y | 旋轉零件 |
| C | B | 切換直軌／彎道 |
| R | Back | 重新開始關卡 |
| H | LB | 開關提示與操作說明 |
| Esc | Start | 暫停選單 |
| 方向鍵、Enter／空白鍵、Esc | 左搖桿／十字鍵、A、B | 在選單裡選擇、確定、返回 |

測試用：PageDown／PageUp 跳到下一關／上一關；`` ` `` 或 F3 開關除錯面板（用滑鼠操作）。

玩法與規則見 [docs/game-design.md](docs/game-design.md)。

## 在本機執行

用 Godot 4.6.2 開啟 `project.godot`，按 F5。主場景是 `Assets/Scenes/node_2d.tscn`。網頁版由 `.github/workflows/deploy-web.yml` 在 main 更新時自動匯出並部署。

## 測試

```sh
godot --headless --fixed-fps 60 --path . --script res://tests/run_tests.gd
```

用模擬的鍵盤輸入把每一關照參考解法玩到過關，並測試各種機關。PR 與 main 的更新會由 GitHub Actions 自動執行，說明見 [tests/README.md](tests/README.md)。

## 素材與授權

- 字型：俐方體 11 號、Fusion Pixel、Noto Sans TC，皆為 SIL Open Font License 1.1，見 [Assets/Fonts/SOURCES.md](Assets/Fonts/SOURCES.md)。
- 音效：取自 Sonniss GDC Game Audio Bundle 與自行合成；背景音樂由 `tools/make_bgm.py` 產生，見 [Assets/Audio/SOURCES.md](Assets/Audio/SOURCES.md)。
- 引擎：Godot 4.6（MIT）。
