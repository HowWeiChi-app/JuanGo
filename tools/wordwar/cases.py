"""產生 cases.json（不含亂數的固定結果），Python 與 Swift 引擎都要符合。"""
import json, random
from pathlib import Path
import battle, economy

W = {w["w"]: w for w in battle.WORDS}
fights = []
for names, stars, node in (
        (["apple", "book", "cat"], 1, 1), (["apple", "book", "cat", "run"], 2, 4),
        (["beautiful", "often", "apple", "water", "dog"], 2, 5), (["school", "teacher", "friend", "house"], 1, 12), (["cat", "dog"], 1, 4)):
    words = [dict(term=n, pos=W[n]["pos"], level=int(W[n]["lv"]) if W[n]["lv"] in "123456" else 3) for n in names]
    team = [battle.unit(W[n], stars) for n in names]
    assert battle.tier(team, "a") == 0 and battle.tier(team, "v") < 2, names  # 有機率的羈絆不能進案例
    win, left = battle.fight(team, battle.foes_for(node, 0.05), random.Random(0), battle.SHIELDED.get(node, 0) * battle.SCALE, battle.time_limit(node), pick=False)
    fights.append(dict(words=words, star=stars, node=node, win=win, survivors=left))
r = economy.RULES
out = dict(fights=fights, interest=[[g, economy.interest(g, r)] for g in (0, 4, 5, 9, 10, 15, 20, 25, 99)],
           streak=[[n, economy.streak_bonus(n, r)] for n in range(1, 8)],
           stars=[[c, economy.stars(c, r)] for c in range(13)])
(Path(__file__).parent / "cases.json").write_text(json.dumps(out, ensure_ascii=False, indent=1))
print([(f["win"], f["survivors"]) for f in fights])
