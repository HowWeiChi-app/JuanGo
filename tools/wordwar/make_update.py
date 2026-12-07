"""產生字庫戰爭的線上更新檔。用法：python3 make_update.py 版本號 [輸出檔 [內容檔]]
上傳（要自己做）：CloudKit 公開資料庫，record type ContentPatch、record name "word-war"（build 5 起），
欄位 version、data（這個檔）、size、summary。"""
import json, os, re, sys
from pathlib import Path
import battle, economy

version = int(sys.argv[1])
out = Path(sys.argv[2] if len(sys.argv) > 2 else "wordwar_update.json")
reward = {0: 80, 3: 90, 7: 120, 11: 160}   # 獎勵關只在 App：總血 2 萬
enemies = {**{k: [[(4, 5000, a, 0)]] for k, a in reward.items()}, **battle.ENEMIES}
pack = dict(version=version, rules=economy.RULES, balance=dict(
    power=battle.POWER, rewardGold=5,
    enemies={str(k): [[dict(n=n, hp=h, atk=a, boss=bool(b)) for n, h, a, b in wave] for wave in v] for k, v in enemies.items()},
    itemValues=dict(blade=.2, scope=.15, boots=.15, gloves=.15, shield=.25, charm=100, piggy=1, coupon=1, myth=.25, notebook=.06, mistakes=.05, fit=1.5),
    itemPrices=dict(blade=5, scope=5, boots=5, gloves=5, shield=5, charm=5, piggy=4, coupon=4, myth=5),
    enemyGrowth=.1, allyGrowth=.04, planes=[1, 1.05, 1.1],
    floors=[5, 8, 10, 12, 15, 20], starts=[1, 10, 22, 36, 52, 71],
    extra={'earlyHeal': 40, 'goldCap': 10, 'compoundOff': 0.3, 'bountySeconds': 5, 'bountyRefund': 0.5, 'scholarShift': 5, 'scholarGold': 5, 'hellShift': 8, 'hellLevel': 4, 'steadyShift': -3, 'steadyHealth': 1.25, 'strategyGold': 3, 'inflation': 1, 'strictFine': 2, 'forgetting': 0.3, 'longLetters': 8, 'longSlow': 0.2, 'picky': 0.35, 'gale': 0.4, 'winHeal': 2, 'maxHealth': 100, 'lateHealth': 80, 'lateTier': 5, 'promoHealth': 0.7, 'promoBoss': 1.25, 'boxHeal': 0.2, 'insuranceGold': 4, 'betCost': 3, 'betPrize': 9, 'bloodHealth': 10, 'bloodGold': 6, 'altarGold': 3, 'gambleLoss': 15, 'scale': 10.37, 'enemyAtk': 0.275, 'aoeSpread': 0.25, 'damagePieces': 4, 'nodeXP': 2, 'ultGain': 25, 'ultHit': 10, 'ultPower': 2.5, 'traitSpd': 80, 'traitDamage': 0.3, 'bossAoeEvery': 3, 'playTotalMs': 55000, 'playMinMs': 450, 'playMaxMs': 1200, 'playExtraMs': 110, 'playFast': 2},
    lists={'backSlots': [3, 3, 4, 4, 5, 6], 'comboAgain': [0.05, 0.1, 0.15, 0.15], 'hellStars': [1, 2, 3, 5], 'affixCount': [1, 1, 1, 2, 3, 4], 'costPower': [0.8, 1, 1.2, 1.45, 1.7, 2], 'starAtk': [1, 1.6, 2.5, 4.2], 'starHp': [1, 1.8, 3.2, 5.5], 'starSpd': [1, 1.15, 1.3, 1.5], 'timeLimit': [450, 375, 300], 'verbParts': [0.27, 0.32, 0.41], 'bossParts': [0.43, 0.57], 'traitBuff': [0.2, 0.3, 0.45], 'traitHaste': [0.1, 0.15, 0.25], 'traitPull': [0.25, 0.4, 1.0], 'gradeHealth': [40, 70, 85, 100], 'gradeSteps': [1, 2, 3, 3, 3]},
    shields={str(k): v for k, v in battle.SHIELDED.items()}, damage={str(k): v for k, v in battle.DAMAGE.items()}))
# 數值以 App 內建為準：把 Swift 裡的預設值整組放進更新檔，之後每一項都能線上調整
SWIFT = Path(__file__).resolve().parents[2] / 'ios/JuanGo'
def swift_table(name):
    m = re.search(r'static let %s: \[String: [^\]]+\]+ = \[(.*?)\]\n' % name, (SWIFT / 'WordWarBalance.swift').read_text(), re.S)
    return m.group(1)
def numbers(name):
    return {k: float(v) for k, v in re.findall(r'"(\w+)":\s*(-?[\d.]+)', swift_table(name))}
def lists(name):
    return {k: [float(x) for x in v.split(',')] for k, v in re.findall(r'"(\w+)":\s*\[([^\]]*)\]', swift_table(name))}
b = pack['balance']
b['extra'] = {**b['extra'], **{k: (int(v) if v == int(v) else v) for k, v in numbers('defaults').items()}}
b['lists'] = {**b['lists'], **lists('defaultLists')}
b['itemValues'] = {**b['itemValues'], **numbers('defaultItems')}
names = re.search(r'static let ids = "([^"]+)"', (SWIFT / 'WordWarItems.swift').read_text()).group(1).split()
b['itemPrices'] = {n: 4 if n in ('piggy', 'coupon') else 7 if n in ('omni', 'vault') else 5 for n in names}
# 只放大數字、難度不變：攻擊／我方血量／護盾走 scale，敵人血量另外乘
BIG = 1.5
pack['balance']['extra']['scale'] = round(10.37 * BIG, 3)
for waves in pack['balance']['enemies'].values():
    for wave in waves:
        for g in wave: g['hp'] *= BIG
# J7、J8：J78=賽季（例如 J78=2027-T1）才放進更新包，只在那一季開放（舊版看不懂會略過）
if season := os.environ.get('J78'):
    # J7_FROM、J8_FROM=2027-02-01：那天起才出現（J8 不能比 J7 早）
    opens = lambda k: {'from': os.environ[k]} if os.environ.get(k) else {}
    assert os.environ.get('J7_FROM', '') <= os.environ.get('J8_FROM', ''), 'J8 不能比 J7 早開'
    assert all(re.fullmatch(r'\d{4}-\d\d-\d\d', os.environ[k]) for k in ('J7_FROM', 'J8_FROM') if os.environ.get(k)), '日期格式 2027-02-01'
    assert re.fullmatch(r'\d{4}-T[123]', season), 'J78 要寫賽季，例如 2027-T1'
    pack['balance']['extraTiers'] = [dict(floors=30, start=95, affixCount=5, season=season, **opens('J7_FROM')), dict(floors=40, start=129, affixCount=6, season=season, **opens('J8_FROM'))]
# 新增的裝備／投資環境／投資策略：第三個參數給 content 檔（格式見 content_sample.json 與 CONTENT.md）
if len(sys.argv) > 3:
    pack['content'] = json.loads(Path(sys.argv[3]).read_text())
    for g in pack['content'].get('items', []):
        b['itemPrices'][g['id']] = g['price']
out.write_text(json.dumps(pack, ensure_ascii=False))
print(out, out.stat().st_size)
