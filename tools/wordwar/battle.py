"""字庫戰爭戰鬥模擬。用法：python3 battle.py [--check]"""
import json, math, random, sys
from multiprocessing import Pool
from pathlib import Path
import economy

HERE = Path(__file__).parent
WORDS = json.loads((HERE / "../../ios/JuanGo/words.json").read_text())
POS = {"v.": "v", "n.": "n", "adj.": "a", "adv.": "d"}
STAR_ATK, STAR_SPD, STAR_HP = [1, 1.6, 2.5, 4.2], [1, 1.15, 1.3, 1.5], [1, 1.8, 3.2, 5.5]
ROUND_AV = 100      # 速度 100 的單位行動一次；護盾每回合補一次
MAX_ACTIONS = 200


def time_limit(node):
    """各位面倒數；時間到還有敵人算戰敗"""
    return 450 if node < 5 else 375 if node < 9 else 300


SCALE = 10.37       # 攻擊、血量、護盾一起放大（刻意不取整數）
POWER = 2.1         # 我方攻擊（和敵方護盾）再放大，配合好幾萬的敵方血量
AOE = 0.5           # 群攻每個目標的傷害比例；形容詞角色固定群攻，魔王每 3 次一次
# 節點索引 → 一波一波的 [(數量, 血量, 攻擊, 是否魔王)]；清完一波下一波才進場，魔王倒下就結束
# 血量是 J1-5 的實際值；攻擊還要乘倍率和 SCALE。獎勵關（不扣生命）只在 App，總血量 2 萬
ENEMIES = {1: [[(3, 17900, 80, 0)]], 4: [[(2, 17900, 80, 0), (1, 53600, 160, 1)]],
           5: [[(4, 16100, 110, 0)], [(3, 14200, 110, 0)]], 8: [[(2, 26700, 120, 0), (1, 107000, 250, 1)]],
           9: [[(5, 17900, 160, 0)], [(3, 17900, 160, 0)]], 12: [[(3, 26700, 170, 0)], [(1, 187400, 380, 1)]]}
SHIELDED = {5: 80, 8: 150, 9: 150, 12: 250}
DAMAGE = {1: 6, 4: 12, 5: 10, 8: 20, 9: 15, 12: 30}
LEVELS = {1: "123", 3: "12345", 5: "123456", 6: "123456"}


COST = [.8, 1.0, 1.2, 1.45, 1.7, 2.0]   # 費越高越強（攻擊、血量）


def unit(w, star):
    word, g = w["w"], int(w["lv"]) if w["lv"] in "123456" else 3
    n, vowels = len(word), sum(c in "aeiou" for c in word.lower())
    return dict(pos=POS.get(w["pos"].split("/")[0]), star=star,
                atk=(80 + g * 15 + n * 4) * COST[g - 1] * STAR_ATK[star - 1] * SCALE * POWER,
                spd=max(80, 145 - n * 4 + vowels * 3) * STAR_SPD[star - 1],
                hp=(400 + g * 60 + n * 10) * COST[g - 1] * STAR_HP[star - 1] * SCALE)


def tier(team, pos):
    n = sum(1 for u in team if u["pos"] == pos)
    return min(3, n // 2)


def fight(team, foes, rng, foe_shield=0, limit=150, pick=True):
    """回傳 (我方是否獲勝, 敵方存活數)"""
    V, N, A, D = (tier(team, p) for p in "vnad")
    atk_b = [0, .15, .35, .60][V]
    combo = [0, 0, .30, .60][V]
    shield_v = [0, 40, 100, 160][N] * SCALE
    dr = .2 if N >= 2 else 0
    reflect = .3 if N >= 3 else 0
    crit, crit_dmg = [0, .2, .4, .65][A], 1.5 + [0, .3, .7, 1.2][A]
    spd_b, pull = [0, .15, .30, .50][D], [0, 0, .10, .10][D]
    auras = {u["pos"] for u in team if u["star"] == 4 and u["pos"]}
    us = [dict(u, side=0, i=i, hp=u["hp"], max=u["hp"], shield=0, spd=u["spd"] * (1 + spd_b),
               bonus=atk_b + (.1 if u["pos"] in auras else 0), buff=0, energy=0, dealt=0) for i, u in enumerate(team)]
    base_spd = [u["spd"] for u in us]
    traits = []   # 啟動的羈絆各有自己的行動
    for k, (pos, level) in enumerate(zip("vnad", (V, N, A, D))):
        if level:
            members = [u["atk"] for u in team if u["pos"] == pos]
            traits.append(dict(side=0, i=100 + k, trait=level, kind=pos, atk=sum(members) / len(members), spd=80, av=10000 / 80, hp=1))
    them = [dict(u, side=1, i=i, max=u["hp"], shield=foe_shield if u.get("wave", 0) == 0 else 0, star=1, bonus=0, own=0) for i, u in enumerate(foes)]
    every = us + [x for x in them if x.get("wave", 0) == 0]
    wave, waves = 0, max((x.get("wave", 0) for x in them), default=0)
    for u in every:
        u["av"] = 10000 / u["spd"]
    for u in us:
        u["shield"] = shield_v
    clock, next_round, acts, ours = 0, ROUND_AV, 0, 0

    def hit(src, dst, amount):
        blocked = 0
        if dst["shield"] > 0:
            if dst["side"] == 0:
                amount *= 1 - dr
            brk = 1.5 if src["side"] == 0 and V >= 3 else 1
            blocked = min(dst["shield"], amount * brk)
            dst["shield"] -= blocked
            amount -= blocked / brk
        dst["hp"] -= max(0 if blocked else 1, amount)
        if reflect and dst["side"] == 0:
            src["hp"] -= (amount + blocked) * reflect

    end, fallen = limit, 0
    again = None
    while acts < MAX_ACTIONS:
        # 倒數分段（每段 100）；場上死一人，目前這段直接歸零
        n = sum(x["hp"] <= 0 for x in us)
        for _ in range(fallen, n):
            rest = end - clock
            if rest > 0:  # 扣 20，但最多扣到這一段的 0
                end -= min(20, rest - (math.ceil(rest / 100) - 1) * 100)
        fallen = n
        alive = [u for u in every if u["hp"] > 0]
        a0 = [u for u in alive if u["side"] == 0]
        a1 = [u for u in alive if u["side"] == 1]
        if any(x.get("boss") and x["hp"] <= 0 for x in them):
            return bool(a0), 0
        if a0 and not a1 and wave < waves:  # 下一波進場
            wave += 1
            for x in them:
                if x.get("wave", 0) == wave:
                    x.update(av=10000 / x["spd"], shield=foe_shield)
                    every.append(x)
            continue
        if not a0 or not a1:
            return bool(a0), len(a1)
        alive += traits
        burst = next((x for x in a0 if x["energy"] >= 100), None)   # 大招滿了立即插隊
        if again and again["hp"] <= 0:
            again = None
        combo_turn = None if burst else again
        if combo_turn:
            again = None
        u = burst or combo_turn or min(alive, key=lambda x: (x["av"], -x["spd"], x["side"], x["i"]))
        step = 0 if burst or combo_turn else u["av"]
        if math.ceil(step) > math.ceil(end - clock):
            break
        for x in alive:
            x["av"] -= step
        clock += step
        while clock >= next_round:
            next_round += ROUND_AV
            for x in a0:
                x["shield"] = max(x["shield"], shield_v)
        if u.get("trait"):
            level, kind = u["trait"], u["kind"]
            ours_alive = [x for x in us if x["hp"] > 0]
            top = max(ours_alive, key=lambda x: (x["dealt"], x["atk"], -x["i"]))
            if kind == "v":
                for t in [x for x in every if x["side"] == 1 and x["hp"] > 0]:
                    total = u["atk"] * .3 * level
                    blocked = min(t["shield"], total)
                    t["shield"] -= blocked
                    t["hp"] -= total - blocked
                    u["dealt"] = u.get("dealt", 0) + total
            elif kind == "n":
                top["buff"] = [.2, .3, .45][level - 1]
            elif kind == "a":
                new = base_spd[top["i"]] * (1 + [.1, .15, .25][level - 1])
                top["av"] *= top["spd"] / new
                top["spd"] = new
            elif level >= 3:
                for x in ours_alive:
                    x["av"] = 0
            else:
                top["av"] *= 1 - [.25, .4][level - 1]
            acts += 1
            u["av"] = 10000 / u["spd"]
            continue
        ult = burst is not None
        if ult:
            u["energy"] = 0
        extra = combo_turn is not None
        if u["side"] == 1:
            u["own"] += 1
        aoe = u["pos"] == "a" if u["side"] == 0 else u.get("boss", False) and u["own"] % 3 == 0
        for _ in range(1):
            targets = [x for x in every if x["side"] != u["side"] and x["hp"] > 0]
            if any(x.get("boss") and x["hp"] <= 0 for x in them):
                break
            if not targets or u["hp"] <= 0:
                break
            # 真的分段打：動詞三段、魔王兩段，每段各自算暴擊和護盾
            parts = [.27, .32, .41] if u["pos"] == "v" else [.43, .57] if u.get("boss") else [1]
            boss = next((x for x in targets if x.get("boss")), None) if u["side"] == 0 else None
            for target in targets if aoe else [boss or (rng.choice(targets) if pick else targets[0])]:
                swing = 1 + .25 * rng.uniform(-1, 1) if aoe and pick else 1
                for part in parts:
                    if target["hp"] <= 0 or u["hp"] <= 0:
                        break
                    dmg = u["atk"] * (1 + u["bonus"] + u.get("buff", 0)) * (2.5 if ult else 1) * (AOE if aoe else 1) * swing * part
                    if u["side"] == 0 and crit and rng.random() < crit:
                        dmg *= crit_dmg
                        if A >= 3:
                            low = min(a0, key=lambda x: x["hp"] / x["max"])
                            if low["hp"] > 0:
                                low["hp"] = min(low["max"], low["hp"] + 50 * SCALE)
                    hit(u, target, dmg)
                    if u["side"] == 0:
                        u["dealt"] += dmg
                    if target["side"] == 0:
                        target["energy"] = min(100, target["energy"] + 10)
        # 連擊：同一人插隊再行動一次；連擊出來的那次照星級機率再連
        chain = [.05, .1, .15, .15][u.get("star", 1) - 1] if extra else combo
        if u["side"] == 0 and not ult and u["hp"] > 0 and chain and rng.random() < chain:
            again = u
        acts += 1
        if ult:
            continue
        if u["side"] == 0:
            u["energy"] = min(100, u["energy"] + 25)
        if extra:
            continue
        u["av"] = 10000 / u["spd"]
        if u["side"] == 0:
            u["av"] *= 1 - min(.4, pull + (.3 if u["star"] == 4 else 0))
            ours += 1
            if D >= 3 and ours % 6 == 0:
                for x in [x for x in every if x["side"] == 1]:
                    x["av"] += 10000 / x["spd"] * .2
    boss_down = any(x.get("boss") and x["hp"] <= 0 for x in them)
    left = 0 if boss_down else sum(x["hp"] > 0 for x in every if x["side"] == 1)
    won = boss_down or (left == 0 and wave == waves)
    return won and any(x["hp"] > 0 for x in us), left


def foes_for(node, mult, atk=None):
    atk = mult if atk is None else atk  # 整局時攻擊固定用 ATK_K，血量另外校準
    return [dict(pos=None, boss=bool(boss), wave=k, hp=h * mult, atk=a * atk * SCALE, spd=100)
            for k, wave in enumerate(ENEMIES[node]) for n, h, a, boss in wave for _ in range(n)]


ATK_K = 0.22        # 敵人攻擊倍率；調太低的話名詞護盾打不穿


def run(args):
    """跑一整局，回傳 (是否通關, 死在哪個節點)"""
    seed, jj, mult, acc, strat = args
    rng = random.Random(seed)
    snaps = []
    economy.simulate(economy.RULES, strat, acc, seed, {"snapshots": snaps})
    pool = [w for k, n in enumerate(economy.RULES["perLevel"]) for w in rng.sample([x for x in WORDS if x["lv"] == str(k + 1)], n)]
    top, hp = 100, 80 if jj >= 5 else 100
    save = jj >= 5
    for node in ENEMIES:
        copies, level = snaps[node - 1]  # 打這一關前的最後一次商店
        team = [unit(pool[w], economy.stars(c, economy.RULES)) for w, c in copies.items()]
        team.sort(key=lambda u: (-u["star"], -u["atk"]))
        team = sorted(team[:economy.RULES["population"][level - 1]], key=lambda u: -u["hp"])
        p = 1 if node < 5 else 1.05 if node < 9 else 1.1   # 位面加成
        win, left = fight(team, foes_for(node, mult * p, ATK_K * 1.23 * p), rng, SHIELDED.get(node, 0) * 0.2 * p * SCALE * POWER, time_limit(node))
        if win:
            hp = min(top, hp + 2)  # 勝利 +2
            continue
        hp -= DAMAGE[node] + 3 * left
        if hp <= 0:
            if not save:
                return False, node
            hp, save = 1, False
    return True, None


def clear(pool, jj, mult, acc=.75, strat="均衡", n=2000):
    res = pool.map(run, [(i, jj, mult, acc, strat) for i in range(n)])
    deaths = {}
    for ok, node in res:
        if not ok:
            deaths[node] = deaths.get(node, 0) + 1
    return sum(ok for ok, _ in res) / n, deaths


def solve(f, target):
    """f 遞減，找 f(x)≈target 的 x"""
    lo, hi = .05, 20.0
    for _ in range(14):
        mid = (lo * hi) ** .5
        lo, hi = (mid, hi) if f(mid) > target else (lo, mid)
    return (lo * hi) ** .5


def trait_power(args):
    """6 隻同面板 2★，n 隻帶該詞性；回傳打得贏一半時的敵方倍率"""
    pos, n = args
    base = unit(dict(w="planet", lv="3", pos="x"), 2)
    team = [dict(base, pos=pos if i < n else None) for i in range(6)]

    def rate(m):
        return sum(fight(team, foes_for(9, m), random.Random(i), 150 * m * SCALE, 1500)[0] for i in range(200)) / 200
    return solve(rate, .5)


def check():
    a, b = unit(dict(w="cat", lv="1", pos="n."), 1), unit(dict(w="cat", lv="1", pos="n."), 4)
    assert round(a["atk"] / POWER) == 888 and a["spd"] == 136 and b["hp"] > a["hp"]
    assert tier([a, a], "n") == 1 and tier([b], "n") == 0
    assert fight([b] * 3, [a], random.Random(0))[0] and not fight([], [a], random.Random(0))[0]
    assert run((1, 1, 1.0, .75, "均衡")) == run((1, 1, 1.0, .75, "均衡"))
    print("check ok")


def main():
    with Pool() as p:
        k = solve(lambda m: clear(p, 1, m, n=1000)[0], .8)
        print(f"敵人基準倍率 k={k:.2f}（J1、均衡、75% 通關 80%）")
        print("| 打法 | 60% | 75% | 90% |\n|---|---:|---:|---:|")
        for s in economy.STRATEGIES:
            print(f"| {s} | " + " | ".join(f"{clear(p, 1, k, a, s)[0]:.0%}" for a in (.6, .75, .9)) + " |")
        r, deaths = clear(p, 1, k)
        print("J1 淘汰節點", {n: f"{c / 2000:.1%}" for n, c in sorted(deaths.items())})
        print("| 階 | D | 線性 0.19 通關 | 打到目標通關需要的倍率 |\n|---|---:|---:|---:|")
        for jj, d, target in ((1, 3, .8), (3, 26, .5), (5, 59, .25), (6, 80, .1)):
            lin = clear(p, jj, k * (1 + (d - 1) * .19), .9)[0]
            m = solve(lambda m: clear(p, jj, k * m, .9, n=600)[0], target)
            print(f"| J{jj}（目標 {target:.0%}，90%） | {d} | {lin:.0%} | {m:.2f}x |")
        keys = [("x", 0)] + [(q, n) for q in "vnad" for n in (2, 4, 6)]
        power = dict(zip(keys, p.map(trait_power, keys)))
        base = power[("x", 0)]
        print("| 羈絆 | 2 | 4 | 6 |（可打贏的敵方強度，相對無羈絆）\n|---|---:|---:|---:|")
        for q, name in zip("vnad", ("動詞", "名詞", "形容詞", "副詞")):
            print(f"| {name} | " + " | ".join(f"{power[(q, n)] / base:.2f}" for n in (2, 4, 6)) + " |")


if __name__ == "__main__":
    check() if "--check" in sys.argv else main()
