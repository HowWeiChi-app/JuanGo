import 'dart:io' show HttpDate;

/// 手機時鐘和伺服器時鐘差多少。雲端每次回應的 Date 標頭是伺服器時間（精確到秒），
/// 用它算出差值；刪除紀錄和進度重設的時間都換成伺服器時間，時鐘快慢不準的手機也能正確比先後。
/// 還沒連過雲端時差值是 0，行為和以前一樣。
class ServerClock {
  ServerClock._();

  /// 伺服器時間 − 手機時間
  static Duration offset = Duration.zero;

  /// 從回應的 Date 標頭（HTTP 日期格式）更新差值；格式不對就不動
  static void observe(String? dateHeader) {
    if (dateHeader == null || dateHeader.isEmpty) return;
    final DateTime server;
    try {
      server = HttpDate.parse(dateHeader).toUtc();
    } on Exception {
      // HttpDate.parse throws HttpException for anything that is not an HTTP date
      return;
    }
    offset = server.difference(DateTime.now().toUtc());
  }

  /// 現在（伺服器時間基準）
  static DateTime now() => DateTime.now().add(offset);
}
