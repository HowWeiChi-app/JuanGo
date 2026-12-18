import Foundation
import FoundationModels

// 用 Mac 內建模型（免費、不用額度）判斷 [[ ]] 裡的字在句子裡是不是「該當一個單位學的片語」。
// 用法：apple_label <in.jsonl> <out.jsonl> <shard> <shards>
// in 每行：{"id":..., "s":"句子，目標用 [[ ]] 括起來"}；out 每行：{"id":..., "v":"y"/"n"}，可續跑。
@Generable struct Verdict {
    @Guide(description: "true if the words inside [[ ]] are a phrase learners should memorize as one unit in this sentence")
    var isPhrase: Bool
}
let instructions = """
You help build an English phrase list for Taiwanese learners. You get a sentence with some words marked [[like this]].
Answer true only if the marked words, exactly as marked, are one learnable unit in this sentence: a phrasal verb \
(come across, sign up for), verb+preposition (focus on), adjective/noun+preposition (similar to, ability to), \
a fixed expression or pattern (instead of, a great deal of, find it hard to, tend to), or a linking phrase \
(for example, as a result).
Answer false if the marked words are just words that happen to sit next to each other, a free verb+object \
(read a book), a clause fragment, or the marking cuts a phrase in the wrong place (too many or too few words).
"""
let a = CommandLine.arguments
let inURL = URL(fileURLWithPath: a[1]), outURL = URL(fileURLWithPath: a[2])
let shard = Int(a[3])!, shards = Int(a[4])!
var done = Set<String>()
if let old = try? String(contentsOf: outURL, encoding: .utf8) {
    for l in old.split(separator: "\n") { if let d = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: String], let i = d["id"] { done.insert(i) } }
}
if !FileManager.default.fileExists(atPath: outURL.path) { FileManager.default.createFile(atPath: outURL.path, contents: nil) }
let fh = try FileHandle(forWritingTo: outURL); try fh.seekToEnd()
var items: [(String, String)] = []
for l in try String(contentsOf: inURL, encoding: .utf8).split(separator: "\n") {
    if let d = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: String], let i = d["id"], let s = d["s"], !done.contains(i) { items.append((i, s)) }
}
items = items.enumerated().filter { $0.offset % shards == shard }.map(\.element)
print("todo \(items.count)"); fflush(stdout)
var n = 0
for (id, s) in items {
    let session = LanguageModelSession(instructions: instructions)
    var v = "s"
    if let r = try? await session.respond(to: s, generating: Verdict.self, options: GenerationOptions(samplingMode: .greedy)).content { v = r.isPhrase ? "y" : "n" }
    fh.write(try JSONSerialization.data(withJSONObject: ["id": id, "v": v])); fh.write(Data("\n".utf8))
    n += 1; if n % 50 == 0 { print("\(n)/\(items.count)"); fflush(stdout) }
}
print("done \(n)")
