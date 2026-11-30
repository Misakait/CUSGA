"""沿用已认可的圆角外框，仅加高名称和状态分区，为游戏内大字留出空间。"""
from pathlib import Path
from PIL import Image, ImageDraw


def build_frame():
    """生成124×170透明模板，保留绿色原稿供运行时独立换色。"""
    image = Image.new("RGBA", (124, 170))
    draw = ImageDraw.Draw(image)
    main, dark, outer = "#65ce25", "#478c1e", "#3f6320"
    draw.rounded_rectangle((2, 3, 123, 169), radius=10, fill="#3b5721")
    draw.rounded_rectangle((0, 0, 121, 167), radius=10, fill=outer)
    draw.rounded_rectangle((2, 2, 119, 165), radius=8, fill=dark)
    draw.rounded_rectangle((3, 3, 118, 163), radius=7, fill=main)
    draw.line(((10, 3), (110, 3)), fill="#adf57b")
    draw.line(((10, 164), (111, 164)), fill=dark)
    draw.rounded_rectangle((6, 6, 115, 62), radius=4, fill=dark)
    draw.rounded_rectangle((7, 6, 114, 60), radius=3, fill=main)
    draw.rounded_rectangle((6, 64, 115, 130), radius=5, fill=dark)
    draw.rounded_rectangle((7, 65, 114, 128), radius=4, fill="#a3e76f")
    draw.rounded_rectangle((8, 66, 113, 127), radius=3, fill="#e7f9b4")
    draw.rounded_rectangle((6, 132, 115, 162), radius=4, fill=dark)
    draw.rounded_rectangle((7, 133, 114, 160), radius=3, fill="#62c823")
    return image


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[2]
    destination = root / "res/content/resource_cards/resource_frame.png"
    build_frame().save(destination)
    print(destination)
