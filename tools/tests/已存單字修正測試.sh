#!/bin/sh
# Checks ios/JuanGo/SavedWordFix.swift against tools/tests/已存單字修正案例.json (Android: android/test/saved_word_fix_test.dart).
#   sh tools/tests/已存單字修正測試.sh
set -e
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/main.swift" <<'SWIFT'
import Foundation
struct Saved: Decodable { var meanings: [String]; var definition, pos, ipa, example, exampleZh: String
    var fix: SavedWordFix { .init(meanings: meanings, definition: definition, pos: pos, ipa: ipa, example: example, exampleZh: exampleZh) } }
struct Set_: Decodable { var zh: [String]?; var def, pos, ipa, ex, exZh: String? }
struct Was: Decodable { var zh: [[String]]?; var def: [String]? }
struct Patch: Decodable { var set: Set_; var was: Was? }
struct Case: Decodable { var note: String; var saved, want: Saved; var patch: Patch }
let cases = try! JSONDecoder().decode([Case].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
var failed = 0
for c in cases {
    let s = c.patch.set, new = SavedWordFix.New(zh: s.zh, def: s.def, pos: s.pos, ipa: s.ipa, ex: s.ex, exZh: s.exZh)
    let was = c.patch.was.map { SavedWordFix.Old(zh: $0.zh, def: $0.def) }
    let got = c.saved.fix.applying(new, was: was)
    if got != c.want.fix { failed += 1; print("FAIL", c.note, got) }
    if got.applying(new, was: was) != got { failed += 1; print("FAIL 再跑一次又變了", c.note) }
}
print(failed == 0 ? "SavedWordFix: \(cases.count) 個案例都通過" : "SavedWordFix: \(failed) 個失敗")
exit(failed == 0 ? 0 : 1)
SWIFT
swiftc -o "$tmp/t" ios/JuanGo/SavedWordFix.swift "$tmp/main.swift"
"$tmp/t" tools/tests/已存單字修正案例.json
