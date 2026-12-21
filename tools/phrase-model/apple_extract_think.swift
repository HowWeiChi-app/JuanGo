import Foundation
import FoundationModels

// 用 Mac 內建模型（免費、不用額度）列出句子裡該背的片語。
// 用法：apple_extract_think <in.jsonl> <out.jsonl>；in 每行 {"id":..., "text":...}，out 每行 {"id":..., "phrases":[...]}，可續跑。
@Generable struct Phrases {
    @Guide(description: "Think first: go word by word, say which word groups could be a fixed phrase and why each is or is not one. One short paragraph.")
    var analysis: String
    @Guide(description: "Final answer: the phrases chosen from the analysis, copied exactly as they appear. Empty if none.")
    var phrases: [String]
}
let instructions = """
You list English fixed phrases in a sentence for Taiwanese learners who memorize phrases.
Include: phrasal verbs (rely on, refer to), verb+preposition collocations (agreed to, insisted on), \
adjective+preposition (similar to, aware of), fixed connectors and frames (such as, as a result, for example, instead of), \
fixed expressions (in terms of, once again).
Exclude: single words; free verb+object (hire engineers); passive 'verb-ed by' (criticized by); \
noun+of where 'of' just means 'of' (importance of); plain time/place phrases (in the future, around the world); \
anything ending with a determiner or pronoun (changing my).
Copy each phrase EXACTLY as a contiguous substring of the sentence. Return at most 3.
"""
let a = CommandLine.arguments
let inURL = URL(fileURLWithPath: a[1]), outURL = URL(fileURLWithPath: a[2])
var done = Set<String>()
if let old = try? String(contentsOf: outURL, encoding: .utf8) {
    for l in old.split(separator: "\n") { if let d = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: Any], let i = d["id"] as? String { done.insert(i) } }
}
if !FileManager.default.fileExists(atPath: outURL.path) { FileManager.default.createFile(atPath: outURL.path, contents: nil) }
let fh = try FileHandle(forWritingTo: outURL); try fh.seekToEnd()
var items: [(String, String)] = []
for l in try String(contentsOf: inURL, encoding: .utf8).split(separator: "\n") {
    if let d = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: String], let i = d["id"], let t = d["text"], !done.contains(i) { items.append((i, t)) }
}
print("todo \(items.count)"); fflush(stdout)
for (id, text) in items {
    let session = LanguageModelSession(instructions: instructions)
    var out: [String] = []
    if let r = try? await session.respond(to: text, generating: Phrases.self, options: GenerationOptions(samplingMode: .greedy)).content {
        out = r.phrases.filter { !$0.isEmpty && text.contains($0) }
    }
    fh.write(try JSONSerialization.data(withJSONObject: ["id": id, "phrases": out])); fh.write(Data("\n".utf8))
}
print("done \(items.count)")
