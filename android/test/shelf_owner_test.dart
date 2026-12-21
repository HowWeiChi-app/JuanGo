// 課文書架的帳號歸屬：登出要清空書架，書架上還沒上傳的書登出時不能丟掉。
// 對應 iOS 的 Shelf.reset / syncForSignOut（RLS 會擋別人的書 id）。
import 'package:flutter_test/flutter_test.dart';
import 'package:juango/textbook.dart';

void main() {
  test('reset 清空書架，包括還沒上傳的書', () async {
    final shelf = Shelf.shared..ephemeral = true;
    shelf.books.add(TBBook(id: 'b1', title: '高二英文'));
    expect(shelf.liveBooks, hasLength(1));
    expect(shelf.hasUnsynced, isTrue);

    await shelf.reset();

    expect(shelf.books, isEmpty);
    expect(shelf.lessons, isEmpty);
    expect(shelf.pages, isEmpty);
    expect(shelf.hasUnsynced, isFalse);
  });

  test('沒有未上傳的資料時，登出前的檢查通過', () async {
    final shelf = Shelf.shared..ephemeral = true;
    await shelf.reset();
    shelf.books.add(TBBook(id: 'b2', title: '龍騰', dirty: false));
    expect(shelf.hasUnsynced, isFalse);
  });
}
