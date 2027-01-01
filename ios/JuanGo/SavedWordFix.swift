import Foundation

/// 已存單字的中文意思和英文解釋跟著修正檔換。只換還是舊內建內容的，使用者選過、改過的不動。
/// Android 是 android/lib/content_patch.dart 的 SavedWordFix，案例共用 tools/tests/已存單字修正案例.json（tools/tests/已存單字修正測試.sh）。
struct SavedWordFix: Equatable {
    var meanings: [String]
    var definition, pos, ipa, example, exampleZh: String

    /// 修正檔裡同一個字的新內容，和各版內建過的舊內容
    struct New { var zh: [String]?; var def, pos, ipa, ex, exZh: String? }
    struct Old { var zh: [[String]]?; var def: [String]? }

    func applying(_ new: New, was: Old?) -> SavedWordFix {
        var out = self
        let blank = meanings.allSatisfy(\.isEmpty)   // 存的時候字典還沒有這個字
        if let zh = new.zh, !zh.isEmpty, blank || was?.zh?.contains(meanings) == true { out.meanings = zh }
        // 空的解釋可能是刻意清掉的（單字表教的是別的意思），意思和字典一樣才補
        if let def = new.def, definition.isEmpty ? out.meanings == new.zh : was?.def?.contains(definition) == true { out.definition = def }
        guard blank, out.meanings == new.zh else { return out }
        if pos.isEmpty { out.pos = new.pos ?? "" }
        if ipa.isEmpty { out.ipa = new.ipa ?? "" }
        if example.isEmpty, let ex = new.ex { out.example = ex; out.exampleZh = new.exZh ?? "" }
        return out
    }
}
