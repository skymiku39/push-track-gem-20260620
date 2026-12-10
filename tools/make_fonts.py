# /// script
# requires-python = ">=3.10"
# dependencies = ["fonttools>=4.50"]
# ///
"""產生 Fusion Pixel 與 Noto Sans TC 的子集字型（只保留遊戲用到的字）。

遊戲裡新增或修改中文字之後執行：uv run tools/make_fonts.py
原始字型會下載到 tools/.font_cache/（已被 ignore），輸出到 Assets/Fonts/。
還沒重新產生之前，缺的字會由完整的俐方體 11 號補上，不會變成方框。
"""
import io
import re
import sys
import urllib.request
import zipfile
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parent.parent
CACHE = ROOT / "tools" / ".font_cache"
OUT = ROOT / "Assets" / "Fonts"

FUSION_VERSION = "2026.11.10"
FUSION_ZIP = (
    "https://github.com/TakWolf/fusion-pixel-font/releases/download/"
    f"{FUSION_VERSION}/fusion-pixel-font-12px-proportional-ttf-v{FUSION_VERSION}.zip"
)
FUSION_MEMBER = "fusion-pixel-12px-proportional-zh_tw.ttf"
NOTO_URL = "https://raw.githubusercontent.com/google/fonts/main/ofl/notosanstc/NotoSansTC%5Bwght%5D.ttf"

# 除了程式與場景裡出現的字，另外保留的字：ASCII、常用全形標點與符號
EXTRA = (
    "".join(chr(c) for c in range(0x20, 0x7F))
    + "，。、；：？！「」『』（）《》〈〉…—～・·　"
    + "↑↓←→★☆◆◇●○■□▲▼◀▶✓✗×÷＋－＝％＃＠＆＊／"
    + "０１２３４５６７８９"
)


def download(url: str, dest: Path) -> Path:
    if not dest.exists():
        print(f"下載 {url}")
        dest.parent.mkdir(parents=True, exist_ok=True)
        with urllib.request.urlopen(url) as resp:
            dest.write_bytes(resp.read())
    return dest


def used_text() -> str:
    chars = set(EXTRA)
    for pattern in ("*.gd", "*.tscn", "*.tres"):
        for path in (ROOT / "Assets").rglob(pattern):
            chars.update(path.read_text(encoding="utf-8"))
    return "".join(sorted(c for c in chars if c.isprintable() or c == "　"))


def write_subset(font: TTFont, text: str, dest: Path) -> None:
    options = subset.Options()
    options.layout_features = ["*"]
    options.name_IDs = ["*"]
    options.notdef_outline = True
    subsetter = subset.Subsetter(options)
    subsetter.populate(text=text)
    subsetter.subset(font)
    font.save(dest)
    print(f"{dest.relative_to(ROOT)}：{dest.stat().st_size // 1024} KB")


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    text = used_text()
    print(f"保留 {len(text)} 個字元")

    zip_path = download(FUSION_ZIP, CACHE / f"fusion-{FUSION_VERSION}.zip")
    with zipfile.ZipFile(zip_path) as archive:
        fusion = TTFont(io.BytesIO(archive.read(FUSION_MEMBER)))
    write_subset(fusion, text, OUT / "FusionPixel12-zh_tw-subset.ttf")

    noto = TTFont(download(NOTO_URL, CACHE / "NotoSansTC-wght.ttf"))
    noto = instancer.instantiateVariableFont(noto, {"wght": 500})
    write_subset(noto, text, OUT / "NotoSansTC-Medium-subset.ttf")
    return 0


if __name__ == "__main__":
    sys.exit(main())
