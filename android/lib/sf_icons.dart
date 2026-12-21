import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

/// iOS 的 SF Symbols 對照表。名稱就是 ios/JuanGo 裡 `LIcon("…")`、`systemName:`、`systemImage:` 用的 SF 名稱。
///
/// Android 沒有 SF Symbols（授權只限 Apple 平台，不能拿來打包進 APK），所以用 CupertinoIcons：
/// 線條粗細、圓角和 SF 最接近，名稱也一樣是 SF 的命名。CupertinoIcons 沒有的符號退回 Material 圓角版，
/// 旁邊的註解標出退回的原因。juango.* 不在這裡：它們是 iOS 的 SVG，用 SymbolIcon／Flame（assets/icons/）。
class SFIcons {
  const SFIcons._();

  // MARK: 導覽、箭頭、操作
  static const chevronRight = CupertinoIcons.chevron_right; // chevron.right
  static const chevronLeft = CupertinoIcons.chevron_left; // chevron.left
  static const chevronRight2 =
      CupertinoIcons.chevron_right_2; // chevron.right.2
  static const chevronUpDown =
      CupertinoIcons.chevron_up_chevron_down; // chevron.up.chevron.down
  static const checkmark = CupertinoIcons.checkmark; // checkmark
  static const checkmarkCircle =
      CupertinoIcons.checkmark_circle; // checkmark.circle
  static const checkmarkCircleFill =
      CupertinoIcons.checkmark_circle_fill; // checkmark.circle.fill
  static const checkmarkSealFill =
      CupertinoIcons.checkmark_seal_fill; // checkmark.seal.fill
  static const xmark = CupertinoIcons.xmark; // xmark
  static const xmarkCircle = CupertinoIcons.xmark_circle; // xmark.circle
  static const xmarkCircleFill =
      CupertinoIcons.xmark_circle_fill; // xmark.circle.fill
  static const plus = CupertinoIcons.plus; // plus
  static const plusCircle = CupertinoIcons.plus_circle; // plus.circle
  static const plusCircleFill =
      CupertinoIcons.plus_circle_fill; // plus.circle.fill
  static const minus = CupertinoIcons.minus; // minus
  static const minusCircleFill =
      CupertinoIcons.minus_circle_fill; // minus.circle.fill
  static const trash = CupertinoIcons.trash; // trash
  static const pencil = CupertinoIcons.pencil; // pencil
  static const squarePencil = CupertinoIcons.square_pencil; // square.and.pencil
  static const ellipsis = CupertinoIcons.ellipsis; // ellipsis
  static const ellipsisCircle =
      CupertinoIcons.ellipsis_circle; // ellipsis.circle
  static const search = CupertinoIcons.search; // magnifyingglass
  static const squareArrowUp =
      CupertinoIcons.square_arrow_up; // square.and.arrow.up
  static const arrowUpRight = CupertinoIcons.arrow_up_right; // arrow.up.right
  static const arrowDownCircleFill =
      CupertinoIcons.arrow_down_circle_fill; // arrow.down.circle.fill
  static const arrowCounterclockwise =
      CupertinoIcons.arrow_counterclockwise; // arrow.counterclockwise
  static const arrowClockwise =
      CupertinoIcons.arrow_clockwise; // arrow.clockwise
  static const arrow2Circlepath =
      CupertinoIcons.arrow_2_circlepath; // arrow.triangle.2.circlepath
  static const arrowUturnLeft =
      CupertinoIcons.arrow_uturn_left; // arrow.uturn.backward
  static const arrowLeftRight =
      CupertinoIcons.arrow_left_right; // arrow.left.arrow.right
  static const arrowUpArrowDown =
      CupertinoIcons.arrow_up_arrow_down; // arrow.up.arrow.down
  static const arrowDownRightArrowUpLeft = CupertinoIcons
      .arrow_down_right_arrow_up_left; // arrow.down.right.and.arrow.up.left
  static const sliderHorizontal3 =
      CupertinoIcons.slider_horizontal_3; // slider.horizontal.3
  static const lineHorizontal3DecreaseCircleFill =
      CupertinoIcons.line_horizontal_3_decrease_circle_fill; // line.3.horizontal.decrease.circle.fill
  static const forwardFill = CupertinoIcons.forward_fill; // forward.fill

  // MARK: 播放、聲音、念
  static const playFill = CupertinoIcons.play_fill; // play.fill
  static const playCircle = CupertinoIcons.play_circle; // play.circle
  static const playCircleFill =
      CupertinoIcons.play_circle_fill; // play.circle.fill
  static const speakerWave2Fill =
      CupertinoIcons.speaker_2_fill; // speaker.wave.2.fill
  static const speakerWave3Fill =
      CupertinoIcons.speaker_3_fill; // speaker.wave.3.fill
  static const speakerSlashFill =
      CupertinoIcons.speaker_slash_fill; // speaker.slash.fill
  static const tortoise = CupertinoIcons.tortoise; // tortoise
  static const hare = CupertinoIcons.hare; // hare

  // MARK: 狀態、獎勵、特效
  static const sparkles = CupertinoIcons.sparkles; // sparkles
  static const wandStars = CupertinoIcons.wand_stars; // wand.and.stars
  static const starFill = CupertinoIcons.star_fill; // star.fill
  static const star = CupertinoIcons.star; // star
  static const heart = CupertinoIcons.heart; // heart
  static const heartFill = CupertinoIcons.heart_fill; // heart.fill
  static const bolt = CupertinoIcons.bolt; // bolt
  static const boltFill = CupertinoIcons.bolt_fill; // bolt.fill
  static const moonStarsFill =
      CupertinoIcons.moon_stars_fill; // moon.stars.fill
  static const timer = CupertinoIcons.timer; // timer
  static const clock = CupertinoIcons.clock; // clock
  static const calendar = CupertinoIcons.calendar; // calendar
  static const bellFill = CupertinoIcons.bell_fill; // bell.fill
  static const bellBadgeFill =
      Icons.notifications_active_rounded; // bell.badge.fill（CupertinoIcons 沒有）
  static const lightbulb = CupertinoIcons.lightbulb; // lightbulb
  static const headphones = CupertinoIcons.headphones; // headphones
  static const eye = CupertinoIcons.eye; // eye
  static const flag = CupertinoIcons.flag; // flag
  static const infinity =
      Icons.all_inclusive_rounded; // infinity（CupertinoIcons 沒有）
  static const crownFill =
      Icons.workspace_premium_rounded; // crown.fill（CupertinoIcons 沒有）
  static const shieldFill = CupertinoIcons.shield_fill; // shield.fill
  static const trophyFill =
      Icons.emoji_events_rounded; // trophy.fill（CupertinoIcons 沒有）
  static const circle = CupertinoIcons.circle; // circle
  static const circleFill = CupertinoIcons.circle_fill; // circle.fill

  // MARK: 人、好友、帳號
  static const person = CupertinoIcons.person; // person
  static const personFill = CupertinoIcons.person_fill; // person.fill
  static const person2Fill = CupertinoIcons.person_2_fill; // person.2.fill
  static const personBadgePlus =
      CupertinoIcons.person_badge_plus; // person.badge.plus
  static const personCircleFill =
      CupertinoIcons.person_crop_circle_fill; // person.crop.circle.fill
  static const personSlash =
      Icons.person_off_rounded; // person.slash（CupertinoIcons 沒有）
  static const globe = CupertinoIcons.globe; // globe
  static const desktopcomputer =
      CupertinoIcons.desktopcomputer; // desktopcomputer
  static const lockFill = CupertinoIcons.lock_fill; // lock.fill
  static const lockOpenFill = CupertinoIcons.lock_open_fill; // lock.open.fill
  static const key = Icons.key_rounded; // key（Material，CupertinoIcons 沒有）

  // MARK: 文件、資料夾、清單、字
  static const folder = CupertinoIcons.folder; // folder
  static const folderFill = CupertinoIcons.folder_fill; // folder.fill
  static const folderBadgePlus =
      CupertinoIcons.folder_badge_plus; // folder.badge.plus
  static const bookmarkFill = CupertinoIcons.bookmark_fill; // bookmark.fill
  static const bookmarkSlash =
      Icons.bookmark_remove_rounded; // bookmark.slash（CupertinoIcons 沒有）
  static const doc = CupertinoIcons.doc; // doc
  static const docText = CupertinoIcons.doc_text; // doc.text
  static const docTextFill = CupertinoIcons.doc_text_fill; // doc.text.fill
  static const docTextSearch =
      CupertinoIcons.doc_text_search; // doc.text.magnifyingglass
  static const docOnClipboard =
      CupertinoIcons.doc_on_clipboard; // doc.on.clipboard
  static const docOnDoc = CupertinoIcons.doc_on_doc; // doc.on.doc
  static const docViewfinder =
      Icons.document_scanner_rounded; // doc.viewfinder（CupertinoIcons 沒有）
  static const viewfinder = CupertinoIcons.viewfinder; // camera.viewfinder
  static const photoStack = CupertinoIcons.photo_on_rectangle; // photo.stack
  static const list = CupertinoIcons.list_bullet; // list.bullet
  static const listBulletRectangle =
      CupertinoIcons.list_bullet_below_rectangle; // list.bullet.rectangle
  static const listNumber = CupertinoIcons.list_number; // list.number
  static const checklist =
      Icons.checklist_rounded; // checklist（CupertinoIcons 沒有）
  static const rectangleStack =
      CupertinoIcons.rectangle_stack; // rectangle.stack
  static const rectangleStackFill =
      CupertinoIcons.rectangle_stack_fill; // rectangle.stack.fill
  static const book = CupertinoIcons.book; // book
  static const bookClosedFill =
      Icons.menu_book_rounded; // book.closed.fill（CupertinoIcons 沒有）
  static const booksVertical =
      Icons.auto_stories_rounded; // books.vertical（CupertinoIcons 沒有）
  static const tray = CupertinoIcons.tray; // tray
  static const trayFullFill = CupertinoIcons.tray_full_fill; // tray.full.fill
  static const textBadgePlus =
      CupertinoIcons.text_badge_plus; // text.badge.plus
  static const bagFill = CupertinoIcons.bag_fill; // bag.fill
  static const backpackFill =
      Icons.backpack_rounded; // backpack.fill（CupertinoIcons 沒有）
  static const storefrontFill =
      Icons.storefront_rounded; // storefront.fill（CupertinoIcons 沒有）
  static const shippingboxFill =
      Icons.inventory_2_rounded; // shippingbox.fill（CupertinoIcons 沒有）
  static const moneyDollarCircleFill =
      CupertinoIcons.money_dollar_circle_fill; // dollarsign.circle.fill

  // MARK: 說明、提醒、錯誤
  static const question = CupertinoIcons.question; // questionmark
  static const questionCircle =
      CupertinoIcons.question_circle; // questionmark.circle
  static const info = CupertinoIcons.info; // info
  static const infoCircle = CupertinoIcons.info_circle; // info.circle
  static const exclamationmarkCircleFill =
      CupertinoIcons.exclamationmark_circle_fill; // exclamationmark.circle.fill
  static const exclamationmarkTriangleFill = CupertinoIcons
      .exclamationmark_triangle_fill; // exclamationmark.triangle.fill
  static const exclamationmarkBubble =
      CupertinoIcons.exclamationmark_bubble; // exclamationmark.bubble
  static const exclamationmarkIcloud =
      Icons.cloud_off_rounded; // exclamationmark.icloud（CupertinoIcons 沒有）

  // MARK: 以下是 iOS 用到、上面還沒列的符號（Android 版頁面對照用）
  static const target = CupertinoIcons.scope; // target
  static const lineHorizontal3DecreaseCircle = CupertinoIcons
      .line_horizontal_3_decrease_circle; // line.3.horizontal.decrease.circle
  static const giftFill = CupertinoIcons.gift_fill; // gift.fill
  static const chevronDown = CupertinoIcons.chevron_down; // chevron.down
  static const chevronUp = CupertinoIcons.chevron_up; // chevron.up
  static const chevronLeft2 = CupertinoIcons.chevron_left_2; // chevron.left.2
  static const arrowUpRightCircleFill =
      CupertinoIcons.arrow_up_right_circle_fill; // arrow.up.forward.circle.fill
  static const personBadgeQuestion = Icons
      .person_search_rounded; // person.fill.questionmark（CupertinoIcons 沒有）
  static const handTap = CupertinoIcons.hand_point_right; // hand.tap（最接近的手指點按）
  static const handRaisedFill =
      CupertinoIcons.hand_raised_fill; // hand.raised.fill
  static const smallcircleFilledCircle =
      CupertinoIcons.smallcircle_circle_fill; // smallcircle.filled.circle
  static const characterBubble = CupertinoIcons.chat_bubble; // character.bubble
  static const chartBar = CupertinoIcons.chart_bar; // chart.bar.xaxis
  static const textQuote = CupertinoIcons.text_quote; // text.quote
  static const graduationcap =
      Icons.school_rounded; // graduationcap（CupertinoIcons 沒有）
  static const gamecontroller =
      Icons.sports_esports_rounded; // gamecontroller（CupertinoIcons 沒有）
}
