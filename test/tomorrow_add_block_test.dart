import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/block_stack.dart';
import 'package:productivitwo_v1/utils/engagement_stats.dart' show ymdOf;
import 'package:productivitwo_v1/utils/week_capacity.dart';
import 'package:productivitwo_v1/web/tomorrow_schedule_dialog.dart';

class _FakeSync extends FirestoreSync {
  final saved = <(String, ScheduleBlock)>[];
  @override
  Stream<DailySchedule?> streamDailySchedule(String date) => Stream.value(null);
  @override
  Future<DayWindow> fetchDayWindow() async => const DayWindow(8 * 60, 22 * 60);
  @override
  Future<void> upsertScheduleBlock(String date, ScheduleBlock block, {bool rememberMirror = true}) async =>
      saved.add((date, block));
}

void main() {
  // `TodayView` web dépend de dart:html : c'est la création partagée
  // (`showNewBlockDialog`) qui est couverte ici, par le dialog « Demain ».
  final start = DateTime(2026, 11, 16);
  final activities = [Activity(id: 'a1', domainId: 'd1', name: 'Interventions')];
  final domains = [Domain(id: 'd1', name: 'Travail')];
  final projects = [
    Project(id: 'p1', title: 'Maths 6e', startDate: start, createdBy: 'user', tasks: [
      ProjectTask(id: 't1', title: 'Corriger les copies', startDate: start),
    ]),
  ];

  Future<void> pick(WidgetTester tester, String key, String label) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('« Ajouter un bloc » : mode, activité, projet et tâche dès la création', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final sync = _FakeSync();
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => TextButton(
          onPressed: () => showTomorrowScheduleDialog(ctx, sync,
              projects: projects, activities: activities, domains: domains, dayStartMin: 0),
          child: const Text('ouvrir'),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter un bloc'));
    await tester.pumpAndSettle();

    expect(find.text('CE BLOC PORTE'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('block-mode-deep')));
    await tester.pumpAndSettle();
    await pick(tester, 'block-activity', 'Interventions');
    await pick(tester, 'block-project', 'Maths 6e');
    await pick(tester, 'block-task-0', 'Corriger les copies');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Ajouter'));
    await tester.pumpAndSettle();

    final (date, block) = sync.saved.single;
    final now = DateTime.now();
    expect(date, ymdOf(DateTime(now.year, now.month, now.day + 1)));
    expect(BlockLayers.of(block),
        const BlockLayers(timeBlock: 'deep', activityId: 'a1', targets: [BlockTarget(projectId: 'p1', taskId: 't1')]));
    expect((block.title, block.category), ('Deep work · Corriger les copies', 'project'));
  });
}
