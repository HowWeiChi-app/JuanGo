// 對照字與片語的畫面（iOS：SenseViews.swift、ContrastQuiz.swift）。
// 搜尋結果、匯入選意思、對照字練習都用這裡的元件。

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'dictionary.dart';
import 'models.dart';
import 'senses.dart';
import 'theme.dart';
import 'widgets.dart';
import 'sf_icons.dart';

/// Sense → 詞典格式，給「確認單字」用（沿用內建字庫的等級）
extension SenseDict on Sense {
  DictEntry dictEntry(String term) {
    final hit = Dict.lookup(term);
    return DictEntry(
      w: term.toLowerCase(),
      ipa: speechIPA ?? '',
      pos: ContrastCard.posLabel(pos ?? ''),
      zh: [meaningZh],
      ex: exampleEn ?? '',
      exZh: exampleZh ?? '',
      lv: hit != null && hit.w.toLowerCase() == term.toLowerCase()
          ? hit.lv
          : '—',
    );
  }
}

/// 片語卡：類型、成分角色、可分離提示、意思與例句
class PhraseCard extends StatelessWidget {
  const PhraseCard(this.phrase, {super.key, this.matched});
  final PhraseEntry phrase;
  final String? matched;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // 片語和喇叭佔滿左邊，類型才會真的靠右
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        phrase.phrase,
                        style: ts(F.title3, w: w7, c: p.ink),
                      ),
                    ),
                    const SizedBox(width: 6),
                    SpeakButton(phrase.phrase),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                phrase.typeLabel,
                style: ts(F.cap, w: w6, c: p.sec),
              ),
            ],
          ),
          if (matched != null &&
              matched!.toLowerCase() != phrase.phrase.toLowerCase()) ...[
            const SizedBox(height: 4),
            Text('句中使用的是「$matched」', style: ts(F.foot, c: p.sec)),
          ],
          if (phrase.components.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in phrase.components)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    // 卡片本身已是墨線區塊，膠囊用淡一階的底色才分得出來
                    decoration: BoxDecoration(
                      color: p.ink.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(40), // iOS 是 Capsule
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          c.text,
                          style: ts(F.sub, w: w6, c: p.ink),
                        ),
                        Text(
                          PhraseEntry.roleLabel(c.role),
                          style: ts(F.cap, c: p.sec),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          if (phrase.separable == true) ...[
            const SizedBox(height: 8),
            // iOS：左右箭頭圖示加說明（Label）
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(SFIcons.arrowLeftRight, size: 14, color: p.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '可分離：代名詞須置於中間${phrase.separatedExample == null ? '' : '，例如 ${phrase.separatedExample}'}',
                    style: ts(F.foot, c: p.accent),
                  ),
                ),
              ],
            ),
          ],
          for (final s in phrase.senses) ...[
            const SizedBox(height: 8),
            Text(
              s.meaningZh,
              style: ts(F.sub, w: w6, c: p.ink),
            ),
            if (s.exampleEn != null && s.exampleEn!.isNotEmpty)
              Text(s.exampleEn!, style: ts(F.foot, c: p.sec)),
          ],
          if (phrase.noteZh != null && phrase.noteZh!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(phrase.noteZh!, style: ts(F.foot, c: p.sec)),
          ],
        ],
      ),
    );
  }
}

/// 對照字的每個意思：讀音、意思、例句，加上「念」和「加入」
class ContrastCard extends StatelessWidget {
  const ContrastCard({
    super.key,
    required this.term,
    required this.senses,
    required this.onPick,
  });
  final String term;
  final List<Sense> senses;
  final ValueChanged<Sense> onPick;

  static String posLabel(String p) => switch (p) {
    'noun' => 'n.',
    'verb' => 'v.',
    'adjective' => 'adj.',
    'adverb' => 'adv.',
    _ => p,
  };

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      children: [
        for (final s in senses)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            term,
                            style: ts(F.headline, w: w7, c: p.ink),
                          ),
                          if (s.pos != null && s.pos!.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              posLabel(s.pos!),
                              style: ts(F.cap, w: w6, c: p.accent),
                            ),
                          ],
                          if (s.contrastType != null) ...[
                            const SizedBox(width: 6),
                            Text(
                              s.contrastType == 'vowel' ? '母音不同' : '重音不同',
                              style: ts(F.cap, c: p.sec),
                            ),
                          ],
                        ],
                      ),
                      if (s.ipaUs != null && s.ipaUs!.isNotEmpty)
                        Text(s.ipaUs!, style: ts(F.sub, c: p.sec)),
                      Text(
                        s.meaningZh,
                        style: ts(F.sub, w: w6, c: p.ink),
                      ),
                      if (s.exampleEn != null && s.exampleEn!.isNotEmpty)
                        Text(s.exampleEn!, style: ts(F.foot, c: p.sec)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  children: [
                    SpeakButton(term),
                    const SizedBox(height: 10),
                    PillButton(
                      label: '加入',
                      height: 32,
                      fill: p.accent,
                      fg: p.onAccent,
                      onTap: () => onPick(s),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 要選意思的對照字：每個字列出它的意思，選定一個才能加入（不替使用者猜）
class SenseChoiceSheet extends StatefulWidget {
  const SenseChoiceSheet({
    super.key,
    required this.terms,
    required this.onChoose,
  });
  final List<String> terms;
  final ValueChanged<Map<String, Sense>> onChoose;

  @override
  State<SenseChoiceSheet> createState() => _SenseChoiceSheetState();
}

class _SenseChoiceSheetState extends State<SenseChoiceSheet> {
  final _chosen = <String, Sense>{};

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final ready = _chosen.length == widget.terms.length;
    return NavPage(
      title: '選擇意思',
      close: true,
      slivers: [
        for (final term in widget.terms)
          Sec(
            header: term,
            children: [
              for (final s in SenseStore.shared.sensesFor(term))
                RowTile(
                  // iOS：勾選圖示在列的右邊
                  trailing: Icon(
                    _chosen[term]?.senseId == s.senseId
                        ? SFIcons.checkmarkCircleFill
                        : SFIcons.circle,
                    size: 21,
                    color: _chosen[term]?.senseId == s.senseId
                        ? p.accent
                        : p.sec,
                  ),
                  titleWidget: Row(
                    children: [
                      if (s.pos != null && s.pos!.isNotEmpty) ...[
                        Text(
                          ContrastCard.posLabel(s.pos!),
                          style: ts(F.cap, w: w6, c: p.accent),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(s.meaningZh, style: ts(F.body, c: p.ink)),
                      ),
                    ],
                  ),
                  onTap: () => setState(() => _chosen[term] = s),
                ),
            ],
          ),
      ],
      // iOS：「加入」在頂部列，選齊每個字的意思才出現
      actions: [
        if (ready)
          PillButton(
            height: 44,
            label: '加入',
            onTap: () {
              Navigator.of(context).pop();
              widget.onChoose(Map.of(_chosen));
            },
          ),
      ],
    );
  }
}

/// 對照字練習（iOS：ContrastQuizView）。
/// 兩種題：例句選意思（例句挖空），以及「看音標選意思」。
/// iOS 的聽音題用 Apple 的語音照資料庫讀音念；Android 的 TTS 不能指定音標，
/// 所以這裡改成顯示音標，念字的按鈕只念拼字。
class ContrastQuizPage extends StatefulWidget {
  const ContrastQuizPage({super.key});

  @override
  State<ContrastQuizPage> createState() => _ContrastQuizPageState();

  /// 練習題（最多 count 題）；沒有對照字時回傳空
  static List<ContrastQuestion> make({int count = 10, Random? random}) {
    final rnd = random ?? Random();
    final store = SenseStore.shared;
    final everyMeaning = store.allWordSenses.map((s) => s.meaningZh).toList();
    final pool = <ContrastQuestion>[];
    for (final term in store.contrastTerms) {
      final same = store.sensesFor(term);
      final meanings = [for (final s in same) s.meaningZh];
      // 干擾項：其他字的意思，最多兩個
      final others = [
        for (final m in everyMeaning)
          if (!meanings.contains(m)) m,
      ]..shuffle(rnd);
      final distractors = others.take(2).toList();
      for (final s in same) {
        final options = [...meanings, ...distractors]..shuffle(rnd);
        pool.add(
          ContrastQuestion(
            term: term,
            sense: s,
            listen: true,
            blanked: term,
            options: options,
          ),
        );
        final e = s.exampleEn;
        if (e != null) {
          final i = e.toLowerCase().indexOf(term.toLowerCase());
          if (i >= 0) {
            pool.add(
              ContrastQuestion(
                term: term,
                sense: s,
                listen: false,
                blanked:
                    '${e.substring(0, i)}＿＿＿${e.substring(i + term.length)}',
                options: options,
              ),
            );
          }
        }
      }
    }
    pool.shuffle(rnd);
    return pool.take(count).toList();
  }
}

class ContrastQuestion {
  const ContrastQuestion({
    required this.term,
    required this.sense,
    required this.listen,
    required this.blanked,
    required this.options,
  });
  final String term;
  final Sense sense;

  /// true：看音標選意思；false：例句選意思
  final bool listen;
  final String blanked;
  final List<String> options;
}

class _ContrastQuizPageState extends State<ContrastQuizPage> {
  late List<ContrastQuestion> _questions;
  int _index = 0;
  int _score = 0;
  String? _picked;

  @override
  void initState() {
    super.initState();
    _questions = ContrastQuizPage.make();
  }

  void _restart() => setState(() {
    _questions = ContrastQuizPage.make();
    _index = 0;
    _score = 0;
    _picked = null;
  });

  void _choose(String option, ContrastQuestion q) {
    if (_picked != null) return;
    setState(() {
      _picked = option;
      if (option == q.sense.meaningZh) _score++;
    });
  }

  void _next() => setState(() {
    _picked = null;
    _index++;
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return NavPage(
      title: '對照字練習',
      close: true,
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: _questions.isEmpty
                ? Center(
                    child: Text(
                      '目前沒有可練習的對照字。',
                      textAlign: TextAlign.center,
                      style: ts(F.body, c: p.sec),
                    ),
                  )
                : _index >= _questions.length
                ? _result(p)
                : _question(p, _questions[_index]),
          ),
        ),
      ],
    );
  }

  Widget _question(Palette p, ContrastQuestion q) {
    final answered = _picked != null;
    return Column(
      children: [
        Text(
          '${_index + 1} / ${_questions.length}',
          style: ts(F.cap, w: w6, c: p.sec),
        ),
        const SizedBox(height: 22),
        if (q.listen) ...[
          Text(
            '聽音選意思',
            style: ts(F.sub, w: w6, c: p.sec),
          ),
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                q.term,
                style: ts(40, w: w6, c: p.ink),
              ),
              const SizedBox(width: 14),
              SpeakButton(q.term),
            ],
          ),
        ] else ...[
          Text(
            '選出句中「＿＿＿」的意思',
            style: ts(F.sub, w: w6, c: p.sec),
          ),
          const SizedBox(height: 22),
          Text(
            q.blanked,
            textAlign: TextAlign.center,
            style: ts(F.title3, c: p.ink),
          ),
        ],
        const SizedBox(height: 22),
        // 四個選項一組（組內 10），組與組之間 22（iOS 的 VStack 間距）
        Column(
          children: [
            for (final (i, o) in q.options.indexed) ...[
              if (i > 0) const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: PillButton(
                  label: o,
                  height: 48,
                  fill: answered && o == q.sense.meaningZh ? p.knowInk : null,
                  fg: p.ink, // 作答選項不是操作按鈕，字維持黑白
                  onTap: answered ? null : () => _choose(o, q),
                ),
              ),
            ],
          ],
        ),
        if (answered) ...[
          const SizedBox(height: 22),
          Text(
            _picked == q.sense.meaningZh ? '答對了' : '答案是「${q.sense.meaningZh}」',
            style: ts(F.sub, w: w6, c: p.ink),
          ),
          const SizedBox(height: 22),
          PrimaryButton(
            label: _index + 1 == _questions.length ? '看結果' : '下一題',
            onTap: _next,
          ),
        ],
        const Spacer(),
      ],
    );
  }

  Widget _result(Palette p) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Text(
        '答對 $_score / ${_questions.length}',
        style: ts(F.title2, w: w7, c: p.ink),
      ),
      const SizedBox(height: 16),
      PrimaryButton(label: '再練一次', onTap: _restart),
    ],
  );
}

/// 搜尋時的對照字、片語結果（iOS：ImportTab.senseSections）。
/// 每個結果各自一個區塊，同組只有第一個區塊放標題。
List<Widget> senseSlivers(
  BuildContext context,
  String query, {
  required ValueChanged<DictEntry> onPickEntry,
}) {
  final q = query.trim();
  final store = SenseStore.shared;
  final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final ascii = q.runes.every((r) => r < 0x80);
  final out = <Widget>[];

  final exact = store.phraseMatching(q);
  if (exact != null) {
    out.add(Sec(header: '片語', children: [PhraseCard(exact)]));
  }
  if (ascii && words.length >= 2) {
    // 整段就是片語時，上面已經顯示過，不再列一次
    final found = store
        .matchesIn(q)
        .where((m) => m.phrase.phraseKey != exact?.phraseKey)
        .toList();
    for (var i = 0; i < found.length; i++) {
      out.add(
        Sec(
          header: i == 0 ? '句中片語' : null,
          children: [PhraseCard(found[i].phrase, matched: found[i].matched)],
        ),
      );
    }
  }
  if (ascii && words.length == 1) {
    final term = q.toLowerCase();
    final same = store.sensesFor(term);
    if (same.length >= 2) {
      out.add(
        Sec(
          header: '同形異義字',
          footer: '各意思的讀音依資料庫朗讀。加入單字時請選擇一個意思；同形異義字僅保留最後選擇的意思。',
          children: [
            ContrastCard(
              term: term,
              senses: same,
              onPick: (s) => onPickEntry(s.dictEntry(term)),
            ),
          ],
        ),
      );
    }
    final related = store.phrasesContaining(term).take(8).toList();
    for (var i = 0; i < related.length; i++) {
      out.add(
        Sec(header: i == 0 ? '相關片語' : null, children: [PhraseCard(related[i])]),
      );
    }
  }
  if (q.runes.any((r) => r > 0x2E80)) {
    final hits = store.sensesMeaningContaining(q);
    if (hits.isNotEmpty) {
      out.add(
        Sec(
          header: '意思含「$q」',
          children: [
            for (final (term, s) in hits)
              RowTile(
                titleWidget: Row(
                  children: [
                    Text(term, style: ts(F.headline, w: w6)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.meaningZh,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ts(F.body, c: Palette.of(context).sec),
                      ),
                    ),
                  ],
                ),
                onTap: () => onPickEntry(s.dictEntry(term)),
              ),
          ],
        ),
      );
    }
  }
  return out;
}
