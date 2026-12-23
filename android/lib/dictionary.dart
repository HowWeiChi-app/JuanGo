// 內建字典：查字（含字形還原）、搜尋建議、相似字詞。邏輯照 iOS 版的 Dictionary_。

import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'content_patch.dart';
import 'models.dart';

List<DictEntry> _parse(
  String json, [
  List<Map<String, dynamic>> patch = const [],
]) => ContentPatch.apply(
  jsonDecode(json) as List,
  patch,
).map((e) => DictEntry.fromJson(e as Map<String, dynamic>)).toList();

List<DictEntry> _parsePatched((String, List<Map<String, dynamic>>) a) =>
    _parse(a.$1, a.$2);

class Dict {
  static List<DictEntry> all = const [];
  static final _index = <String, DictEntry>{};
  static final _byMeaning = <String, List<DictEntry>>{};
  static final _byLevel = <String, List<DictEntry>>{};
  static final _deckCache = <Deck, List<DictEntry>>{};
  static final byPos = <String, List<DictEntry>>{};
  static List<DictEntry> phrases = const [];

  /// 字典 3 MB，放到背景執行緒解析，開 App 時畫面才不會卡住
  static Future<void> load() async {
    final json = await rootBundle.loadString('assets/words.json');
    await ContentPatch.load();
    setEntries(await compute(_parsePatched, (json, ContentPatch.entries)));
  }

  static void loadFromJson(String json) => setEntries(_parse(json));

  static void setEntries(List<DictEntry> list) {
    all = list;
    _index.clear();
    _byMeaning.clear();
    _byLevel.clear();
    _deckCache.clear();
    byPos.clear();
    for (final e in list) {
      _index.putIfAbsent(e.w.toLowerCase(), () => e);
      for (final z in e.zh) {
        (_byMeaning[z] ??= []).add(e);
      }
      (_byLevel[e.lv] ??= []).add(e);
      if (e.zh.isNotEmpty) (byPos[e.pos] ??= []).add(e);
    }
    for (final e in list) {
      for (final a in e.alt) {
        _index.putIfAbsent(a.toLowerCase(), () => e);
      }
    }
    phrases = list.where((e) => e.w.contains(' ') && e.zh.isNotEmpty).toList();
  }

  static List<DictEntry> entriesOfLevel(String level) =>
      _byLevel[level] ?? const [];
  static List<DictEntry> entriesOfDeck(Deck d) =>
      _deckCache.putIfAbsent(d, () => all.where(d.contains).toList());

  static final _edges = RegExp(r"^[\s\p{P}]+|[\s\p{P}]+$", unicode: true);

  static String? _allMeanings;

  /// 掃描單字表時讀錯一個字的意思，用字典裡同一個字的意思修回來（和 iOS 的 repairMisread 一樣）
  static List<String> repairMisread(List<String> meanings, String term) {
    final e = lookup(term);
    if (e == null || e.w != term.toLowerCase()) return meanings;
    final all = _allMeanings ??= [for (final d in _index.values) ...d.zh]
        .join('|');
    final out = <String>[];
    for (final raw in meanings) {
      for (final part in e.zh.contains(raw) ? [raw] : raw.split('、')) {
        var m = part.trim();
        if (m.isEmpty) continue;
        // 開頭的註記（例如「(明令)」）留著，只比後面的字
        final note = RegExp(r'^[(（][^)）]*[)）]\s*').stringMatch(m) ?? '';
        m = m.substring(note.length);
        final core = m.runes.toList();
        if (core.length >= 2 && !e.zh.contains(m) && !all.contains(m)) {
          for (final z in e.zh) {
            final a = z.runes.toList();
            if (a.length != core.length) continue;
            var diff = 0;
            for (var k = 0; k < a.length; k++) {
              if (a[k] != core[k]) diff++;
            }
            if (diff == 1) {
              m = z;
              break;
            }
          }
        }
        if (!out.contains('$note$m')) out.add('$note$m');
      }
    }
    return out;
  }

  static DictEntry? lookup(String term) {
    final t = term.toLowerCase().replaceAll("'", '’').replaceAll(_edges, '');
    final hit = _index[t] ?? _index[t.replaceAll('’', "'")];
    if (hit != null) return hit;
    final base = _irregular[t];
    if (base != null && _index[base] != null) return _index[base];
    if (t.endsWith('ies') || t.endsWith('ied')) {
      final e = _index['${t.substring(0, t.length - 3)}y'];
      if (e != null) return e;
    }
    for (final suffix in const [
      's',
      'es',
      'ed',
      'd',
      'ing',
      'ly',
      'er',
      'est',
    ]) {
      if (!t.endsWith(suffix) || t.length <= suffix.length + 2) continue;
      final stem = t.substring(0, t.length - suffix.length);
      final e = _index[stem] ?? _index['${stem}e'];
      if (e != null) return e;
      if (stem.length >= 2 && stem[stem.length - 1] == stem[stem.length - 2]) {
        final doubled =
            _index[stem.substring(0, stem.length - 1)]; // stopped, running
        if (doubled != null) return doubled;
      }
    }
    // heavily、gently、automatically、easier、busiest：只接受原形是形容詞的，supplier、skier 才不會變成 supply、sky
    for (final base in [
      if (t.endsWith('ly')) '${t.substring(0, t.length - 1)}e',
      if (t.endsWith('ily')) '${t.substring(0, t.length - 3)}y',
      if (t.endsWith('ally')) t.substring(0, t.length - 4),
      if (t.endsWith('ier')) '${t.substring(0, t.length - 3)}y',
      if (t.endsWith('iest')) '${t.substring(0, t.length - 4)}y',
    ]) {
      final e = _index[base];
      if (e != null && e.pos.contains('adj')) return e;
    }
    return null;
  }

  static bool hasChinese(String s) => s.runes.any((r) => r > 0x2E80);

  /// 查不到的字：內建字裡拼字只差一個字母的那個（給「你是不是要找」用）
  static String? nearSpelling(String term) {
    final t = term.toLowerCase();
    if (t.length < 3 || !RegExp(r'^[a-z]+$').hasMatch(t)) return null;
    for (final e in all) {
      final w = e.w.toLowerCase();
      if (w != t && (w.length - t.length).abs() <= 1 && _withinOneEdit(w, t)) {
        return e.w;
      }
    }
    return null;
  }

  static bool _withinOneEdit(String a, String b) {
    var i = 0, j = 0, edits = 0;
    while (i < a.length && j < b.length) {
      if (a[i] == b[j]) {
        i++;
        j++;
        continue;
      }
      edits++;
      if (edits > 1) return false;
      if (a.length > b.length) {
        i++;
      } else if (a.length < b.length) {
        j++;
      } else {
        i++;
        j++;
      }
    }
    edits += (a.length - i) + (b.length - j);
    return edits <= 1;
  }

  static List<DictEntry> suggestions(String query, {int limit = 8}) {
    final q = query.toLowerCase().trim();
    if (q.isEmpty) return const [];
    if (hasChinese(q)) {
      final exact = all
          .where((e) => e.zh.any((z) => z == q || z == '$q的'))
          .toList();
      final seen = exact.toSet();
      final partial = all.where(
        (e) => !seen.contains(e) && e.zh.any((z) => z.contains(q)),
      );
      return [...exact, ...partial].take(limit).toList();
    }
    final prefix = all.where((e) => e.w.toLowerCase().startsWith(q)).toList()
      ..sort((a, b) => a.w.length.compareTo(b.w.length));
    final inner = all.where((e) {
      final w = e.w.toLowerCase();
      return !w.startsWith(q) && w.contains(q);
    });
    return [...prefix, ...inner].take(limit).toList();
  }

  /// 同義字：中文意思相同的字，詞性相同的排前面
  static List<DictEntry> synonyms(
    String term,
    List<String> meanings,
    String pos, {
    int limit = 4,
  }) {
    final tags = posTagsOf(pos).toSet();
    final score = <DictEntry, int>{};
    for (final z in meanings) {
      for (final e in _byMeaning[z] ?? const <DictEntry>[]) {
        if (e.w != term) score[e] = (score[e] ?? 0) + 1;
      }
    }
    final list = score.keys.toList()
      ..sort((a, b) {
        final pa = tags.intersection(a.posTags.toSet()).isEmpty ? 0 : 1;
        final pb = tags.intersection(b.posTags.toSet()).isEmpty ? 0 : 1;
        if (pa != pb) return pb - pa;
        if (score[a] != score[b]) return score[b]! - score[a]!;
        return a.w.compareTo(b.w);
      });
    return list.take(limit).toList();
  }

  /// 相似字詞：先用預先算好的清單，沒有才找中文意思相同的字
  /// 大考的難度順序；其他字表放在它們的字通常落在的位置
  static int levelRank(String lv) => switch (lv) {
    '國中小' => 0,
    '多益' => 4,
    '托福' || '雅思' => 6,
    _ => int.tryParse(lv) ?? 3,
  };

  /// b 有多像 a 在大考裡的錯誤選項：程度相同，再來是開頭或結尾一樣（impress / improve、attention / addition）、長度相近
  static double examScore(String a, int aLevel, String b, int bLevel) {
    final x = a.toLowerCase(), y = b.toLowerCase();
    var head = 0;
    while (head < x.length && head < y.length && x[head] == y[head]) {
      head++;
    }
    var tail = 0;
    while (tail < x.length &&
        tail < y.length &&
        x[x.length - 1 - tail] == y[y.length - 1 - tail]) {
      tail++;
    }
    var s = -(aLevel - bLevel).abs() * 1.5;
    if (head >= 3) {
      s += 2;
    } else if (head == 2) {
      s += 0.5;
    }
    if (tail >= 3) s += 1.5;
    if ((x.length - y.length).abs() <= 2) s += 1;
    return s;
  }

  /// 同詞性的單字，照像不像大考錯誤選項排好，最像的在前；加一點隨機，才不會每次都是同三個。只抽樣算，不算全部一萬字
  static List<DictEntry> examLike(
    String term,
    String pos,
    Random rng, {
    int count = 12,
  }) {
    final me = lookup(term),
        t = term.toLowerCase(),
        rank = levelRank(me?.lv ?? '3');
    // 近義字（reluctant / loath）會變成第二個正確答案
    final near = (me?.sim ?? const <String>[]).toSet();
    var pool = (byPos[pos] ?? const <DictEntry>[])
        .where(
          (e) =>
              e.w != t &&
              !e.w.contains(' ') &&
              (levelRank(e.lv) - rank).abs() <= 1 &&
              !near.contains(e.w) &&
              !e.sim.contains(t),
        )
        .toList();
    if (pool.length > 400) pool = (pool..shuffle(rng)).take(400).toList();
    final scored = [
      for (final e in pool)
        (
          e,
          examScore(term, rank, e.w, levelRank(e.lv)) + rng.nextDouble() * 1.5,
        ),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final x in scored.take(count)) x.$1];
  }

  static List<DictEntry> similar(
    String term,
    List<String> meanings,
    String pos, {
    int limit = 3,
  }) {
    final listed = (lookup(term)?.sim ?? const <String>[])
        .map(lookup)
        .whereType<DictEntry>()
        .where((e) => e.w.toLowerCase() != term.toLowerCase())
        .toList();
    return (listed.isEmpty
            ? synonyms(term, meanings, pos, limit: limit)
            : listed)
        .take(limit)
        .toList();
  }

  static const _meaningStop = {
    '的',
    '地',
    '得',
    '之',
    '一',
    '不',
    '人',
    '事',
    '物',
    '者',
    '使',
    '於',
    '為',
    '在',
    '了',
    '有',
    '與',
    '和',
    '或',
    '到',
    '著',
    '…',
    '(',
    ')',
    '（',
    '）',
    ' ',
    '、',
    '，',
    '；',
  };

  /// 同義字的中文要對到「這個字」的意思，不能一律拿第一個（calibre 的 ability 要顯示「才幹」不是「口徑」）
  static String matchingMeaning(DictEntry candidate, List<String> meanings) {
    if (candidate.zh.isEmpty) return '';
    final first = candidate.zh.first;
    if (meanings.isEmpty) return first;
    String strip(String s) =>
        s.replaceAll(RegExp(r'[（(][^）)]*[）)]'), '').trim();
    final targets = [
      for (final m in meanings)
        if (strip(m).isNotEmpty) strip(m),
    ];
    final cands = [for (final z in candidate.zh) (raw: z, clean: strip(z))];
    // 1. 完全相同（先看被查字的第一個意思）
    for (final t in targets) {
      for (final c in cands) {
        if (c.clean == t) return c.raw;
      }
    }
    // 2. 互相包含，或有共同的中文字
    var bestScore = 0;
    var bestText = first;
    for (final c in cands) {
      if (c.clean.isEmpty) continue;
      final cChars = c.clean.split('').toSet().difference(_meaningStop);
      var score = 0;
      for (var ti = 0; ti < targets.length; ti++) {
        final t = targets[ti];
        int s;
        if (c.clean.length >= 2 &&
            t.length >= 2 &&
            (c.clean.contains(t) || t.contains(c.clean))) {
          s = 100 - ti;
        } else {
          final shared = cChars
              .intersection(t.split('').toSet().difference(_meaningStop))
              .length;
          s = shared > 0 ? shared * 10 - ti : 0;
        }
        if (s > score) score = s;
      }
      if (score > bestScore) {
        bestScore = score;
        bestText = c.raw;
      }
    }
    return bestText;
  }

  static const _irregular = {
    'went': 'go',
    'gone': 'go',
    'was': 'be',
    'were': 'be',
    'been': 'be',
    'is': 'be',
    'are': 'be',
    'had': 'have',
    'has': 'have',
    'did': 'do',
    'does': 'do',
    'done': 'do',
    'made': 'make',
    'said': 'say',
    'took': 'take',
    'taken': 'take',
    'came': 'come',
    'saw': 'see',
    'seen': 'see',
    'got': 'get',
    'gotten': 'get',
    'gave': 'give',
    'given': 'give',
    'knew': 'know',
    'known': 'know',
    'thought': 'think',
    'told': 'tell',
    'found': 'find',
    'left': 'leave',
    'felt': 'feel',
    'brought': 'bring',
    'bought': 'buy',
    'began': 'begin',
    'begun': 'begin',
    'kept': 'keep',
    'held': 'hold',
    'wrote': 'write',
    'written': 'write',
    'stood': 'stand',
    'heard': 'hear',
    'meant': 'mean',
    'met': 'meet',
    'ran': 'run',
    'paid': 'pay',
    'sat': 'sit',
    'spoke': 'speak',
    'spoken': 'speak',
    'led': 'lead',
    'grew': 'grow',
    'grown': 'grow',
    'lost': 'lose',
    'fell': 'fall',
    'fallen': 'fall',
    'sent': 'send',
    'built': 'build',
    'understood': 'understand',
    'drew': 'draw',
    'broke': 'break',
    'broken': 'break',
    'spent': 'spend',
    'rose': 'rise',
    'drove': 'drive',
    'driven': 'drive',
    'ate': 'eat',
    'eaten': 'eat',
    'chose': 'choose',
    'chosen': 'choose',
    'wore': 'wear',
    'worn': 'wear',
    'children': 'child',
    'men': 'man',
    'women': 'woman',
    'people': 'person',
    'feet': 'foot',
    'teeth': 'tooth',
    'mice': 'mouse',
    'better': 'good',
    'best': 'good',
    'worse': 'bad',
    'worst': 'bad',
    'taught': 'teach',
    'caught': 'catch',
    'fought': 'fight',
    'flew': 'fly',
    'slept': 'sleep',
    'threw': 'throw',
    'thrown': 'throw',
    'sold': 'sell',
    'won': 'win',
    'sang': 'sing',
    'swam': 'swim',
    'drank': 'drink',
    'lives': 'life',
    'leaves': 'leaf',
    'wives': 'wife',
    'knives': 'knife',
    'halves': 'half',
    'shelves': 'shelf',
    'wolves': 'wolf',
    'thieves': 'thief',
    'loaves': 'loaf',
    'geese': 'goose',
    'data': 'datum',
    'criteria': 'criterion',
    'phenomena': 'phenomenon',
    'analyses': 'analysis',
    'crises': 'crisis',
    'hid': 'hide',
    'hidden': 'hide',
    'lay': 'lie',
    'lain': 'lie',
    'laid': 'lay',
    'rode': 'ride',
    'ridden': 'ride',
    'shook': 'shake',
    'shaken': 'shake',
    'stole': 'steal',
    'stolen': 'steal',
    'struck': 'strike',
    'swore': 'swear',
    'sworn': 'swear',
    'tore': 'tear',
    'torn': 'tear',
    'woke': 'wake',
    'woken': 'wake',
    'wove': 'weave',
    'bent': 'bend',
    'bled': 'bleed',
    'bred': 'breed',
    'dealt': 'deal',
    'dug': 'dig',
    'fed': 'feed',
    'fled': 'flee',
    'hung': 'hang',
    'lent': 'lend',
    'lit': 'light',
    'sought': 'seek',
    'shot': 'shoot',
    'slid': 'slide',
    'spun': 'spin',
    'stuck': 'stick',
    'stung': 'sting',
    'swept': 'sweep',
    'swung': 'swing',
    'wept': 'weep',
    'wound': 'wind',
    'arose': 'arise',
    'arisen': 'arise',
    'forgot': 'forget',
    'forgotten': 'forget',
    'forgave': 'forgive',
    'forgiven': 'forgive',
    'froze': 'freeze',
    'frozen': 'freeze',
    'mistook': 'mistake',
    'mistaken': 'mistake',
    'overcame': 'overcome',
    'withdrew': 'withdraw',
    'withdrawn': 'withdraw',
    'became': 'become',
    'goes': 'go',
    'lying': 'lie',
    'drawn': 'draw',
    'aging': 'age',
    'ageing': 'age',
    'using': 'use',
    'rang': 'ring',
    'rung': 'ring',
    'sank': 'sink',
    'sunk': 'sink',
    'rebuilt': 'rebuild',
    'swollen': 'swell',
    'blew': 'blow',
    'blown': 'blow',
    'woven': 'weave',
    'shown': 'show',
    'crept': 'creep',
    'risen': 'rise',
    'going': 'go',
    'doing': 'do',
    'clung': 'cling',
    'misled': 'mislead',
    'forbidden': 'forbid',
    'forbade': 'forbid',
    'beaten': 'beat',
    'bitten': 'bite',
    'dying': 'die',
    'burnt': 'burn',
    'knelt': 'kneel',
    'oxen': 'ox',
    'fishermen': 'fisherman',
    'shone': 'shine',
    'flung': 'fling',
    'fully': 'full',
    'tying': 'tie',
    'overthrew': 'overthrow',
    'overthrown': 'overthrow',
    'undertook': 'undertake',
    'undertaken': 'undertake',
    'underwent': 'undergo',
    'undergone': 'undergo',
    'foresaw': 'foresee',
    'outgrew': 'outgrow',
    'stank': 'stink',
    'shrank': 'shrink',
    'shrunk': 'shrink',
    'sprang': 'spring',
    'sprung': 'spring',
    'strode': 'stride',
    'trodden': 'tread',
    'trod': 'tread',
    'wrung': 'wring',
    'spilt': 'spill',
    'spelt': 'spell',
    'learnt': 'learn',
    'leapt': 'leap',
    'leant': 'lean',
    'dreamt': 'dream',
    'flown': 'fly',
    'sung': 'sing',
    'swum': 'swim',
    'begot': 'beget',
    'scarves': 'scarf',
    'wharves': 'wharf',
    'selves': 'self',
    'hypotheses': 'hypothesis',
    'diagnoses': 'diagnosis',
    'theses': 'thesis',
    'oases': 'oasis',
    'fungi': 'fungus',
    'cacti': 'cactus',
    'nuclei': 'nucleus',
    'stimuli': 'stimulus',
    'firemen': 'fireman',
    'policemen': 'policeman',
    'businessmen': 'businessman',
    'salesmen': 'salesman',
    'worshipped': 'worship',
    'travelled': 'travel',
    'travelling': 'travel',
    'picnicking': 'picnic',
    'panicked': 'panic',
    'mimicked': 'mimic',
    'craftsmen': 'craftsman',
    'grandchildren': 'grandchild',
    'bookshelves': 'bookshelf',
    'passersby': 'passerby',
    'hooves': 'hoof',
  };
}
