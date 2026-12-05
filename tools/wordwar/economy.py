"""字庫戰爭經濟／升星模擬。用法：python3 economy.py [--runs N] [--check]"""
import argparse, json, random
from multiprocessing import Pool
from pathlib import Path

RULES = json.loads((Path(__file__).parent / "rules.json").read_text())

# 答對率隨題目難度遞減；題目難度由費用決定
Q_OF_COST = [0, 0, 1, 2, 2, 3]
ACC_DROP = [0, 0.05, 0.15, 0.25]
WIN_RATE = 0.75  # 戰鬥未模擬，固定勝率只用來算連勝／連敗金幣

# reserve: 想保留的存款；max_level: 最高升到幾級；focus: 只養幾隻（0＝依人口）
STRATEGIES = {
    "全買":   dict(reserve=0,  max_level=1, focus=0, buy_all=True),
    "存利息": dict(reserve=30, max_level=4, focus=0, buy_all=False),
    "早升級": dict(reserve=0,  max_level=6, focus=0, buy_all=False),
    "集中":   dict(reserve=10, max_level=3, focus=2, buy_all=False),
    "均衡":   dict(reserve=10, max_level=4, focus=0, buy_all=False),
}


def interest(gold, r):
    i = r["interest"]
    return min(i["cap"], gold // i["per"] * i["gain"])


def streak_bonus(n, r):
    return max([b for at, b in r["streakBonus"] if n >= at], default=0)


def stars(copies, r):
    return sum(copies >= t for t in r["starCopies"])


def simulate(r, strat, acc, seed, opt=None):
    opt = opt or {}
    rng = random.Random(seed)
    s = STRATEGIES[strat]
    top = r["starCopies"][-1]
    gold = r["startGold"]
    income, bought, right, refreshes = gold, 0, 0, 0
    level, since_up = 1, 0
    undrawn = list(range(r["poolSize"]))
    lv = [c for c, n in enumerate(r["perLevel"]) for _ in range(n)]  # 字 → 費-1
    copies, suspended, last_shelf = {}, set(), set()
    streak, last_win, exhausted = 0, None, False

    def make_shelf():
        nonlocal exhausted
        shelf, used = [], set()
        for slot in range(r["slots"]):
            ups = [w for w, c in copies.items() if c < top and w not in suspended and w not in used]
            new = [w for w in undrawn if w not in used and w not in last_shelf]
            if not new and undrawn:
                new = [w for w in undrawn if w not in used]
            if not undrawn:
                exhausted = True
            force = opt.get("forceUpgrade") and slot == 0
            cost = rng.choices(range(6), weights=r["odds"][level - 1])[0]
            have = {lv[w] for w in ups + new}
            if not have:
                continue
            cost = min(have, key=lambda c: (abs(c - cost), c))
            ups, new = [w for w in ups if lv[w] == cost], [w for w in new if lv[w] == cost]
            if ups and (force or rng.random() < r["upgradeShare"] or not new):
                word, is_new = rng.choice(ups), False
            else:
                word, is_new = rng.choice(new), True
            used.add(word)
            shelf.append((word, is_new, cost))
        if opt.get("removeUnbought"):  # 企劃書原規則：抽到就移出
            for w, is_new, _ in shelf:
                if is_new:
                    undrawn.remove(w)
        return shelf

    shops = len(r["nodes"]) - 1  # 最後一關打完就結算，沒有商店
    for node in range(shops):
        gain = r["nodeGold"] + opt.get("bonusGold", 0) + interest(gold, r)
        if r["nodes"][node] == "battle":
            win = rng.random() < WIN_RATE
            streak = streak + 1 if win == last_win else 1
            last_win = win
            gain += streak_bonus(streak, r)
        gold += gain
        income += gain
        since_up += 1

        final = node == shops - 1
        reserve = 0 if final or node >= shops - 3 else min(s["reserve"], node * 5)
        free = 1 if node + 1 == r["freeRefreshAtShop"] else 0

        while level < s["max_level"] and not final:
            cost = max(0, r["levelCost"][level - 1] - r["levelDiscountPerNode"] * since_up)
            cost = int(cost * opt.get("levelCostFactor", 1))
            if gold - cost < reserve:
                break
            gold -= cost
            level += 1
            since_up = 0

        team = s["focus"] or r["population"][level - 1]
        used_refresh = 0  # 同一關內刷新費遞增，下一關歸零
        for _ in range(12):
            shelf = make_shelf()
            shelf_words = {w for w, n, _ in shelf if n}
            # 升星卡優先（已經養最多的先），再買新角色
            shelf.sort(key=lambda c: (c[1], -copies.get(c[0], 0)))
            for word, is_new, d in shelf:
                card = r["cards"][d]
                if gold - card["price"] < reserve:
                    continue
                if not s["buy_all"]:
                    if is_new and len(copies) >= team and not (s["focus"] == 0 and len(copies) < team):
                        continue
                    if not is_new and s["focus"]:
                        best = sorted((w for w in copies if w not in suspended),
                                      key=lambda w: -copies[w])[:s["focus"]]
                        if word not in best:
                            continue
                gold -= card["price"]
                bought += 1
                if is_new and word in undrawn:
                    undrawn.remove(word)
                if rng.random() < acc - ACC_DROP[Q_OF_COST[d]]:
                    right += 1
                    copies[word] = min(top, copies.get(word, 0) + card["copies"])
                else:
                    gold += card["refund"]
                    suspended.add(word)
            last_shelf = shelf_words
            if free:
                free = 0
                continue
            # 刷新後至少還買得起一張普通卡才刷
            cost = r["refreshCost"] + r.get("refreshStep", 0) * used_refresh
            if gold - reserve < cost + r["cards"][1]["price"]:
                break
            gold -= cost
            used_refresh += 1
            refreshes += 1
        if "snapshots" in opt:  # 戰鬥模擬用：每次商店後的陣容
            opt["snapshots"].append((dict(copies), level))

    star = [stars(c, r) for c in copies.values()]
    return {
        "income": income, "bought": bought, "right": right, "refresh": refreshes,
        "level": level, "left": gold,
        "n1": star.count(1), "n2": star.count(2), "n3": star.count(3), "n4": star.count(4),
        "has3": any(x >= 3 for x in star), "has4": any(x >= 4 for x in star),
        "exhausted": exhausted or not undrawn,
    }


def batch(args):
    rules, strat, acc, runs, opt = args
    total = {}
    for i in range(runs):
        for k, v in simulate(rules, strat, acc, i, opt).items():
            total[k] = total.get(k, 0) + v
    return {k: v / runs for k, v in total.items()}


def table(title, rows, runs, pool):
    """rows: (label, rules, strategy, acc, opt)"""
    res = pool.map(batch, [(ru, st, a, runs, o) for _, ru, st, a, o in rows])
    print(f"\n## {title}")
    print("| 情境 | 收入 | 買題 | 刷新 | 1★ | 2★ | 3★ | 4★ | 有3★+ | 有4★ | 耗盡 |")
    print("|---|" + "---:|" * 10)
    for (label, *_), x in zip(rows, res):
        print(f"| {label} | {x['income']:.0f} | {x['bought']:.1f} | {x['refresh']:.1f} | {x['n1']:.1f} | {x['n2']:.1f} | "
              f"{x['n3']:.2f} | {x['n4']:.2f} | {x['has3']:.0%} | {x['has4']:.0%} | {x['exhausted']:.0%} |")


def check():
    assert [interest(g, RULES) for g in (9, 10, 20, 30, 90)] == [1, 2, 4, 5, 5]
    assert [streak_bonus(n, RULES) for n in (1, 2, 4, 6)] == [0, 1, 2, 3]
    assert [stars(c, RULES) for c in (0, 1, 2, 4, 7)] == [0, 1, 2, 3, 4]
    for seed in range(200):
        for st in STRATEGIES:
            x = simulate(RULES, st, 0.75, seed)
            assert x["left"] >= 0 and x["right"] <= x["bought"], (st, seed, x)
    assert simulate(RULES, "均衡", 0.75, 1) == simulate(RULES, "均衡", 0.75, 1)
    print("check ok")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--runs", type=int, default=10000)
    p.add_argument("--check", action="store_true")
    a = p.parse_args()
    if a.check:
        return check()
    R = RULES
    T = {"1/3/9/27": [1, 3, 9, 27], "1/2/4/8": [1, 2, 4, 8],
         "1/3/6/12": [1, 3, 6, 12]}
    with Pool() as pool:
        for name, t in T.items():
            ru = {**R, "starCopies": t}
            table(f"門檻 {name}", [(f"{st} {int(acc*100)}%", ru, st, acc, {})
                                  for st in STRATEGIES for acc in (0.6, 0.75, 0.9)], a.runs, pool)
        mid = [("均衡", 0.75), ("集中", 0.75)]
        variants = {
            "原值": {}, "1/2/4/8": {"starCopies": [1, 2, 4, 8]}, "1/2/5/14": {"starCopies": [1, 2, 5, 14]},
            "1/3/6/12": {"starCopies": [1, 3, 6, 12]},
            "1/2/4/8＋過關6": {"starCopies": [1, 2, 4, 8], "nodeGold": 6},
            "1/2/4/8＋過關7": {"starCopies": [1, 2, 4, 8], "nodeGold": 7},
            "1/2/4/8＋過關6＋升星65%": {"starCopies": [1, 2, 4, 8], "nodeGold": 6, "upgradeShare": 0.65},
            "1/2/5/10＋過關6": {"starCopies": [1, 2, 5, 10], "nodeGold": 6},
            "1/3/9/27＋過關10": {"nodeGold": 10},
        }
        table("調整比較（75%）", [(f"{v}／{st}", {**R, **ch}, st, acc, {})
                              for v, ch in variants.items() for st, acc in mid], a.runs, pool)
        table("牌庫大小與抽題規則（1/2/4/8）", [
            (f"{n} 字／{st}{'／抽到就移出' if rm else ''}", {**R, "starCopies": T["1/2/4/8"], "poolSize": n}, st, 0.75, {"removeUnbought": rm})
            for n in (60, 80) for st in ("全買", "早升級", "均衡") for rm in (False, True)], a.runs, pool)
        table("投資策略（原門檻改 1/2/4/8，均衡 75%）", [
            (label, {**R, "starCopies": T["1/2/4/8"], **ch}, "均衡", 0.75, o) for label, ch, o in (
                ("無", {}, {}),
                ("金幣大師", {"interest": {"per": 10, "gain": 2, "cap": 10}}, {}),
                ("詞彙複利", {}, {"levelCostFactor": 0.7}),
                ("學霸的挑釁", {}, {"bonusGold": 5, "forceUpgrade": True}),
                ("地獄特訓班門檻 1/2/3/6", {"starCopies": [1, 2, 3, 6]}, {}))], a.runs, pool)


if __name__ == "__main__":
    main()
