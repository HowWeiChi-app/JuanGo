"""PDF → 一行一行的文字，連位置。空格和底線在 PDF 裡是畫出來的線，直接抽文字會不見，這裡照線的位置補回來：
  線上面沒有字 → ______　　線上面是題號 → ⟨21⟩　　線上面是字 → ‹option›（劃底線的字）
要 pdfplumber（pip install pdfplumber）。"""
import re
import pdfplumber

def rules(page):
    """水平細線，相接的合成一條：[x0, x1, y]"""
    out = []
    raw = [(o["x0"], o["x1"], o["bottom"]) for o in page.rects + page.lines if o["bottom"] - o["top"] < 1.3 and o["x1"] - o["x0"] > 1.5]
    for x0, x1, y in sorted(raw, key=lambda r: (round(r[2]), r[0])):
        if out and abs(out[-1][2] - y) < 1 and -1 < x0 - out[-1][1] < 1.5: out[-1][1] = max(x1, out[-1][1])
        else: out.append([x0, x1, y])
    return [r for r in out if 8 < r[1] - r[0] < 260]

def lines(path):
    out = []
    with pdfplumber.open(path) as pdf:
        for number, page in enumerate(pdf.pages, 1):
            page = page.dedupe_chars(tolerance=1)
            chars = [dict(t=c["text"], x0=c["x0"], x1=c["x1"], b=c["bottom"] - (c["bottom"] - c["top"]) * 0.2, s=c["size"])
                     for c in page.chars if c["text"] not in "ˉ￼" and c["size"] < 24 and c.get("upright", True)]
            solid = [c for c in chars if c["t"].strip()]
            for x0, x1, y in rules(page):
                on = sorted((c for c in solid if x0 - 1 < (c["x0"] + c["x1"]) / 2 < x1 + 1 and -1.5 < y - c["b"] < 6), key=lambda c: c["x0"])
                text = "".join(c["t"] for c in on)
                if text and not re.search(r"\w", text):   # 空格後面緊接的句號
                    for c in on: c["x0"], c["x1"] = max(c["x0"], x1), max(c["x1"], x1 + 1)
                    on = []
                if not on:
                    near = [c for c in solid if -1.5 < y - c["b"] < 6 and (abs(c["x1"] - x0) < 90 or abs(c["x0"] - x1) < 90)]
                    if near and x1 - x0 < 130:
                        b = near[0]["b"]
                        chars.append(dict(t="______", x0=x0, x1=x1, b=b, s=near[0]["s"]))
                        chars = [c for c in chars if c["t"].strip() or not (x0 < (c["x0"] + c["x1"]) / 2 < x1 and abs(c["b"] - b) < 3)]
                elif re.fullmatch(r"[\W_]*\d{1,2}[\W_]*", text) and x1 - x0 > 18:
                    marks = [c for c in on if c["t"] in ".,;:!?’”)"]
                    for c in marks: c["x0"], c["x1"] = max(c["x0"], x1), max(c["x1"], x1 + 1)
                    digits = [c for c in on if c not in marks]
                    for c in digits: c["t"] = ""
                    digits[0].update(t=f"⟨{re.sub(r'[^0-9]', '', text)}⟩", x0=x0, x1=x1)
                elif x1 - x0 < 200:
                    on[0]["t"], on[-1]["t"] = "‹" + on[0]["t"], on[-1]["t"] + "›"
            rows = []
            for c in sorted((c for c in chars if c["t"]), key=lambda c: c["b"]):
                if rows and c["b"] - rows[-1][-1]["b"] < 2.6 and c["b"] - rows[-1][0]["b"] < 5: rows[-1].append(c)
                else: rows.append([c])
            # 上標（19th 的 th）自己成一列：併到下面那一列
            for i in range(len(rows) - 1, 0, -1):
                up, body = rows[i - 1], rows[i]
                if not body: continue
                size = sorted(c["s"] for c in body)[len(body) // 2]
                small = [c for c in up if c["s"] < size * 0.8 and body[0]["b"] - c["b"] < 9]
                if small and re.fullmatch(r"(st|nd|rd|th|\s)+", "".join(c["t"] for c in sorted(small, key=lambda c: c["x0"]))):
                    rows[i] = body + small; rows[i - 1] = [c for c in up if c not in small]
            for row in [r for r in rows if r]:
                row.sort(key=lambda c: c["x0"])
                text, end = "", None
                for c in row:
                    if end is not None and c["x0"] - end > c["s"] * 0.22 and not text.endswith(" "): text += " "
                    if text.endswith("______") and c["t"][0].isalnum(): text += " "
                    text += c["t"]; end = max(end or 0, c["x1"])
                text = re.sub(r"([‹›])\1+", r"\1", re.sub(r"\s+", " ", text)).strip()
                first = next((c for c in row if c["t"].strip()), None)
                if text: out.append(dict(p=number, x=round(first["x0"], 1), y=round(first["b"], 1), t=text))
    return out

if __name__ == "__main__":
    import sys
    for l in lines(sys.argv[1]): print(l["p"], l["x"], l["y"], l["t"])
