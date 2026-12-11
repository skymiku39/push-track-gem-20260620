# 字型來源

三套都是 SIL Open Font License 1.1，可以免費商用、隨遊戲散布，授權全文放在同一個資料夾。

| 檔案 | 字型 | 來源 | 授權 |
|---|---|---|---|
| `Cubic_11.ttf` | 俐方體 11 號（完整版） | https://github.com/ACh-K/Cubic-11 | `OFL-Cubic_11.txt` |
| `FusionPixel12-zh_tw-subset.ttf` | Fusion Pixel 12px 比例寬、zh_tw 字形，v2026.11.10 的子集 | https://github.com/TakWolf/fusion-pixel-font | `OFL-FusionPixel.txt`，以及它引用的字型：`OFL-FusionPixel-ArkPixel.txt`、`OFL-FusionPixel-Galmuri.txt`、`OFL-Cubic_11.txt` |
| `NotoSansTC-Medium-subset.ttf` | Noto Sans TC 可變字型固定在 wght 500 的子集 | https://github.com/google/fonts/tree/main/ofl/notosanstc | `OFL-NotoSansTC.txt` |

兩個子集只含遊戲用到的字，由 `tools/make_fonts.py` 產生（`uv run tools/make_fonts.py`）。遊戲裡新增中文字後重新執行；還沒重新產生之前，缺的字會由俐方體補上。
