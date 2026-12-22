import 'package:flutter_test/flutter_test.dart';
import 'package:productivitwo_v1/utils/coach_invite.dart';

void main() {
  test('un code recopié est nettoyé', () {
    expect(cleanInviteCode(' abcd-efgh '), 'ABCDEFGH');
    expect(cleanInviteCode('ABCD'), isNull);
  });

  test('le lien d’invitation est lu, rien d’autre', () {
    const t = '0b6f2c3e-1111-2222-3333-444455556666';
    final i = CoachInvite.fromLink(Uri.parse('com.madabinghy.productivitwo://coach?token=$t'));
    expect(i?.params, {'token': t});
    expect(CoachInvite.fromLink(Uri.parse('com.madabinghy.productivitwo://coach')), isNull);
    expect(CoachInvite.fromLink(Uri.parse('com.madabinghy.productivitwo://perfect?token=$t')), isNull);
  });

  test('l’invitation gardée se relit', () {
    expect(CoachInvite.parse(const CoachInvite.link('abc').stored)?.params, {'token': 'abc'});
    expect(CoachInvite.parse(const CoachInvite.code('ABCDEFGH').stored)?.params, {'code': 'ABCDEFGH'});
    expect(CoachInvite.parse(null), isNull);
  });

  group('l’étape qui reste', () {
    Map<String, dynamic> link(String consent, [List<String> ids = const []]) =>
        {'linked': true, 'consent': consent, 'sharing': {'domainIds': ids}};

    test('sans coach, ou tout fait : rien', () {
      expect(coachStepOf(), isNull);
      expect(coachStepOf(link: {'linked': false}), isNull);
      expect(coachStepOf(link: link('granted', ['d1'])), isNull);
      expect(coachStepOf(link: link('revoked')), isNull);
    });

    test('répondre, relier, puis choisir ce qu’on partage', () {
      expect(coachStepOf(invite: {'ok': true, 'consent': 'pending'}), CoachStep.answer);
      expect(coachStepOf(link: link('pending')), CoachStep.answer);
      expect(coachStepOf(invite: {'ok': true, 'consent': 'granted', 'mine': false}), CoachStep.connect);
      expect(coachStepOf(link: link('granted')), CoachStep.share);
      expect(coachStepOf(invite: {'ok': false}, link: link('granted')), CoachStep.share);
    });
  });
}
