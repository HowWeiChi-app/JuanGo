import 'package:flutter_test/flutter_test.dart';
import 'package:juango/content_patch.dart';

void main() {
  test('只換還是舊版的欄位，新字直接加', () {
    final list = <dynamic>[
      {'w': 'a', 'ex': 'old', 'zh': ['一']},
      {'w': 'b', 'ex': 'newer app', 'zh': ['二']},
    ];
    ContentPatch.apply(list, [
      {'w': 'a', 'set': {'ex': 'new', 'zh': ['壹']}, 'was': {'ex': ['old'], 'zh': [['一']]}},
      {'w': 'b', 'set': {'ex': 'new'}, 'was': {'ex': ['old']}},
      {'w': 'c', 'set': {'zh': ['三']}},
    ]);
    expect(list[0]['ex'], 'new');
    expect(list[0]['zh'], ['壹']);
    expect(list[1]['ex'], 'newer app');
    expect(list[2]['w'], 'c');
  });

  test('考古題：rev 比較新才換，新年份直接加', () {
    final list = <dynamic>[
      {'year': 114, 'rev': 2, 'title': 'app'},
    ];
    ContentPatch.applyExams(list, [
      {'year': 114, 'rev': 1, 'title': 'old'},
      {'year': 115, 'rev': 1, 'title': 'new'},
    ]);
    expect(list.map((e) => e['title']), ['new', 'app']);
  });
}
