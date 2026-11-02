"""Regenerate native resources from the local master; requires Pillow."""
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
MASTER = Image.open(ROOT / "assets/branding/app-icon.png").convert("RGB")
RES = ROOT / "android/app/src/main/res"

for density, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96,
                      "xxhdpi": 144, "xxxhdpi": 192}.items():
    folder = RES / f"mipmap-{density}"
    folder.mkdir(parents=True, exist_ok=True)
    MASTER.resize((size, size), Image.Resampling.LANCZOS).save(folder / "ic_launcher.png")

# Keep the entire supplied design, including its textured background. The
# foreground square extends beyond the 72dp mask viewport; its smaller book
# fits inside the central safe area. No background-removal approximation.
foreground = Image.new("RGBA", (1080, 1080))
foreground.paste(MASTER.resize((756, 756), Image.Resampling.LANCZOS), (162, 162))
drawable = RES / "drawable-nodpi"
drawable.mkdir(parents=True, exist_ok=True)
foreground.save(drawable / "reading_icon_foreground.png")
adaptive = RES / "mipmap-anydpi-v26"
adaptive.mkdir(parents=True, exist_ok=True)
(adaptive / "ic_launcher.xml").write_text('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/reading_icon_background" />
    <foreground android:drawable="@drawable/reading_icon_foreground" />
</adaptive-icon>
''')
(RES / "values/reading_icon_colors.xml").write_text('''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="reading_icon_background">#F6EBE0</color>
</resources>
''')

catalog = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
for entry in json.loads((catalog / "Contents.json").read_text())["images"]:
    points = float(entry["size"].split("x")[0])
    scale = float(entry["scale"].removesuffix("x"))
    size = round(points * scale)
    MASTER.resize((size, size), Image.Resampling.LANCZOS).save(catalog / entry["filename"])
