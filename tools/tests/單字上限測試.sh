#!/bin/sh
# Checks ios/JuanGo/WordQuota.swift against tools/tests/單字上限案例.json (Android: android/test/word_quota_test.dart).
#   sh tools/tests/單字上限測試.sh
set -e
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
let examLevels = ["1", "2", "3", "4", "5", "6"]
let data = try! Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let cases = try! JSONSerialization.jsonObject(with: data) as! [String: [[String: Any]]]
var failed = 0
func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("FAIL", what) } }
for c in cases["counts"]! {
    let got = WordQuota.counts(cefr: c["cefr"] as! String, fromExam: c["fromExam"] as! Bool, inMyWords: c["inMyWords"] as! Bool,
                               favorite: c["favorite"] as! Bool, inList: c["inList"] as! Bool)
    check(got == c["counts"] as! Bool, "counts: \(c["note"]!)")
}
for c in cases["fit"]! {
    let got = WordQuota.fit(c["wanted"] as! [Bool], used: c["used"] as! Int, unlimited: c["unlimited"] as! Bool)
    check(got == c["allowed"] as! [Bool], "fit: \(c["note"]!) got \(got)")
}
for c in cases["usage"]! {
    let got = WordQuota.usage(c["used"] as! Int, unlimited: c["unlimited"] as! Bool)
    check(got == c["text"] as? String, "usage \(c["used"]!): got \(got ?? "nil")")
}
let now = Date()
for c in cases["grace"]! {
    let since = (c["daysSince"] as? Double).map { now.addingTimeInterval(-$0 * 86_400) }
    let got = WordQuota.status(used: c["used"] as! Int, since: since, hadPro: c["hadPro"] as! Bool, now: now, unlimited: c["unlimited"] as! Bool)
    let want: WordQuota.Status = switch c["status"] as! String {
    case "grace": .grace(daysLeft: c["daysLeft"] as! Int)
    case "readOnly": .readOnly
    default: .ok
    }
    check(got == want, "grace: \(c["note"]!) got \(got)")
    if case .grace(let days) = got { check(WordQuota.warning(daysLeft: days) == c["warning"] as? Int, "warning: \(c["note"]!)") }
}
let total = cases.values.map(\.count).reduce(0, +)
print(failed == 0 ? "WordQuota: \(total) 個案例都通過" : "WordQuota: \(failed) 個失敗")
exit(failed == 0 ? 0 : 1)
SWIFT
swiftc -O -o "$tmp/t" ios/JuanGo/WordQuota.swift "$tmp/main.swift"
"$tmp/t" tools/tests/單字上限案例.json
