import 'package:material_ui/material_ui.dart';

import 'friends.dart';
import 'models.dart';
import 'story_card.dart';
import 'widgets.dart';

bool _busy = false;

/// 按一下就把成就圖送進 Instagram 限時動態的編輯畫面，不經過預覽或存圖（iOS 的 shareAchievementToStory）
Future<void> shareAchievementToStory(BuildContext context, Stats stats) async {
  if (_busy) return;
  _busy = true;
  try {
    final f = await renderStory(
      context,
      AchievementCard(stats),
      'juango-achievement',
    );
    if (context.mounted) await sendToStory(context, f);
  } catch (_) {
    if (context.mounted) await showAlert(context, '無法分享');
  } finally {
    _busy = false;
  }
}
