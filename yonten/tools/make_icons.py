"""App icons from Yonten's avatar (Phase 10 PWA, Phase 11 store icons).

Writes web/icons/*.png, web/favicon.png and assets/icon/app-icon.png (the
1024 px source for the iOS/Android launcher icons). Sky-blue background,
no gradients or shadows (spec §4).

Usage (from yonten/): tools/.venv/bin/python -I tools/make_icons.py
"""

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
AVATAR = ROOT / "assets" / "raw" / "Yonten-App-Images" / "1-yonten-poses" / "yonten-avatar.png"
SKY = (0x2A, 0xB0, 0xEE, 255)


def icon(size: int, fill: float) -> Image.Image:
    """Avatar centred on sky blue; `fill` is the avatar's share of the side.
    Maskable icons keep it inside the 80% safe circle."""
    src = Image.open(AVATAR).convert("RGBA")
    src = src.crop(src.getchannel("A").getbbox())
    side = round(size * fill)
    src.thumbnail((side, side), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), SKY)
    out.alpha_composite(src, ((size - src.width) // 2, (size - src.height) // 2 + round(size * 0.02)))
    return out


def main() -> None:
    web = ROOT / "web"
    (web / "icons").mkdir(exist_ok=True)
    for size in (192, 512):
        icon(size, 0.80).save(web / "icons" / f"Icon-{size}.png", optimize=True)
        icon(size, 0.62).save(web / "icons" / f"Icon-maskable-{size}.png", optimize=True)
    icon(64, 0.86).save(web / "favicon.png", optimize=True)
    out = ROOT / "assets" / "icon"
    out.mkdir(parents=True, exist_ok=True)
    # Launcher source: full-bleed sky square; iOS masks the corners itself.
    icon(1024, 0.74).convert("RGB").save(out / "app-icon.png", optimize=True)
    print("icons written")


if __name__ == "__main__":
    main()
