// 掃描時和音標黏在一起、正確的字又已經存著的重複字（"accuracy takjoresi" 旁邊有 "accuracy"）。照 iOS 版 WordsTab。
import 'models.dart';
import 'settings.dart';
import 'store.dart';
import 'textbook_structure.dart';

typedef Duplicate = ({Word junk, Word keep});

class Duplicates {
  static List<Duplicate> scan(AppStore store) {
    final dismissed = AppSettings.shared.dismissedDuplicates.toSet();
    final found = <Duplicate>[];
    for (final w in store.words) {
      final clean = GlossaryParser.cleanTerm(w.term);
      if (clean == w.term || dismissed.contains(w.term)) continue;
      final keep = store.word(clean);
      if (keep != null && !identical(keep, w)) found.add((junk: w, keep: keep));
    }
    return found..sort((a, b) => a.junk.term.compareTo(b.junk.term));
  }

  static void dismiss(List<Duplicate> dups) => AppSettings.shared.update(
    (s) => s.dismissedDuplicates = {
      ...s.dismissedDuplicates,
      for (final d in dups) d.junk.term,
    }.toList(),
  );

  /// 清單、收藏、意思、進度和練習紀錄都移到正確的字，再刪掉黏著音標的那筆
  static void merge(AppStore store, List<Duplicate> dups) {
    for (final (:junk, :keep) in dups) {
      if (junk.inMyWords) store.file(keep, null);
      if (junk.favorite) store.setFavorite(keep, true);
      for (final l in store.lists) {
        if (junk.lists.contains(l.id)) store.file(keep, l);
      }
      for (final m in junk.meanings) {
        if (!keep.meanings.contains(m)) keep.meanings.add(m);
      }
      if (junk.srsLevel > keep.srsLevel) {
        keep
          ..srsLevel = junk.srsLevel
          ..dueDate = junk.dueDate
          ..lastReviewed = junk.lastReviewed;
      }
      keep.reviewCount += junk.reviewCount;
      for (final log in store.logs) {
        if (log.term == junk.term) log.term = keep.term;
      }
    }
    store.removeAll(dups.map((d) => d.junk));
  }
}
