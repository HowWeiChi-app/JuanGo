import Foundation
// swiftc -O PhraseTagger.swift main.swift -o check && ./check <PhraseTagger.mlmodelc> <vocab.txt> <swift-ref.json>
let a = CommandLine.arguments
let tagger = try PhraseTagger(modelURL: URL(fileURLWithPath: a[1]), vocabURL: URL(fileURLWithPath: a[2]))
let ref = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: a[3]))) as! [String: Any]
var same = 0, total = 0, diffs: [String] = [], dump: [String: [String]] = [:]
let t0 = Date()
for item in ref["items"] as! [[String: Any]] {
    let s = item["s"] as! String
    let py = (item["spans"] as! [[String: Any]]).map { "\($0["a"] as! Int)-\($0["b"] as! Int)" }
    let sw = try tagger.spans(in: s).map { "\($0.start)-\($0.end)" }
    total += 1; dump[s] = sw
    if py == sw { same += 1 } else { diffs.append("\(s.prefix(70))\n   Python \(py)  Swift \(sw)") }
}
let ms = Date().timeIntervalSince(t0) * 1000 / Double(total)
print("句子 \(total)，Swift 與 Python 標出的片語完全相同 \(same) 句；每句約 \(String(format: "%.1f", ms)) 毫秒")
diffs.prefix(8).forEach { print($0) }

if let f = ProcessInfo.processInfo.environment["DUMP"] { try JSONSerialization.data(withJSONObject: dump).write(to: URL(fileURLWithPath: f)) }
