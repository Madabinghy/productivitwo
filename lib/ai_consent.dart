import 'package:flutter/material.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/widgets/privacy_policy_screen.dart';

/// Accord pour l'envoi de données à l'IA (Anthropic), demandé une fois avant
/// le premier envoi — règle 5.1.2(i) de l'App Store et RGPD. Rangé dans
/// `data/meta.aiConsent`, relu par le serveur (`functions/src/ai_consent.ts`).
class AiConsent {
  /// Dans les tests : la réponse, sans Firestore. `(null, …)` = jamais demandé.
  @visibleForTesting
  static bool? Function()? debugRead;
  @visibleForTesting
  static void Function(bool)? debugWrite;

  static bool? parse(Object? raw) => raw is Map && raw['granted'] is bool ? raw['granted'] as bool : null;

  static Future<bool?> read(FirestoreSync sync) async {
    final d = debugRead;
    if (d != null) return d();
    return parse(await sync.fetchAiConsent());
  }

  static Future<void> write(FirestoreSync sync, bool granted) async {
    final d = debugWrite;
    if (d != null) return d(granted);
    await sync.setAiConsent(granted);
  }

  /// Vrai si l'envoi peut partir. [auto] = l'écran appelle l'IA de lui-même :
  /// un refus déjà donné est alors respecté sans reposer la question.
  static Future<bool> ensure(BuildContext context, FirestoreSync sync, {bool auto = false}) async {
    bool? answer;
    try {
      answer = await read(sync);
    } catch (_) {
      if (auto) return false;
    }
    if (answer == true) return true;
    if (answer == false && auto) return false;
    if (!context.mounted) return false;
    final ok = await showDialog<bool>(context: context, builder: (_) => const AiConsentDialog());
    if (ok == null) return false;
    try {
      await write(sync, ok);
    } catch (_) {
      return false;
    }
    return ok;
  }
}

class AiConsentDialog extends StatelessWidget {
  const AiConsentDialog({super.key});

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const ValueKey('ai-consent'),
        title: const Text('Utiliser l\'assistant ?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'L\'assistant ORION s\'appuie sur Claude, une IA de la société Anthropic.\n\n'
                'Pour te répondre, Productivitwo lui envoie ce dont il a besoin dans ton compte : tes projets, '
                'actions, routines, activités et temps passé, ton programme, tes idées notées et ce que tu lui écris.\n\n'
                'C\'est facultatif : sans ton accord, rien n\'est envoyé et le reste de l\'app marche pareil. '
                'Tu peux changer d\'avis dans Paramètres.',
              ),
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen())),
                child: const Text('Politique de confidentialité'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            key: const ValueKey('ai-consent-no'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Non merci'),
          ),
          FilledButton(
            key: const ValueKey('ai-consent-yes'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('J\'accepte'),
          ),
        ],
      );
}

/// Paramètres › « Assistant IA » : donner ou retirer l'accord.
class AiConsentSetting extends StatefulWidget {
  final FirestoreSync sync;
  const AiConsentSetting({super.key, required this.sync});

  @override
  State<AiConsentSetting> createState() => _AiConsentSettingState();
}

class _AiConsentSettingState extends State<AiConsentSetting> {
  bool _granted = false;

  @override
  void initState() {
    super.initState();
    AiConsent.read(widget.sync).then((v) {
      if (mounted) setState(() => _granted = v == true);
    }).catchError((_) {});
  }

  Future<void> _change(bool on) async {
    if (on) {
      final ok = await AiConsent.ensure(context, widget.sync);
      if (mounted) setState(() => _granted = ok);
      return;
    }
    setState(() => _granted = false);
    try {
      await AiConsent.write(widget.sync, false);
    } catch (_) {
      if (mounted) setState(() => _granted = true);
    }
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
        key: const ValueKey('settings-ai-consent'),
        contentPadding: EdgeInsets.zero,
        secondary: const Icon(Icons.auto_awesome_outlined),
        title: const Text('Assistant IA'),
        subtitle: Text(_granted
            ? 'ORION peut envoyer tes données à Claude (Anthropic) pour te répondre'
            : 'Rien n\'est envoyé à une IA'),
        value: _granted,
        onChanged: _change,
      );
}
