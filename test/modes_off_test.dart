import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/gamification_flags.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/mode.dart';

void main() {
  tearDown(() => kMoodModesEnabled = false);

  test('modes éteints : un pointage Flemme gardé en base ne change plus rien, et revient avec le drapeau', () {
    final logic = AppLogic(AppState(domains: [], activities: [], sessions: [], habitProgress: []), () {});
    logic.logMood(kMoodElan, 1, moment: 'matin');
    expect(logic.mode, DayMode.normal);
    kMoodModesEnabled = true;
    expect(logic.mode, DayMode.low);
  });
}
