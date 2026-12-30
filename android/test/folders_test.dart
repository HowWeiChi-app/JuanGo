import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/folders.dart';
import 'package:juango/models.dart';
import 'package:juango/store.dart';

import 'harness.dart';

void main() {
  setUpAll(setUpData);
  setUp(() async {
    await resetState(onboarded: true);
    seedWords();
  });

  test('放進資料夾、改名、解散，清單和單字都留著', () {
    final s = AppStore.shared;
    final a = s.createList('甲'), b = s.createList('乙');
    s.file(s.words.first, a);
    s.saveFolder(null, '期中', {a.id, b.id});
    expect(s.folderNames, ['期中']);
    s.saveFolder('期中', '期末', {a.id});
    expect(s.listsInFolder('期末'), [a]);
    expect(b.folder, '');
    s.dissolveFolder('期末');
    expect(s.folderNames, isEmpty);
    expect(a.folder, '');
    expect(s.wordsIn(a).length, 1);
  });

  test('資料夾裡可以再放資料夾：搬移、改名、解散，裡面的東西跟著走', () {
    final s = AppStore.shared;
    s.createFolder('高一');
    s.createFolder('高一/英文/第10課');
    s.createFolder('高一/英文/第2課');
    final a = s.createList('甲', folder: '高一/英文');
    expect(s.folderNames, ['高一', '高一/英文', '高一/英文/第2課', '高一/英文/第10課']);
    expect(s.foldersIn(''), ['高一']);
    expect(s.folderCount('高一/英文'), 3);
    // 不能搬進自己裡面，那一層有同名的也不行
    expect(s.canMoveFolder('高一', '高一/英文'), isFalse);
    s.moveFolder('高一', '高一/英文/高一');
    expect(s.folderNames.length, 4);
    s.createFolder('英文');
    expect(s.canMoveFolder('高一/英文', ''), isFalse);
    // 改名、搬移
    s.moveFolder('高一/英文', '高二/英文');
    expect(a.folder, '高二/英文');
    expect(s.folderNames, containsAll(['高一', '高二/英文/第2課']));
    expect(s.folderNames, isNot(contains('高一/英文/第2課')));
    // 清單刪掉後資料夾還在；解散時裡面的移到上一層
    final b = s.createList('乙', folder: '高二/英文/第2課');
    s.dissolveFolder('高二/英文');
    expect([a.folder, b.folder], ['高二', '高二/第2課']);
    s.deleteList(b);
    expect(s.folderNames, contains('高二/第2課'));
    expect(FolderPath.clean(' 1/2 班 '), '1／2 班');
  });

  test('空資料夾也會同步；別台解散的這裡也會不見', () async {
    final s = AppStore.shared;
    s.createFolder('高一/英文');
    final sent = s.fullBackup();
    s.dissolveFolder('高一/英文');
    final gone = s.fullBackup();
    await resetState(onboarded: true);
    final other = AppStore.shared;
    other.restore(AppStore.parseMap(sent), settings: false);
    expect(other.folderNames, ['高一', '高一/英文']);
    other.restore(AppStore.parseMap(gone), settings: false, sync: true);
    expect(other.folderNames, ['高一']);
  });

  test('資料夾跟著備份走，較新的選擇贏', () {
    final s = AppStore.shared;
    final a = s.createList('甲');
    Map<String, dynamic> list() => (s.fullBackup()['lists'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((l) => l['name'] == '甲');
    expect(list().containsKey('folder'), isFalse);
    s.moveToFolder(a, '期中');
    expect(list()['folder'], '期中');
    expect(list()['folderAt'], isNotNull);
    s.moveToFolder(a, '');
    expect(list()['folder'], '');
  });

  test('改名記成舊的沒了、新的出現，單字還在', () {
    final s = AppStore.shared;
    final a = s.createList('甲');
    s.file(s.words.first, a);
    s.renameList(a, ' 丙 ');
    expect(a.name, '丙');
    expect(s.wordsIn(a).length, 1);
    expect(s.changes.values.any((c) => c.list == '甲' && !c.on), isTrue);
    expect(s.changes.values.any((c) => c.list == '丙' && c.on), isTrue);
    s.renameList(a, '喜歡');
    expect(a.name, '丙');
  });

  testWidgets('資料夾頁', (t) async {
    final s = AppStore.shared;
    s.moveToFolder(s.createList('甲'), '期中');
    await t.pumpWidget(const MaterialApp(home: FolderPage('期中')));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('甲'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  });
}
