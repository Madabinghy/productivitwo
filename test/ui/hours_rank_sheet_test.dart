import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/minimum.dart';
import 'package:productivitwo_v1/utils/week_hours.dart';
import 'package:productivitwo_v1/widgets/hours_rank_sheet.dart';

void main() {
  AppLogic logicWith({int? top}) {
    final logic = AppLogic(AppState(domains: [], activities: [], sessions: [], habitProgress: []), () {});
    logic.metaLoaded = true;
    logic.hoursRankTop = top;
    return logic;
  }

  // 62 h 40 actives, 7 h 30 sortent d'ici demain.
  const h = WeekHours(activeMin: 62 * 60 + 40, basicMin: 0, sleepMin: 0, prevActiveMin: 0, leavingMin: 7 * 60 + 30, dayActive: [], days: []);

  Future<void> pump(WidgetTester t, AppLogic logic) async {
    t.view.physicalSize = const Size(900, 4200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: HoursRankBlock(logic: logic, h: h)))));
  }

  String text(WidgetTester t, String key) => t.widget<Text>(find.byKey(ValueKey(key))).data!;

  testWidgets('le bloc du rang : nom, rang suivant caché, demain si rien, ce qu\'il faut pour le garder', (t) async {
    await pump(t, logicWith(top: 15));
    expect(find.text('RANG 15 SUR 25'), findsOneWidget);
    expect(text(t, 'hours-rank-name'), 'Pilier indispensable');
    expect(text(t, 'hours-rank-next'), 'Encore 1 h 20 pour découvrir le rang 16.');
    expect(text(t, 'hours-rank-tomorrow'), '↘ 55 h · Pilier fiable');
    expect(text(t, 'hours-rank-keep'), '4 h 50 d\'ici demain');
    expect(t.takeException(), isNull);
  });

  testWidgets('l\'échelle : les rangs pas encore atteints sont cachés, le sommet aussi', (t) async {
    await pump(t, logicWith(top: 16));
    expect(text(t, 'hours-rank-next'), 'Encore 1 h 20 pour passer Forgeron occasionnel.');
    await t.tap(find.byKey(const ValueKey('hours-rank-block')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('rank-row-0')), findsOneWidget);
    expect(text(t, 'rank-known'), '16 rangs découverts sur 25');
    String name(int l) => t.widget<Text>(find.byKey(ValueKey('rank-name-$l'))).textSpan!.toPlainText();
    expect(name(15), 'Pilier indispensable  · toi');
    expect(name(16), 'Forgeron occasionnel');
    expect(name(13), 'Pilier fiable');
    expect(name(17), '? ? ?');
    expect(name(25), '? ? ?  ★');
    expect(find.text('Udarnik'), findsNothing);
    expect(find.text('demain si rien'), findsOneWidget);
    // Le sommet : sa carte, nom caché tant qu'il n'est pas atteint.
    await t.tap(find.byKey(const ValueKey('rank-row-25')));
    await t.pumpAndSettle();
    expect(text(t, 'summit-name'), '? ? ? ? ? ? ?');
    expect(text(t, 'summit-got'), 'pas encore');
    expect(find.text('100 h actives en 7 jours'), findsOneWidget);
    expect(find.textContaining('oudarnik'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('la carte du sommet, une fois atteint : son nom et son histoire', (t) async {
    final logic = logicWith(top: 25);
    t.view.physicalSize = const Size(900, 4200);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(body: Builder(builder: (ctx) => TextButton(onPressed: () => showSummitCard(ctx, logic, h), child: const Text('ouvrir'))))));
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    expect(text(t, 'summit-name'), 'UDARNIK');
    expect(text(t, 'summit-got'), 'oui');
    expect(find.textContaining('travailleur de choc'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('pendant Le minimum, le rang est figé', (t) async {
    final logic = logicWith(top: 15);
    logic.minimumPeriods = [MinimumPeriod(from: logic.livedYesterdayYmd, keep: const [], checkAt: logic.livedTodayYmd)];
    await pump(t, logic);
    // Aucun chrono au début de la période : figé au plancher, les heures réelles restent dites.
    expect(find.text('RANG 0 SUR 25 · FIGÉ ❄'), findsOneWidget);
    expect(find.byKey(const ValueKey('hours-rank-frozen')), findsOneWidget);
    expect(text(t, 'hours-rank-frozen'), contains('Pilier indispensable'));
    expect(find.byKey(const ValueKey('hours-rank-tomorrow')), findsNothing);
    expect(t.takeException(), isNull);
  });
}
