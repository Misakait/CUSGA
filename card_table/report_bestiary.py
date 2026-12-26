"""读取独立怪物数值场景的完整输出，校验并打印可放入策划文档的对照表。"""

import argparse
import math
from pathlib import Path

if __package__:
    from . import build_bestiary as builder
else:
    import build_bestiary as builder

# 前三列体现装备成长，后三列保持不穿装备以隔离换牌的作用。
MODES = ("初入", "混编装备", "本境装备", "开局", "混编", "本境")
# 木境没有上境装备，补充对照从土境开始。
GEAR = ("初入两件", "初入灵术")
# 每个档位按实际怪物数加权，避免头目与普通怪混为一个分母。
RANKS = ("普通", "精英", "首领")


def parse_samples(lines, units, modes=MODES):
    """逐行处理大日志，拒绝不完整、重复、异常或来自不同怪物名单的结果。"""
    # 四元组与 Godot 的组标识一一对应，数值记录来自场景实际战斗过程。
    expected = {(builder.cards.BIOMES[u.biome], u.rank, u.name, mode) for u in units for mode in modes
                if modes != GEAR or u.biome != "木"}
    # 每组分别汇总击败数、玩家行动次数、剩余生命比例之和、出牌数。
    results = {}
    # 只接受一次完整场景运行，不能把多轮残缺记录拼成一张表。
    trials = 0
    for line in lines:
        line = line.strip()
        if line.startswith(("SCRIPT ERROR:", "ERROR:")):
            raise ValueError(f"日志包含错误，先处理后再统计。{line[:100]}")
        if line.startswith("BESTIARY_SAMPLE "):
            # 场景输出每个对手每种配置一行，名称本身不包含空格。
            _, stage, rank, name, mode, wins, turns, life, plays = line.split()
            key = (stage, rank, name, mode)
            if trials or key not in expected or key in results:
                raise ValueError(f"样本重复或与名单不符 {key}")
            results[key] = (int(wins), int(turns), float(life), int(plays))
        elif line.startswith("BESTIARY_BALANCE_RESULT "):
            if trials:
                raise ValueError("请只提供一轮运行的日志")
            # 先校验总场数，再检查所有行的取值。
            totals = dict(part.split("=") for part in line.split()[1:])
            trials = int(totals["trials"])
            if trials < 1 or int(totals["fights"]) != trials * len(expected):
                raise ValueError("总场数与配置数量不匹配")
    if not trials or set(results) != expected:
        raise ValueError(f"日志未跑完或缺少结果，读到 {len(results)} / {len(expected)} 行")
    for key, (wins, turns, life, plays) in results.items():
        if not 0 <= wins <= trials or min(turns, plays) < 0 or not math.isfinite(life) or not 0 <= life <= trials:
            raise ValueError(f"场次、回合或剩余生命无效 {key}")
    return results, trials


def summary(results, trials, modes=MODES):
    """按地图、档位和配装打印击败数、平均出手回合与平均余血。"""
    # 每格保留分母，普通怪和首领可直接比较，不让低血获胜样本消失。
    lines = ["| 地图 | 档位 | " + " | ".join(modes) + " |", "| --- | --- |" + " ---: |" * len(modes)]
    for stage, code in builder.cards.BIOMES.items():
        if modes == GEAR and stage == "木":
            continue
        for rank in RANKS:
            # 同一行中每个模式都使用同一批对手。
            cells = [stage, rank]
            for mode in modes:
                # 只在同档同图内求平均。胜负场全部计算，避免低估代价。
                rows = [r for (b, k, _, m), r in results.items() if (b, k, m) == (code, rank, mode)]
                total = len(rows) * trials
                wins, turns, life, _ = map(sum, zip(*rows))
                cells.append(f"{wins}/{total} · {turns/total:.1f} · {life/total:.1%}")
            lines.append("| " + " | ".join(cells) + " |")
    return "\n".join(lines)


if __name__ == "__main__":
    # 日志路径由调用方指定，仅以文本读取，不修改表格与正式资源。
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path, help="Godot 的标准输出或过滤后的 BESTIARY_ 行")
    parser.add_argument("--gear-check", action="store_true", help="读取跨境装备补充试验")
    args = parser.parse_args()
    selected = GEAR if args.gear_check else MODES
    with args.log.open(encoding="utf-8-sig") as stream:
        print(summary(*parse_samples(stream, builder.read_units(), selected), selected))
