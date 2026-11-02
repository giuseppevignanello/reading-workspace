"""Regenerate browser icons from this project's master; requires Pillow."""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
master = Image.open(ROOT / "branding/app-icon.png").convert("RGB")
public = ROOT / "public"
for filename, size in {"favicon.png": 64, "apple-touch-icon.png": 180,
                       "logo.png": 256}.items():
    master.resize((size, size), Image.Resampling.LANCZOS).save(public / filename)
master.save(public / "favicon.ico", sizes=[(16, 16), (32, 32), (48, 48)])
