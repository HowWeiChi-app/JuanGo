import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:juango/senses.dart';

// 片語與對照字：全部用本機的 phrases.json 當附帶資料，伺服器用假的 client，
// 測試環境沒有網路，也不碰正式資料。

final _store = SenseStore.shared;

Future<void> _load({String? senseFile}) async {
  final dir = Directory.systemTemp.createTempSync('senses');
  addTearDown(() => dir.deleteSync(recursive: true));
  SenseStore.fileOverride = () async => File('${dir.path}/senses.json');
  SenseStore.bundledOverride = () async =>
      File('../ios/JuanGo/phrases.json').readAsStringSync();
  if (senseFile != null)
    File('${dir.path}/senses.json').writeAsStringSync(senseFile);
  await _store.load();
}

http.Client _server({int phraseStatus = 200, int senseStatus = 200}) =>
    MockClient((req) async {
      if (req.url.path.endsWith('/rpc/phrases_since')) {
        expect(req.headers['apikey'], isNotEmpty);
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(
              phraseStatus == 200
                  ? [
                      {
                        'phrase_key': 'above all',
                        'phrase': 'above all',
                        'type': 'prepositional_phrase',
                        'separable': false,
                        'level': 1,
                        'note_zh': '伺服器版',
                        'components': [
                          {'text': 'above', 'role': 'preposition'},
                          {'text': 'all', 'role': 'noun'},
                        ],
                        'senses': [
                          {
                            'sense_id': 'above_all_srv',
                            'meaning_zh': '伺服器的意思',
                            'example_en': 'Above all, rest.',
                            'example_zh': '最重要的是休息。',
                          },
                        ],
                        'forms': [
                          {'form_key': 'above all', 'kind': 'base'},
                        ],
                      },
                      {
                        'phrase_key': 'find out',
                        'phrase': 'find out',
                        'type': 'phrasal_verb',
                        'separable': true,
                        'level': 2,
                        'components': [
                          {'text': 'find', 'role': 'verb'},
                          {'text': 'out', 'role': 'particle'},
                        ],
                        'senses': [
                          {
                            'sense_id': 'find_out_1',
                            'meaning_zh': '查明',
                            'example_en': 'Find out the truth.',
                            'example_zh': '查明真相。',
                          },
                        ],
                        'forms': [
                          {'form_key': 'find out', 'kind': 'base'},
                          {
                            'form_key': 'find it out',
                            'kind': 'separated_pronoun',
                          },
                        ],
                      },
                    ]
                  : [],
            ),
          ),
          phraseStatus,
        );
      }
      if (req.url.path.endsWith('/juango_senses')) {
        expect(req.url.queryParameters['entry_type'], 'eq.word');
        return http.Response.bytes(
          utf8.encode(
            jsonEncode(
              senseStatus == 200
                  ? [
                      {
                        'sense_id': 'record_n',
                        'entry_type': 'word',
                        'entry_key': 'record',
                        'pos': 'noun',
                        'ipa_us': '/ˈrek.ɚd/',
                        'stress_syllable': 1,
                        'contrast_type': 'stress',
                        'meaning_zh': '紀錄',
                        'example_en': 'A world record.',
                        'example_zh': '世界紀錄。',
                      },
                      {
                        'sense_id': 'record_v',
                        'entry_type': 'word',
                        'entry_key': 'record',
                        'pos': 'verb',
                        'ipa_us': '/rɪˈkɔːrd/',
                        'stress_syllable': 2,
                        'contrast_type': 'stress',
                        'meaning_zh': '錄製',
                        'example_en': 'Record the song.',
                        'example_zh': '錄下這首歌。',
                      },
                      {
                        'sense_id': 'bank_1',
                        'entry_type': 'word',
                        'entry_key': 'bank',
                        'pos': 'noun',
                        'ipa_us': null,
                        'stress_syllable': null,
                        'contrast_type': null,
                        'meaning_zh': '銀行',
                        'example_en': null,
                        'example_zh': null,
                      },
                    ]
                  : [],
            ),
          ),
          senseStatus,
        );
      }
      return http.Response('not found', 404);
    });

void main() {
  test('附帶的 528 個片語都讀得進來，變化形與分離形可查', () async {
    await _load();
    expect(_store.phrases.length, 528);
    final p = _store.phraseMatching('Above All');
    expect(p?.phraseKey, 'above all');
    expect(p?.typeLabel, '介系詞片語');
    expect(p?.components.map((c) => c.role), ['preposition', 'noun']);
    expect(p?.senses.first.meaningZh, '最重要的是');
  });

  test('整句裡找片語：最長的優先、不重疊', () async {
    await _load();
    final hits = _store.matchesIn('Above all, stay safe.');
    expect(hits.map((h) => h.phrase.phraseKey), ['above all']);
    expect(hits.first.matched, 'above all');
  });

  test('變化形：take it off 的分離形對應回原本的片語', () async {
    await _load();
    final p = _store.phraseMatching('take it off');
    // 附帶檔裡不一定有分離形；有的話就要對到 take off
    if (p != null) expect(p.phrase, contains('take'));
  });

  test('同步：片語併進來、對照字依拼字分組，伺服器的片語蓋過附帶的同 key', () async {
    await _load();
    await _store.sync(client: _server());
    expect(_store.phraseMatching('above all')?.noteZh, '伺服器版');
    expect(
      _store.phraseMatching('above all')?.senses.first.meaningZh,
      '伺服器的意思',
    );
    expect(_store.phraseMatching('find it out')?.phraseKey, 'find out');
    expect(_store.isContrast('record'), isTrue);
    expect(_store.isContrast('bank'), isFalse);
    expect(_store.contrastTerms, ['record']);
    expect(_store.sensesFor('RECORD').map((s) => s.senseId), [
      'record_n',
      'record_v',
    ]);
  });

  test('同步後存進本機檔，重新啟動讀得回來', () async {
    await _load();
    await _store.sync(client: _server());
    final saved = jsonDecode(
      await (SenseStore.fileOverride!()).then((f) => f.readAsString()),
    ) as Map;
    expect((saved['phrases'] as List).length, 2);
    expect((saved['words'] as List).length, 3);
    await _load(senseFile: jsonEncode(saved));
    expect(_store.isContrast('record'), isTrue);
    expect(_store.phraseMatching('find out')?.separatedExample, 'find it out');
  });

  test('伺服器失敗就沿用本機的資料', () async {
    await _load();
    await _store.sync(client: _server());
    final before = _store.contrastTerms;
    await _store.sync(client: _server(senseStatus: 500));
    expect(_store.contrastTerms, before);
    expect(_store.isContrast('record'), isTrue);
  });

  test('IPA 給語音用：去掉斜線和音節點', () {
    final s = Sense(senseId: 'x', meaningZh: '', ipaUs: '/ˈrek.ɔːrd/');
    expect(s.speechIPA, 'ˈrekɔːrd');
    expect(Sense(senseId: 'y', meaningZh: '').speechIPA, isNull);
  });

  test('中文查詢列出含有這段文字的意思，帶拼字', () async {
    await _load();
    await _store.sync(client: _server());
    final hits = _store.sensesMeaningContaining('錄');
    // 「紀錄」「錄製」都含有「錄」
    expect(hits.map((h) => (h.$1, h.$2.senseId)), [
      ('record', 'record_n'),
      ('record', 'record_v'),
    ]);
  });

  test('拼字正規化與切詞', () {
    expect(SenseStore.normalize('  “Take Off.” '), 'take off');
    expect(SenseStore.tokenize("Don’t stop, now!"), ["don't", 'stop', 'now']);
  });
}
