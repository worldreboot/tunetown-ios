"""Build-time conversion only: preserve decoded RGBA pixels, dimensions and alpha."""
import hashlib
import json
import sys
from pathlib import Path

try:
    from PIL import Image, __version__ as pillow_version
except ImportError as exc:
    raise SystemExit("Install Pillow for native asset generation: python -m pip install Pillow") from exc

results = {}
for pair in json.load(sys.stdin):
    source, destination = Path(pair["source"]), Path(pair["destination"])
    with Image.open(source) as image:
        rgba = image.convert("RGBA")
        pixels = rgba.tobytes()
        destination.parent.mkdir(parents=True, exist_ok=True)
        # Keep PNG inspection copies in their original top-left row order.
        if pair["convert"]:
            rgba.save(destination, format="PNG", optimize=False, compress_level=9)
        with Image.open(destination) as written:
            if written.size != rgba.size or written.convert("RGBA").tobytes() != pixels:
                raise RuntimeError(f"Texture conversion changed pixels: {source.name}")
        # Metal consumes these exact straight-alpha bytes. This avoids any
        # ImageIO/CoreGraphics premultiply/unpremultiply rounding of faint VFX.
        # Match source WebGL's UNPACK_FLIP_Y_WEBGL=true once, at build time.
        raw_pixels = rgba.transpose(Image.Transpose.FLIP_TOP_BOTTOM).tobytes()
        raw_destination = Path(pair["rawDestination"])
        raw_destination.write_bytes(raw_pixels)
        results[pair["key"]] = {
            "width": rgba.width,
            "height": rgba.height,
            "rgbaSHA256": hashlib.sha256(pixels).hexdigest(),
            "rawSHA256": hashlib.sha256(raw_pixels).hexdigest(),
        }
json.dump({"pillowVersion": pillow_version, "textures": results}, sys.stdout, separators=(",", ":"))
