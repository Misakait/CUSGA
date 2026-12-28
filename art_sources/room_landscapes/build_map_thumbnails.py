"""从生产场景烘焙大地图底图。世界坐标原点及边界固定，不按岛形裁切。"""

from functools import lru_cache
import json
from pathlib import Path
import re

from PIL import Image, ImageEnhance, ImageFilter

from build_wood_samples import read_layers
from scenery_layout import PROP_NODE


ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "res/content/scenery"
OUTPUT = ART / "world_map"
DECOR = ROOT / "scenes/map_scenes/decorations"
CELL = (160, 90)
COLUMNS = 10


@lru_cache(maxsize=None)
def bitmap(path):
    with Image.open(path) as source:
        return source.convert("RGBA")


@lru_cache(maxsize=None)
def tile(path, column, row):
    left, top = column * 16, row * 16
    return bitmap(path).crop((left, top, left + 16, top + 16))


@lru_cache(maxsize=None)
def prop_sprite(path, sx, sy):
    # 实际场景的高景物在独立 z 层。按该层和实例顺序叠放，保留生长方向与遮挡。
    name = path.stem
    scene = (DECOR / "props" / (name + ".tscn")).read_text(encoding="utf8")
    root = re.search(r'\[node name="[^"]+" type="Node2D"\]\n([^\[]*)', scene)[1]
    order = re.search(r"^z_index = (-?\d+)", root, re.M)
    source = bitmap(path)
    sprite = source.resize((source.width * abs(sx), source.height * abs(sy)), Image.Resampling.NEAREST)
    if sx < 0:
        sprite = sprite.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    return int(order[1]) if order else 0, sprite


def thumbnail(scene, biome):
    layers = read_layers(scene.read_text(encoding="utf8"))
    ground = ART / biome / f"{biome}_ground_tiles.png"
    edges = ART / biome / f"{biome}_edges_tiles.png"
    obstacle = ROOT / "res/UI/生态图集/火-生态/火-生态-Obstacle.png" if biome == "fire" else edges
    room = Image.new("RGBA", (1280, 720))
    # 开放方向取决于本局的双向连接，缩略图只画各房间固定的地面与岸线。
    for layer, atlas in [
        ("IslandFace", ART / "island_faces.png"),
        ("Ground/WaterBasin", ground),
        ("Ground/TileMapLayer", ground),
        ("Ground/TileMapLayer2", ground),
        ("Boundary/TileMapLayer", edges),
        ("Obstack/TileMapLayer", obstacle),
    ]:
        for x, y, _, column, row, _ in layers.get("MapContainer/" + layer, []):
            room.alpha_composite(tile(atlas, column, row), (x * 16, y * 16))
    props = (DECOR / (scene.stem + "_pixel.tscn")).read_text(encoding="utf8")
    names = {ref: name for name, ref in re.findall(r'/props/(\w+)\.tscn" id="([^"]+)"', props)}
    # 同步烘焙原生地表点缀，缩略图与正式房间共用图集坐标。
    accents = read_layers(props)
    for name in ("./TerrainTone", "./PathMarks"):
        for x, y, _, column, row, _ in accents.get(name, []):
            room.alpha_composite(tile(ground, column, row), (x*16, y*16))
    for x, y, _, column, row, _ in accents.get("./SurfaceDetail", []):
        detail = tile(ground, column, row).resize((32, 32), Image.Resampling.NEAREST)
        room.alpha_composite(detail, (x * 32, y * 32))
    scenery = []
    for node in PROP_NODE.finditer(props):
        x, y, sx, sy = (int(node[key]) for key in ("x", "y", "sx", "sy"))
        order, sprite = prop_sprite(ART / biome / (names[node["ref"]] + ".png"), sx, sy)
        scenery.append((order, sprite, x, y))
    for _, sprite, x, y in sorted(scenery, key=lambda entry: entry[0]):
        room.alpha_composite(sprite, (x - sprite.width // 2, y - sprite.height))
    # 整数面积缩采样让树冠、弯路和晶簇的轮廓在一个像素中仍能读出。
    small = room.resize(CELL, Image.Resampling.BOX)
    color = ImageEnhance.Color(small.convert("RGB")).enhance(1.18)
    color = color.filter(ImageFilter.UnsharpMask(radius=0.9, percent=65, threshold=6))
    color.putalpha(small.getchannel("A"))
    return color


def main():
    maps = json.loads((ROOT / "resources/content/content_manifest.json").read_text(encoding="utf8"))["maps"]
    atlas = Image.new("RGBA", (COLUMNS * CELL[0], ((len(maps) + COLUMNS - 1) // COLUMNS) * CELL[1]))
    index = {}
    for i, data in enumerate(maps):
        scene = ROOT / data["scene"]
        if scene.stem in index:
            raise ValueError(f"重复的房间图集键：{scene.stem}")
        index[scene.stem] = i
        atlas.paste(thumbnail(scene, data["biome"]), ((i % COLUMNS) * CELL[0], (i // COLUMNS) * CELL[1]))
    OUTPUT.mkdir(parents=True, exist_ok=True)
    atlas.save(OUTPUT / "rooms.png", optimize=True)
    (OUTPUT / "rooms.json").write_text(json.dumps(index, indent=2) + "\n", encoding="utf8", newline="\n")


if __name__ == "__main__":
    main()
