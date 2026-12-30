/* 後台「活動」分頁用：把圖庫的圖組成一枚徽章、畫成 SVG。build.py 會接在圖庫資料後面，一起輸出成 library.js */
var BADGE_INK = "#2B2024";
/** 圖＋底色的暗面＋數字牌（最多 4 位）→ App 收的圖層 */
function badgeArt(pic, color, plate){
  var L = BADGE_LIB, r = function(v){ return String(Math.round(v * 100) / 100); };
  var dark = "#" + [1, 3, 5].map(function(i){ return ("0" + Math.round(parseInt(color.substr(i, 2), 16) * 0.84).toString(16)).slice(-2); }).join("");
  var out = [[dark, "", 0, L.shade]].concat(L.pics[pic].art), d = String(plate || "").replace(/\D/g, "").slice(0, 4);
  if (!d) return out;
  var w = 5.3, step = 8.3, inner = step * (d.length - 1) + w, x = 50 - inner / 2, a = x - 5, b = 100 - a, t = 49.4, h = 13, k = 3;
  var P = function(){ return Array.prototype.map.call(arguments, r).join(" "); };
  out.push(["#FFF6E6", BADGE_INK, 3, "M" + P(a + k, t) + "L" + P(b - k, t) + "C" + P(b - 1, t, b, t + 1, b, t + k) + "L" + P(b, t + h - k) + "C" + P(b, t + h - 1, b - 1, t + h, b - k, t + h) +
    "L" + P(a + k, t + h) + "C" + P(a + 1, t + h, a, t + h - 1, a, t + h - k) + "L" + P(a, t + k) + "C" + P(a, t + 1, a + 1, t, a + k, t) + "Z"]);
  d.split("").forEach(function(c, i){
    out.push(["", BADGE_INK, 2.2, L.digits[c].map(function(s){
      return s[0] + s.slice(1).map(function(v, j){ return r(j % 2 ? 52.2 + v * 7.4 : x + step * i + v * w); }).join(" "); }).join("")]);
  });
  return out;
}
/** 和 App 的 MedalSide 一樣的畫法。e：{look, color, art, back} */
function badgeSvg(e, size, back){
  var L = BADGE_LIB, m = L.metal[e.look - 1], frame = L.frames[e.look - 1], tops = L.tops[e.look - 1];
  var col = function(c){ return c === "m" ? m[0] : c === "l" ? m[1] : c === "d" ? m[2] : /^#[0-9a-f]{6}$/i.test(c) ? c : "none"; };
  var one = function(l, only){ return '<path d="' + String(l[3]).replace(/[^MLCZ\d. -]/g, "") + '" fill="' + (only || col(l[0])) + '" stroke="' + (only || col(l[1])) + '" stroke-width="' + Number(l[2]) + '"/>'; };
  var draw = function(a){ return a.map(function(l){ return one(l); }).join(""); };
  var text = String(e.back || ""), units = Array.from(text).reduce(function(n, c){ return n + (c < "\x80" ? 0.6 : 1); }, 0);
  return '<svg viewBox="-2 -2.5 106 106" width="' + size + '" height="' + size + '" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' +
    '<g transform="translate(2.6 3.4)">' + frame.concat(tops).filter(function(l){ return l[0] && l[1]; }).map(function(l){ return one(l, BADGE_INK); }).join("") + '</g>' + draw(frame) +
    '<circle cx="50" cy="45" r="29" fill="' + (back ? m[1] : col(e.color)) + '"/>' +
    (back ? '<text x="50" y="45" text-anchor="middle" dominant-baseline="central" font-weight="700" stroke="none" fill="' + BADGE_INK + '" font-size="' + Math.min(20, 50 / Math.max(1, units)) + '">' +
      text.replace(/[&<>]/g, "") + '</text>' : draw(e.art)) +
    '<circle cx="50" cy="45" r="29" fill="none" stroke="' + BADGE_INK + '" stroke-width="3"/>' + draw(tops) + '</svg>';
}
