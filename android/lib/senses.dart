import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'cloud.dart' show CloudConfig;

// 對照字與片語的資料（iOS：Senses.swift）。
// 內容表公開可讀，未登入也拿得到；App 存在本機檔案，離線也能查，
// 每 6 小時或啟動時再向伺服器要新的。片語另外隨 App 附 assets/phrases.json。

/// 一個意思。同一拼字的對照字有兩筆（record_n、record_v），靠 senseId 分辨。
class Sense {
  Sense({
    required this.senseId,
    this.entryKey,
    this.pos,
    this.ipaUs,
    this.stressSyllable,
    this.contrastType,
    required this.meaningZh,
    this.exampleEn,
    this.exampleZh,
  });

  final String senseId;
  final String? entryKey;
  final String? pos;
  final String? ipaUs;
  final int? stressSyllable;

  /// "stress"：重音不同；"vowel"：母音不同
  final String? contrastType;
  final String meaningZh;
  final String? exampleEn;
  final String? exampleZh;

  /// 伺服器的欄位（蛇形）
  factory Sense.fromRow(Map<String, dynamic> j) => Sense(
    senseId: j['sense_id'] as String,
    entryKey: j['entry_key'] as String?,
    pos: j['pos'] as String?,
    ipaUs: j['ipa_us'] as String?,
    stressSyllable: (j['stress_syllable'] as num?)?.toInt(),
    contrastType: j['contrast_type'] as String?,
    meaningZh: j['meaning_zh'] as String? ?? '',
    exampleEn: j['example_en'] as String?,
    exampleZh: j['example_zh'] as String?,
  );

  /// 本機檔與附帶檔的欄位（駝峰）
  factory Sense.fromJson(Map<String, dynamic> j) => Sense(
    senseId: j['senseId'] as String,
    entryKey: j['entryKey'] as String?,
    pos: j['pos'] as String?,
    ipaUs: j['ipaUs'] as String?,
    stressSyllable: (j['stressSyllable'] as num?)?.toInt(),
    contrastType: j['contrastType'] as String?,
    meaningZh: j['meaningZh'] as String? ?? '',
    exampleEn: j['exampleEn'] as String?,
    exampleZh: j['exampleZh'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'senseId': senseId,
    'entryKey': entryKey,
    'pos': pos,
    'ipaUs': ipaUs,
    'stressSyllable': stressSyllable,
    'contrastType': contrastType,
    'meaningZh': meaningZh,
    'exampleEn': exampleEn,
    'exampleZh': exampleZh,
  };

  /// IPA 給語音用：去掉斜線和音節點，例如 /ˈrek.ɔːrd/ → ˈrekɔːrd
  String? get speechIPA {
    final s = ipaUs;
    if (s == null || s.isEmpty) return null;
    final t = s.replaceAll(RegExp(r'[/. ]'), '');
    return t.isEmpty ? null : t;
  }
}

/// 片語的一個成分（角色）
class PhraseComponent {
  const PhraseComponent(this.text, this.role);
  final String text;
  final String role;
}

/// 片語：成分、意思和變化形（take it off 這種分離形也在裡面）
class PhraseEntry {
  PhraseEntry({
    required this.phraseKey,
    required this.phrase,
    required this.type,
    this.separable,
    this.level,
    this.noteZh,
    this.components = const [],
    this.senses = const [],
    this.forms = const [],
  });

  final String phraseKey;
  final String phrase;
  final String type;
  final bool? separable;
  final int? level;
  final String? noteZh;
  final List<PhraseComponent> components;
  final List<Sense> senses;

  /// 變化形：(formKey, kind)
  final List<({String formKey, String? kind})> forms;

  /// 伺服器的欄位（蛇形；components／senses／forms 是 jsonb）
  factory PhraseEntry.fromRow(Map<String, dynamic> j) => PhraseEntry(
    phraseKey: j['phrase_key'] as String,
    phrase: j['phrase'] as String,
    type: j['type'] as String? ?? '',
    separable: j['separable'] as bool?,
    level: (j['level'] as num?)?.toInt(),
    noteZh: j['note_zh'] as String?,
    components: [
      for (final c in (j['components'] as List?) ?? const [])
        PhraseComponent(
          (c as Map)['text'] as String,
          c['role'] as String? ?? '',
        ),
    ],
    senses: [
      for (final s in (j['senses'] as List?) ?? const [])
        Sense.fromRow(s as Map<String, dynamic>),
    ],
    forms: [
      for (final f in (j['forms'] as List?) ?? const [])
        (formKey: (f as Map)['form_key'] as String, kind: f['kind'] as String?),
    ],
  );

  /// 本機檔與附帶檔的欄位（駝峰）
  factory PhraseEntry.fromJson(Map<String, dynamic> j) => PhraseEntry(
    phraseKey: j['phraseKey'] as String,
    phrase: j['phrase'] as String,
    type: j['type'] as String? ?? '',
    separable: j['separable'] as bool?,
    level: (j['level'] as num?)?.toInt(),
    noteZh: j['noteZh'] as String?,
    components: [
      for (final c in (j['components'] as List?) ?? const [])
        PhraseComponent(
          (c as Map)['text'] as String,
          c['role'] as String? ?? '',
        ),
    ],
    senses: [
      for (final s in (j['senses'] as List?) ?? const [])
        Sense.fromJson(s as Map<String, dynamic>),
    ],
    forms: [
      for (final f in (j['forms'] as List?) ?? const [])
        (formKey: (f as Map)['formKey'] as String, kind: f['kind'] as String?),
    ],
  );

  Map<String, dynamic> toJson() => {
    'phraseKey': phraseKey,
    'phrase': phrase,
    'type': type,
    'separable': separable,
    'level': level,
    'noteZh': noteZh,
    'components': [
      for (final c in components) {'text': c.text, 'role': c.role},
    ],
    'senses': [for (final s in senses) s.toJson()],
    'forms': [
      for (final f in forms) {'formKey': f.formKey, 'kind': f.kind},
    ],
  };

  /// 片語類型的中文名稱
  String get typeLabel => switch (type) {
    'phrasal_verb' => '片語動詞',
    'verb_preposition' => '動詞＋介系詞',
    'adjective_preposition' => '形容詞＋介系詞',
    'collocation' => '搭配詞',
    'prepositional_phrase' => '介系詞片語',
    'fixed_expression' => '固定用法',
    _ => '片語',
  };

  /// 分離形的例子：find out → find it out（代名詞放中間）
  String? get separatedExample {
    for (final f in forms) {
      if (f.kind == 'separated_pronoun') return f.formKey;
    }
    return null;
  }

  /// 成分角色的中文名稱
  static String roleLabel(String role) => switch (role) {
    'verb' => '動詞',
    'particle' => '介副詞',
    'preposition' => '介系詞',
    'noun' => '名詞',
    'adjective' => '形容詞',
    'adverb' => '副詞',
    'conjunction' => '連接詞',
    'pair' => '成對',
    _ => role,
  };
}

/// 一段句子裡找到的片語
class PhraseMatch {
  const PhraseMatch(this.phrase, this.matched);
  final PhraseEntry phrase;
  final String matched;
}

/// 片語與對照字的本機資料與查詢。
class SenseStore extends ChangeNotifier {
  SenseStore._();
  static final SenseStore shared = SenseStore._();

  /// 測試用：換掉本機檔的位置（預設是 App 資料夾的 senses.json）
  @visibleForTesting
  static Future<File> Function()? fileOverride;

  /// 測試用：換掉附帶片語的來源（預設讀 assets/phrases.json）
  @visibleForTesting
  static Future<String> Function()? bundledOverride;

  /// phrase_key → 片語（附帶的＋伺服器的，同一個 key 以伺服器為準）
  final Map<String, PhraseEntry> _phraseByKey = {};

  /// 伺服器給的片語；只有這些會存進本機檔案
  Map<String, PhraseEntry> _remote = {};

  /// 附帶的片語（不存檔，所以新版刪掉哪一個，它就真的消失）
  List<PhraseEntry> _bundled = const [];

  /// 小寫拼字 → 這個拼字的所有意思（只有對照字會有兩筆以上）
  final Map<String, List<Sense>> _wordSenses = {};

  /// 小寫變化形 → phrase_key（最長匹配用）
  final Map<String, String> _formIndex = {};

  /// 上次成功同步的時間（給 phrases_since 當 cursor）
  DateTime? _syncedAt;
  bool _syncing = false;

  static const ttl = Duration(hours: 6);

  /// 目前所有片語（給「全部片語」之類的頁面用）
  Iterable<PhraseEntry> get phrases => _phraseByKey.values;

  /// 啟動時呼叫：先讀附帶與本機檔，畫面馬上能用；之後再看要不要同步
  Future<void> load() async {
    _syncedAt = null;
    try {
      _bundled = _parseBundled(
        await (bundledOverride?.call() ??
            rootBundle.loadString('assets/phrases.json')),
      );
    } catch (e) {
      debugPrint('附帶片語讀取失敗：$e');
    }
    try {
      final f = await (fileOverride?.call() ?? _defaultFile());
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        _syncedAt = DateTime.tryParse(j['syncedAt'] as String? ?? '');
        _index(
          phrases: [
            for (final p in (j['phrases'] as List?) ?? const [])
              PhraseEntry.fromJson(p as Map<String, dynamic>),
          ],
          words: [
            for (final s in (j['words'] as List?) ?? const [])
              Sense.fromJson(s as Map<String, dynamic>),
          ],
        );
        return;
      }
    } catch (e) {
      debugPrint('片語本機檔讀取失敗：$e');
    }
    _index(phrases: const [], words: const []);
  }

  /// 超過 6 小時（或還沒有資料）才向伺服器要；失敗就沿用本機的
  void refreshIfNeeded() {
    final fresh =
        _syncedAt != null &&
        DateTime.now().toUtc().difference(_syncedAt!) < ttl &&
        _remote.isNotEmpty;
    if (fresh) return;
    sync();
  }

  Future<void> sync({http.Client? client}) async {
    if (_syncing) return;
    _syncing = true;
    final c = client ?? http.Client();
    try {
      final since = _syncedAt == null
          ? '1970-01-01T00:00:00Z'
          : '${_syncedAt!.toUtc().toIso8601String().split('.').first}Z';
      // 公開內容用公開金鑰抓，未登入的使用者也拿得到
      final pRes = await c.post(
        Uri.parse('${CloudConfig.url}/rest/v1/rpc/phrases_since'),
        headers: _headers,
        body: jsonEncode({'p_since': since}),
      );
      if (pRes.statusCode != 200)
        throw Exception('phrases_since ${pRes.statusCode}');
      final newPhrases = [
        for (final p in jsonDecode(utf8.decode(pRes.bodyBytes)) as List)
          PhraseEntry.fromRow(p as Map<String, dynamic>),
      ];

      final wUri = Uri.parse('${CloudConfig.url}/rest/v1/juango_senses')
          .replace(
            queryParameters: {
              'select': 'sense_id,entry_type,entry_key,pos,ipa_us,stress_syllable,contrast_type,meaning_zh,example_en,example_zh',
              'entry_type': 'eq.word',
              'deleted_at': 'is.null',
              'limit': '5000',
            },
          );
      final wRes = await c.get(wUri, headers: _headers);
      if (wRes.statusCode != 200)
        throw Exception('juango_senses ${wRes.statusCode}');
      final words = [
        for (final s in jsonDecode(utf8.decode(wRes.bodyBytes)) as List)
          Sense.fromRow(s as Map<String, dynamic>),
      ];

      // 增量的片語併進舊的；對照字每次整批取回（只有一百多列）
      final all = Map<String, PhraseEntry>.from(_remote);
      for (final p in newPhrases) {
        all[p.phraseKey] = p;
      }
      _index(phrases: all.values.toList(), words: words);
      _syncedAt = DateTime.now().toUtc();
      await _save();
    } catch (e) {
      // 離線或伺服器忙：下次再試
      debugPrint('片語同步失敗：$e');
    } finally {
      if (client == null) c.close();
      _syncing = false;
    }
  }

  // MARK: 查詢

  /// 這個拼字的意思（不分大小寫）；只有一筆也回傳，呼叫端自己判斷是不是對照字
  List<Sense> sensesFor(String term) =>
      _wordSenses[term.toLowerCase()] ?? const [];

  /// 對照字：同拼字有兩個以上意思
  bool isContrast(String term) => sensesFor(term).length >= 2;

  /// 含有這個單字的片語（成分文字相同）
  List<PhraseEntry> phrasesContaining(String term) {
    final t = term.toLowerCase();
    if (t.isEmpty) return const [];
    final out = _phraseByKey.values
        .where((p) => p.components.any((c) => c.text.toLowerCase() == t))
        .toList();
    out.sort((a, b) {
      final byLevel = (a.level ?? 9).compareTo(b.level ?? 9);
      return byLevel != 0 ? byLevel : a.phrase.compareTo(b.phrase);
    });
    return out;
  }

  /// 查詢字完全等於片語或變化形（take it off → take off）
  PhraseEntry? phraseMatching(String query) {
    final key = _formIndex[normalize(query)];
    return key == null ? null : _phraseByKey[key];
  }

  /// 課本印的片語對應到的內建片語：「run out (of)」「look forward to sth」也找得到
  PhraseMatch? phraseLike(String term) {
    final plain = term.replaceAll(RegExp(r'\([^)]*\)'), ' ').trim();
    for (final t in [term, plain]) {
      if (phraseMatching(t) case final p?) return PhraseMatch(p, t);
    }
    return matchesIn(plain).firstOrNull;
  }

  /// 整句裡找片語：最長的優先，不重疊
  List<PhraseMatch> matchesIn(String sentence) {
    final tokens = tokenize(sentence);
    final out = <PhraseMatch>[];
    var i = 0;
    while (i < tokens.length) {
      var hit = false;
      for (var len = (tokens.length - i).clamp(0, 6); len >= 2; len--) {
        final joined = tokens.sublist(i, i + len).join(' ');
        final key = _formIndex[joined];
        final p = key == null ? null : _phraseByKey[key];
        if (p != null) {
          out.add(PhraseMatch(p, joined));
          i += len;
          hit = true;
          break;
        }
      }
      if (!hit) i++;
    }
    return out;
  }

  /// 中文查詢：列出意思含有這段文字的所有意思（每筆帶拼字）
  List<(String, Sense)> sensesMeaningContaining(
    String query, {
    int limit = 12,
  }) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final out = <(String, Sense)>[];
    final keys = _wordSenses.keys.toList()..sort();
    for (final key in keys) {
      for (final s in _wordSenses[key]!) {
        if (s.meaningZh.contains(q)) out.add((key, s));
      }
      if (out.length >= limit) break;
    }
    return out.take(limit).toList();
  }

  /// 所有意思（干擾項用）
  List<Sense> get allWordSenses => [for (final l in _wordSenses.values) ...l];

  /// 練習用：所有對照字的拼字
  List<String> get contrastTerms =>
      (_wordSenses.entries
          .where((e) => e.value.length >= 2)
          .map((e) => e.key)
          .toList()
        ..sort());

  static String normalize(String s) => s
      .toLowerCase()
      .replaceAll('’', "'")
      .replaceAll(RegExp(r"^[\s\p{P}]+|[\s\p{P}]+$", unicode: true), '');

  static List<String> tokenize(String s) => s
      .toLowerCase()
      .replaceAll('’', "'")
      .split(RegExp(r"[^\p{L}']+", unicode: true))
      .where((t) => t.isNotEmpty)
      .toList();

  // MARK: 內部

  static const _headers = {
    'apikey': CloudConfig.key,
    'Authorization': 'Bearer ${CloudConfig.key}',
    'Content-Type': 'application/json',
  };

  static List<PhraseEntry> _parseBundled(String text) => [
    for (final p in jsonDecode(text) as List)
      PhraseEntry.fromJson(p as Map<String, dynamic>),
  ];

  void _index({
    required List<PhraseEntry> phrases,
    required List<Sense> words,
  }) {
    _remote = {for (final p in phrases) p.phraseKey: p};
    final extra = _bundled.where((p) => !_remote.containsKey(p.phraseKey));
    _phraseByKey
      ..clear()
      ..addAll({for (final p in extra) p.phraseKey: p})
      ..addAll(_remote);

    _wordSenses.clear();
    for (final s in words) {
      (_wordSenses[(s.entryKey ?? '').toLowerCase()] ??= []).add(s);
    }
    for (final l in _wordSenses.values) {
      l.sort((a, b) => a.senseId.compareTo(b.senseId));
    }

    _formIndex.clear();
    // 附帶的先放，伺服器的排後面，變化形撞到時以它為準
    for (final p in [...extra, ...phrases]) {
      _formIndex[normalize(p.phrase)] = p.phraseKey;
      for (final f in p.forms) {
        _formIndex[normalize(f.formKey)] = p.phraseKey;
      }
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final snap = {
      'syncedAt': _syncedAt?.toIso8601String(),
      'phrases': [for (final p in _remote.values) p.toJson()],
      'words': [
        for (final l in _wordSenses.values)
          for (final s in l) s.toJson(),
      ],
    };
    try {
      final f = await (fileOverride?.call() ?? _defaultFile());
      await f.writeAsString(jsonEncode(snap));
    } catch (e) {
      debugPrint('片語本機檔寫入失敗：$e');
    }
  }

  static Future<File> _defaultFile() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return File('${dir.path}/senses.json');
  }
}
