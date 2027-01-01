#!/bin/sh
# Checks ios/JuanGo/ScanCheck.swift and Glossary.swift against tools/tests/單字檢查案例.json with the real words.json
# (Android: android/test/scan_check_test.dart).
#   sh tools/tests/單字檢查測試.sh
set -e
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
{
cat <<'SWIFT'
import Foundation
struct DictEntry: Decodable { var w, pos: String; var zh: [String]; var alt: [String]? }
SWIFT
# 查字用 App 自己的那一段（變化形的規則才會一樣），字典改從檔案讀
echo 'enum Dictionary_ {'
echo '    static let all = try! JSONDecoder().decode([DictEntry].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))'
sed -n '/^    private static let index: /,/^    }()/p' ios/JuanGo/Core.swift
sed -n '/^    private static let irregular = /,/"\]$/p' ios/JuanGo/Core.swift
sed -n '/^    static func lookup(_ term/,/^    }$/p' ios/JuanGo/Core.swift
echo '}'
} > "$tmp/Dictionary.swift"
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
struct Issue: Decodable { var note, term, pos: String; var zh: [String]; var otherTerms, otherPos, want: [String]? }
struct Row: Decodable { var note, row: String; var want: [[String]] }
struct Reading: Decodable, Equatable {
    var term: String, terms: [String], pos: [String]
    init(_ g: GlossaryEntry) { term = g.term; terms = g.otherTerms; pos = g.otherPos }
    init(from d: Decoder) throws { var c = try d.unkeyedContainer(); term = try c.decode(String.self); terms = try c.decode([String].self); pos = try c.decode([String].self) }
}
struct Merge: Decodable { var note, line, latin, want: String }
struct Readings: Decodable { var rows: [String]; var others: [[String]]; var want: [Reading] }
struct Cases: Decodable { var issues: [Issue]; var rows: [Row]; var merge: [Merge]; var readings: Readings }
let cases = try! JSONDecoder().decode(Cases.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
var failed = 0
for c in cases.issues {
    let g = GlossaryEntry(term: c.term, pos: c.pos, meanings: c.zh, otherTerms: c.otherTerms ?? [], otherPos: c.otherPos ?? [])
    let got = ScanCheck.issue(g).map { [$0.kind == .spelling ? "spelling" : "pos", $0.suggestion] }
    if got != c.want { failed += 1; print("FAIL", c.note, c.term, "→", got ?? []) }
}
for c in cases.rows {
    let got = (GlossaryParser.entries(inRow: c.row) ?? []).map { [$0.term, $0.pos, $0.meanings.joined(separator: "/")] }
    if got != c.want { failed += 1; print("FAIL", c.note, got) }
}
for c in cases.merge {
    let got = GlossaryParser.merge(c.line, latin: c.latin)
    if got != c.want { failed += 1; print("FAIL", c.note, got) }
}
let read = GlossaryParser.parse(rows: cases.readings.rows, others: cases.readings.others).map(Reading.init)
if read != cases.readings.want { failed += 1; print("FAIL 其他讀法", read) }
// 系統認得的字不當成看錯
if ScanCheck.issue(GlossaryEntry(term: "renownea", pos: "adj.", meanings: ["著名的"]), isWord: { _ in true }) != nil { failed += 1; print("FAIL isWord") }
let n = cases.issues.count + cases.rows.count + cases.merge.count + 2
print(failed == 0 ? "ScanCheck: \(n) 個案例都通過" : "ScanCheck: \(failed) 個失敗")
exit(failed == 0 ? 0 : 1)
SWIFT
swiftc -O -o "$tmp/t" ios/JuanGo/Glossary.swift ios/JuanGo/ScanCheck.swift "$tmp/Dictionary.swift" "$tmp/main.swift"
"$tmp/t" ios/JuanGo/words.json tools/tests/單字檢查案例.json
