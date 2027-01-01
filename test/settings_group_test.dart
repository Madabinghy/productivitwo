import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/widgets/settings_group.dart';

void main() {
  testWidgets('un sujet est replié, puis montre ses réglages au toucher', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SettingsGroup(
            id: 'day',
            icon: Icons.wb_twilight_outlined,
            title: 'Ma journée',
            subtitle: 'Début de journée, moments',
            children: [ListTile(title: Text('La journée commence à'))],
          ),
        ),
      ),
    ));
    expect(find.text('Ma journée'), findsOneWidget);
    expect(find.text('La journée commence à'), findsNothing);
    await t.tap(find.text('Ma journée'));
    await t.pumpAndSettle();
    expect(find.text('La journée commence à'), findsOneWidget);
  });
}
