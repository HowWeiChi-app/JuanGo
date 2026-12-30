import 'package:flutter_test/flutter_test.dart';
import 'package:juango/content_patch.dart';

void main() {
  test('只換還是舊版的欄位，新字直接加', () {
    final list = <dynamic>[
      {
        'w': 'a',
        'ex': 'old',
        'zh': ['一'],
      },
      {
        'w': 'b',
        'ex': 'newer app',
        'zh': ['二'],
      },
    ];
    ContentPatch.apply(list, [
      {
        'w': 'a',
        'set': {
          'ex': 'new',
          'zh': ['壹'],
        },
        'was': {
          'ex': ['old'],
          'zh': [
            ['一'],
          ],
        },
      },
      {
        'w': 'b',
        'set': {'ex': 'new'},
        'was': {
          'ex': ['old'],
        },
      },
      {
        'w': 'c',
        'set': {
          'zh': ['三'],
        },
      },
    ]);
    expect(list[0]['ex'], 'new');
    expect(list[0]['zh'], ['壹']);
    expect(list[1]['ex'], 'newer app');
    expect(list[2]['w'], 'c');
  });

  test('第二句：原本沒有的補得上，已經不一樣的不動', () {
    final list = <dynamic>[
      {'w': 'a', 'ex': 'one'},
      {'w': 'b', 'ex': 'one', 'ex2': 'newer app'},
      {'w': 'c', 'ex': 'one', 'ex2': 'bad'},
    ];
    ContentPatch.apply(list, [
      {
        'w': 'a',
        'set': {'ex2': 'two'},
        'was': {
          'ex2': [''],
        },
      },
      {
        'w': 'b',
        'set': {'ex2': 'two'},
        'was': {
          'ex2': [''],
        },
      },
      {
        'w': 'c',
        'set': {'ex2': 'good'},
        'was': {
          'ex2': ['bad'],
        },
      },
    ]);
    expect(list.map((e) => e['ex2']), ['two', 'newer app', 'good']);
    expect(list.map((e) => e['ex']), ['one', 'one', 'one']);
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

  test('考古題：同一年的學測和統測不會互相蓋掉', () {
    final list = <dynamic>[
      {'year': 115, 'title': 'gsat'},
      {'exam': 'tve', 'year': 115, 'title': 'tve'},
      {'exam': 'cap', 'year': 115, 'title': 'cap'},
    ];
    ContentPatch.applyExams(list, [
      {'year': 115, 'rev': 1, 'title': 'gsat 2'},
      {'exam': 'cap', 'year': 116, 'title': 'cap 116'},
    ]);
    expect(list.map((e) => e['title']), ['gsat 2', 'tve', 'cap 116', 'cap']);
  });
}
