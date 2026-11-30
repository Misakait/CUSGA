"""地图资源点的材质颜色与卡框倍率；只控制外观，不改变采集规则。"""

# 颜色对应材料本身，尺寸对应植物丛、矿堆、树木和鱼群的体量。
APPEARANCES = {
    'branch': ('#b89963', 1.20), 'stone': ('#b3b4ae', 1.08),
    'berry': ('#ce77a5', 0.94), 'leaf': ('#8ac26c', 0.90), 'fish': ('#66bfd3', 1.08),
    'wood_fiber': ('#c9bd7a', 0.98), 'wood_resin': ('#dfa54b', 1.16),
    'wood_herb': ('#66c59a', 0.90), 'wood_bamboo': ('#87bf55', 1.24),
    'wood_mushroom': ('#b6a0cd', 0.90), 'wood_honey': ('#efc35b', 1.02),
    'wood_bark': ('#b58b69', 1.22), 'wood_seed': ('#abc867', 0.88),
    'earth_clay': ('#c18c73', 1.04), 'earth_flint': ('#a4a8ae', 1.08),
    'earth_ore': ('#bf8d79', 1.16), 'earth_salt': ('#dfdcd1', 1.02),
    'earth_bone': ('#d8c7a0', 1.14), 'earth_quartz': ('#c4b9e5', 1.10),
    'earth_coal': ('#929aa7', 1.10), 'earth_ochre': ('#c88051', 1.06),
    'water_coral': ('#e99f9c', 1.00), 'water_pearl': ('#e4dce7', 0.96),
    'water_silk': ('#aab6e0', 1.00), 'water_glue': ('#d7c59b', 0.96),
    'water_kelp': ('#64ad92', 1.12), 'water_icejade': ('#8bdcdd', 1.14),
    'water_driftwood': ('#9aaf9d', 1.20), 'water_silverfish': ('#a3d6e3', 1.10),
    'fire_obsidian': ('#a18dbb', 1.18), 'fire_ember': ('#ef965c', 1.04),
    'fire_sulfur': ('#ddd36a', 1.06), 'fire_flower': ('#ed7f78', 0.94),
    'fire_crystal': ('#f2b076', 1.14), 'fire_ash': ('#b3aaa5', 1.00),
    'fire_ore': ('#cb7964', 1.16), 'fire_scale': ('#be8d75', 1.10),
    'gold_iron': ('#adb7c8', 1.18), 'gold_copper': ('#d79569', 1.14),
    'gold_sand': ('#e6c96f', 1.04), 'gold_magnet': ('#939fb9', 1.16),
    'gold_gear': ('#c0a180', 1.10), 'gold_silver': ('#d3dce5', 1.14),
    'gold_wire': ('#ead081', 1.00), 'gold_core': ('#a6c7ed', 1.12),
}


def appearance(key):
    """返回圆角资源卡使用的基础材质色与尺寸倍率；显示端统一提升饱和度与亮度。"""
    color, scale = APPEARANCES[key]
    rgb = [int(color[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    tint = 'Color(' + ', '.join(f'{v:.6f}' for v in rgb) + ', 1)'
    return tint, scale
