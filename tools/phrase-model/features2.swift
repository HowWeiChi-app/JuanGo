// 每一題算兩樣東西：片語那幾個字的上下文向量（512 維，整組留著），和它們在這句裡的詞性。
// 由 experiment2.py 呼叫：swift features2.swift <輸入.json> <輸出.json>
import Foundation
import NaturalLanguage

struct Item: Decodable { let id: String; let text: String; let ranges: [[Int]]; let next: [Int]? }
struct Out: Encodable { let vec: [Double]; let pos: [String] }   // pos：第一個字、最後一個字、後面那個字

guard let model = NLContextualEmbedding(language: .english), model.hasAvailableAssets else { fatalError("這台沒有英文上下文向量") }
try model.load()
let tagger = NLTagger(tagSchemes: [.lexicalClass])
let args = CommandLine.arguments
let items = try JSONDecoder().decode([Item].self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
var out: [String: Out] = [:]
for item in items {
    let s = item.text
    func range(_ r: [Int]) -> Range<String.Index>? { Range(NSRange(location: r[0], length: r[1] - r[0]), in: s) }
    let wanted = item.ranges.compactMap(range)
    var sum = [Double](repeating: 0, count: model.dimension), n = 0
    if let r = try? model.embeddingResult(for: s, language: .english) {
        r.enumerateTokenVectors(in: s.startIndex..<s.endIndex) { v, t in
            if wanted.contains(where: { $0.overlaps(t) }) { for i in v.indices { sum[i] += v[i] }; n += 1 }
            return true
        }
    }
    guard n > 0, let first = wanted.first, let last = wanted.last else { continue }
    tagger.string = s
    tagger.setLanguage(.english, range: s.startIndex..<s.endIndex)
    func tag(_ r: Range<String.Index>?) -> String {
        guard let r else { return "none" }
        return tagger.tag(at: r.lowerBound, unit: .word, scheme: .lexicalClass).0?.rawValue ?? "none"
    }
    out[item.id] = Out(vec: sum.map { ($0 / Double(n) * 1e4).rounded() / 1e4 },
                       pos: [tag(first), tag(last), tag(item.next.flatMap(range))])
}
try JSONEncoder().encode(out).write(to: URL(fileURLWithPath: args[2]))
print("算完 \(out.count) / \(items.count) 題")
