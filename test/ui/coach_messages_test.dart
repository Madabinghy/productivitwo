import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/utils/coach_messages.dart';
import 'package:productivitwo_v1/widgets/coach_messages.dart';

void main() {
  final now = DateTime.now();
  CoachMessage msg(String id, {int daysAgo = 0, bool read = false, String target = '2020-01-01'}) => CoachMessage(
        id: id,
        text: 'Message $id',
        coachName: 'Marie',
        targetDate: target,
        createdAt: now.subtract(Duration(days: daysAgo)),
        readAt: read ? now : null,
      );

  test('non lus : récents, déjà lus et à venir écartés, le dernier d’abord', () {
    final l = unreadCoachMessages([
      msg('vieux', daysAgo: 31),
      msg('hier', daysAgo: 1),
      msg('neuf'),
      msg('lu', read: true),
      msg('futur', target: '2999-01-01'),
    ], now);
    expect([for (final m in l) m.id], ['neuf', 'hier']);
  });

  test('un message daté en UTC s’affiche le soir même', () {
    final utcToday = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    expect(visibleCoachMessages([msg('a', target: utcToday)], now), hasLength(1));
  });

  Future<void> pump(WidgetTester t, Widget w) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: w))));
    await t.pump();
  }

  testWidgets('carte : message en entier, « J’ai lu » ; rien sans message', (t) async {
    final read = <String>[];
    var opened = 0;
    await pump(
        t,
        CoachMessageCard(
          onOpen: () => opened++,
          stream: Stream.value([msg('a'), msg('b', daysAgo: 1)]),
          onRead: (id) async => read.add(id),
        ));
    expect(find.text('Message a'), findsOneWidget);
    expect(find.text('Voir les 2 messages ›'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('coach-message-read')));
    await t.tap(find.byKey(const ValueKey('coach-message-all')));
    expect(read, ['a']);
    expect(opened, 1);

    await t.pumpWidget(const SizedBox());
    await pump(t, CoachMessageCard(onOpen: () {}, stream: Stream.value(const [])));
    expect(find.byKey(const ValueKey('coach-message')), findsNothing);
  });

  testWidgets('Mon coach : tout l’historique, les non lus passent lus une fois', (t) async {
    final read = <String>[];
    await pump(
        t,
        CoachMessagesSection(
          stream: Stream.value([msg('a'), msg('vieux', daysAgo: 60, read: true)]),
          onRead: (id) async => read.add(id),
        ));
    expect(find.text('Message vieux'), findsOneWidget);
    expect(read, ['a']);
  });
}
