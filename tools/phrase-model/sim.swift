// 算「片語的字在這句裡」和「片語的字在卡片例句裡」有多像（Apple 內建的上下文向量，離線、免費）。
// 由 experiment.py 呼叫：swift sim.swift <輸入.json> <輸出.json>
import Foundation
import NaturalLanguage

struct Span: Decodable { let text: String; let ranges: [[Int]] }   // ranges 是片語各個字的 UTF-16 位置
struct Item: Decodable { let id: String; let target: Span; let examples: [Span] }

guard let model = NLContextualEmbedding(language: .english), model.hasAvailableAssets else { fatalError("這台沒有英文上下文向量") }
try model.load()
var cache: [String: [Double]?] = [:]
func vector(_ s: Span) -> [Double]? {
    let key = s.text + "\(s.ranges)"
    if let v = cache[key] { return v }
    var sum = [Double](repeating: 0, count: model.dimension), n = 0
    if let r = try? model.embeddingResult(for: s.text, language: .english) {
        let wanted = s.ranges.compactMap { Range(NSRange(location: $0[0], length: $0[1] - $0[0]), in: s.text) }
        r.enumerateTokenVectors(in: s.text.startIndex..<s.text.endIndex) { v, t in
            if wanted.contains(where: { $0.overlaps(t) }) { for i in v.indices { sum[i] += v[i] }; n += 1 }
            return true
        }
    }
    let out = n == 0 ? nil : sum.map { $0 / Double(n) }
    cache[key] = out
    return out
}
func cosine(_ a: [Double], _ b: [Double]) -> Double {
    var d = 0.0, x = 0.0, y = 0.0
    for i in a.indices { d += a[i] * b[i]; x += a[i] * a[i]; y += b[i] * b[i] }
    return d / (x.squareRoot() * y.squareRoot())
}
let args = CommandLine.arguments
let items = try JSONDecoder().decode([Item].self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
var out: [String: Double] = [:]
for item in items {
    guard let t = vector(item.target) else { continue }
    let sims = item.examples.compactMap { vector($0).map { cosine(t, $0) } }
    if let best = sims.max() { out[item.id] = best }
}
try JSONEncoder().encode(out).write(to: URL(fileURLWithPath: args[2]))
print("算完 \(out.count) / \(items.count) 題")
