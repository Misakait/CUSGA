"""为有实体的景物描出落地轮廓。坐标以原图底边中点为原点，单位为像素。"""


def beveled(left, top, right, bottom):
    """俯视接地面切掉四角，让角色沿斜面顺滑地绕过石块或树根。"""
    dx = max(2, round((right - left) * .20))
    dy = max(2, round((bottom - top) * .28))
    return [(left + dx, top), (right - dx, top), (right, top + dy),
            (right, bottom - dy), (right - dx, bottom), (left + dx, bottom),
            (left, bottom - dy), (left, top + dy)]


# 只按树干、石脚和设备底座描边。枝叶、屋檐和投影都在可穿行的上方。
BOUNDS = {
    'young_tree': (-8, -16, 5, -7), 'birch_tree': (-3, -16, 6, -7),
    'spruce_tree': (-7, -18, 8, -5), 'willow_tree': (-4, -20, 11, -9),
    'flowering_tree': (-10, -18, 3, -7),
    'hollow_stump': (-16, -20, 17, -5), 'moss_rock': (-18, -16, 19, -5),
    'spirit_stone': (-16, -22, 16, -6), 'market_stall': (-42, -24, 42, -8),
    'sandstone_stack': (-28, -23, 27, -7), 'reef_pillar': (-26, -24, 28, -8),
    'basalt_stack': (-28, -23, 29, -13), 'iron_pillar': (-27, -22, 27, -6),
    'broken_column': (-27, -23, 26, -6), 'waterfall_stone': (-27, -22, 28, -5),
    'quartz_cluster': (-22, -21, 23, -10), 'cave_stalagmites': (-24, -20, 26, -6),
    'ice_spires': (-21, -21, 21, -10), 'obsidian_spires': (-25, -21, 22, -9),
    'ember_crystal': (-21, -21, 22, -11), 'silver_crystal': (-20, -21, 20, -11),
    'magnet_spires': (-23, -22, 18, -11), 'fossil_slab': (-24, -24, 24, -7),
    'flint_boulder': (-25, -23, 25, -6), 'iron_seam': (-25, -23, 25, -6),
    'coal_outcrop': (-25, -23, 25, -6), 'ochre_crag': (-25, -23, 25, -6),
    'ice_boulder': (-25, -23, 25, -6), 'fire_ore': (-25, -23, 25, -6),
    'iron_outcrop': (-25, -23, 25, -6), 'copper_boulders': (-25, -23, 25, -6),
    'fan_coral': (-9, -15, 9, -5), 'tube_coral': (-26, -20, 25, -6),
    'pearl_clam': (-20, -15, 22, -5), 'ember_tree': (-12, -22, 6, -12),
    'copper_tree': (-12, -22, 6, -12), 'scale_nest': (-22, -18, 23, -6),
    'sulfur_vent': (-29, -19, 30, -5),
    'wire_coil': (-23, -16, 22, -4), 'furnace': (-24, -23, 26, -6),
    'core_pedestal': (-23, -21, 23, -7), 'rusty_barrel': (-14, -18, 13, -7),
}
FOOTPRINTS = {name: [beveled(*bounds)] for name, bounds in BOUNDS.items()}
# 这几种矿岩共用一张底稿。底脚短于最宽处，给朝下的两个斜角留出侧滑空间。
for name in ('flint_boulder', 'iron_seam', 'coal_outcrop', 'ochre_crag',
             'ice_boulder', 'fire_ore', 'iron_outcrop', 'copper_boulders'):
    FOOTPRINTS[name] = [[(-14,-23), (13,-23), (23,-18), (24,-13),
                         (17,-7), (-14,-7), (-23,-12), (-23,-18)]]
FOOTPRINTS['ancient_tree'] = [[(-12, -32), (9, -33), (15, -23), (23, -15),
                                (14, -17), (7, -14), (4, -5), (-4, -5),
                                (-3, -16), (-10, -20), (-20, -20), (-16, -26)]]
# 竹竿和齿轮之间有显著空隙，用两块窄底座贴合各自的根脚。
FOOTPRINTS['bamboo'] = [beveled(-10, -12, -5, -5), [(5, -12), (8, -12), (8, -7), (5, -7)]]
FOOTPRINTS['gear_heap'] = [beveled(-26, -23, -4, -13), beveled(3, -20, 26, -11)]
# 只圈横卧的木身和落地管段；细枝与管弯内侧仍可从旁经过。
FOOTPRINTS['fallen_log'] = [[(-32, -16), (-25, -19), (26, -20), (33, -17),
                             (34, -13), (29, -7), (19, -6), (-25, -8), (-32, -12)]]
FOOTPRINTS['driftwood'] = [[(-39, -15), (-33, -18), (-20, -21), (-8, -25), (28, -29),
                            (32, -26), (25, -22), (-7, -15), (-21, -10), (-32, -7), (-38, -9)]]
FOOTPRINTS['charred_log'] = [[(-39, -16), (-32, -21), (-6, -26), (18, -29), (29, -28),
                              (30, -25), (20, -21), (30, -15), (30, -13), (20, -17),
                              (3, -18), (-14, -12), (-28, -9), (-36, -10)]]
FOOTPRINTS['broken_pipe'] = [[(-37, -33), (-32, -35), (11, -35), (19, -39), (33, -39),
                              (37, -35), (37, -16), (40, -12), (38, -8), (31, -6),
                              (23, -6), (18, -10), (18, -22), (14, -24), (-33, -24), (-37, -26)]]
for name in ('stone_stall', 'coral_stall', 'forge_stall', 'metal_stall'):
    FOOTPRINTS[name] = [beveled(-38, -26, 38, -11)]
for name in ('stone_arch', 'sea_arch', 'fire_arch', 'steel_arch'):
    FOOTPRINTS[name] = [beveled(-44, -22, -23, -7), beveled(24, -22, 45, -7)]
FOOTPRINTS['root_arch'] = [beveled(-50, -18, -31, -5), beveled(28, -18, 49, -5)]
# 池面在地表，阻挡沿水线围合；采集卡仍可出现在其对应区域的岸边。
for name in ('tidal_pool', 'silverfish_pool', 'lava_basin', 'lava_bubbles', 'hot_spring', 'sinkhole'):
    FOOTPRINTS[name] = [[(-41, -29), (-32, -40), (-16, -42), (-9, -48), (4, -49),
                         (21, -45), (26, -37), (39, -30), (37, -26), (24, -18),
                         (4, -11), (-6, -11), (-25, -15), (-36, -23)]]
FOOTPRINTS['forest_pool'] = [[(-37, -31), (-29, -39), (-15, -46), (3, -48), (21, -43),
                              (34, -34), (35, -23), (25, -13), (8, -9), (-11, -9),
                              (-27, -16), (-35, -24)]]


def scene_nodes(name):
    shapes = FOOTPRINTS.get(name, [])
    if not shapes:
        return []
    lines = ['', '[node name="Footprint" type="StaticBody2D" parent="."]',
             'collision_layer = 32', 'collision_mask = 16']
    for index, polygon in enumerate(shapes):
        flat = ', '.join(str(v) for point in polygon for v in point)
        lines += ['', f'[node name="Base{index + 1}" type="CollisionPolygon2D" parent="Footprint"]',
                  f'polygon = PackedVector2Array({flat})']
    return lines
