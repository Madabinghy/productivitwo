import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/catalog/rank_story.dart';
import 'package:productivitwo_v1/hours_rank_now.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/rank_story.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/rank_story_view.dart';
import 'package:productivitwo_v1/widgets/weld_card.dart';

RankStoryNow at(int activeMin, {int kept = 0, int streak = 0, int? top, bool live = false, bool frozen = false}) =>
    RankStoryNow(rank: rankOf(activeMin), kept: kept, streak: streak, top: top, live: live, frozen: frozen);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final inter = FontLoader('Inter');
    for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.endsWith('.ttf'))) {
      inter.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await inter.load();
  });

  test('25 épisodes, 7 pièces soudables chacun, et rien n’est annoncé avant le dernier', () {
    expect([for (final e in kRankStory) e.rank], [for (var i = 1; i <= kRankMax; i++) i]);
    for (final e in kRankStory) {
      final art = WeldPieces.of(e.svg)!;
      expect(art.count, kEpisodePieces, reason: '${e.rank}');
      final pieces = e.svg.split(RegExp('(?=<g data-j=)')).skip(1).toList();
      for (var j = 1; j <= kEpisodePieces; j++) {
        expect(pieces.where((p) => p.startsWith('<g data-j="$j"') && p.contains('data-weld="1"')), isNotEmpty, reason: '${e.rank}, pièce $j');
      }
      if (e.rank < kRankMax) expect('${e.title} ${e.text}', isNot(contains('darnik')));
    }
    expect(kRankStory.last.chapter, kRankChapters.length - 1);
  });

  test('un rang tenu 21 jours de suite est acquis', () {
    expect(keptRank(List.filled(20, 12)), 0);
    expect(keptRank([...List.filled(21, 12), 3]), 12);
    // Un jour plus bas : seul ce rang-là a tenu d'un bout à l'autre.
    expect(keptRank([...List.filled(12, 12), 9, ...List.filled(12, 14)]), 9);
    expect(heldDays([14, 9, 12, 13], 12), 2);
    expect(heldDays([14, 9], 10), 0);
  });

  test('l’épisode suivant se construit, l’acquis ne repart pas', () {
    final s = at(12 * 240 + 120, kept: 11, top: 15);
    expect((s.done, s.next, s.pieces, s.toNextMin), (12, 13, 3.5, 120));
    expect([for (final n in [11, 12, 13, 15, 16]) s.stateOf(n)], [EpisodeState.acquired, EpisodeState.reached, EpisodeState.building, EpisodeState.lost, EpisodeState.hidden]);
    // Retombé sous le rang acquis : ses épisodes restent, le suivant attend.
    final low = at(8 * 240 + 200, kept: 11, top: 15);
    expect((low.done, low.next, low.pieces), (11, 12, 0));
    expect(storyProgressLine(low), 'Reprends le rang 11 pour continuer.');
    expect(at(25 * 240).next, isNull);
    expect(storyKeptLine(at(3000, kept: 11, streak: 9)), '11 épisodes acquis · l’épisode 12 : 9 jours sur 21');
  });

  test('calculé depuis les chronos, et retenu dans le compte', () {
    final now = DateTime(2026, 12, 21, 19);
    final acts = [Activity(id: 'a', domainId: 'd', name: 'Coder'), Activity(id: 's', domainId: 'd', name: 'Sommeil')];
    Session s(String a, DateTime from, int min) => Session(id: '$a$from', activityId: a, startAt: from, endAt: from.add(Duration(minutes: min)));
    final sessions = [
      for (var i = 0; i < 40; i++) ...[
        s('s', DateTime(2026, 11, 11 + i, 20), 540),
        s('a', DateTime(2026, 11, 11 + i, 6), 420),
      ],
    ];
    final logic = AppLogic(AppState(domains: [], activities: acts, sessions: sessions, habitProgress: []), () {})
      ..metaLoaded = true
      ..dayStartMin = 300;
    final h = weekHours(sessions: sessions, activities: acts, now: now);
    final story = rankStoryNow(logic, h, now);
    expect(story.kept, 12); // 7 × 7 h = 49 h
    expect(logic.noteRankKept(12), isFalse); // le premier calcul n'annonce rien
    expect(logic.noteRankKept(13), isTrue);
    expect(logic.noteRankKept(12), isFalse);
    expect(rankStoryNow(logic, h, now).kept, 13);
  });

  Future<GlobalKey> pump(WidgetTester t, Widget child, {double scale = 1, double width = 390, double height = 844}) async {
    t.view.physicalSize = Size(width * 2, height * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: Brightness.dark, useMaterial3: true, fontFamily: 'Inter'),
        home: Builder(builder: (c) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: Scaffold(body: child))),
      ),
    ));
    for (var i = 0; i < 8; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
      await t.pump(const Duration(milliseconds: 100));
    }
    return key;
  }

  Future<void> shot(WidgetTester t, GlobalKey key, String name) async {
    final dir = Platform.environment['SHOT_DIR'];
    if (dir == null) return;
    await t.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      File('$dir/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  testWidgets('l’histoire : en cours, acquis, à regagner, la suite cachée', (t) async {
    final key = await pump(t, RankStoryView(story: at(12 * 240 + 150, kept: 11, streak: 9, top: 15, live: true)), height: 2600);
    expect(find.text('12 / 25'), findsOneWidget);
    expect(find.byKey(const Key('story-kept')), findsOneWidget);
    expect(find.text('La suite se découvre au rang 16.'), findsOneWidget);
    expect(find.byKey(const ValueKey('story-16')), findsNothing);
    expect(find.text('À regagner'), findsNWidgets(3));
    await shot(t, key, 'histoire');
    // Un épisode en grand.
    await t.tap(find.byKey(const ValueKey('story-5')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('story-big')), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
    await t.tap(find.byKey(const Key('story-big')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('story-big')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('petit écran, grand texte, au tout début et à la fin', (t) async {
    for (final s in [at(0), at(100 * 60, kept: 25), at(3000, kept: 4, top: 12, frozen: true)]) {
      await pump(t, RankStoryView(story: s), scale: 1.5, width: 320, height: 2000);
      expect(t.takeException(), isNull);
      await pump(t, RankStoryRow(story: s, onTap: () {}), scale: 1.5, width: 320);
      expect(t.takeException(), isNull);
    }
  });
}
