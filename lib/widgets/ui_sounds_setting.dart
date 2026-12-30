import 'package:flutter/material.dart';
import 'package:productivitwo_v1/ui_sounds.dart';

/// Paramètres › « Sons de l'app » : l'interrupteur (par appareil) et, allumé,
/// une ligne pour écouter chaque son — elle affiche ce que l'appareil répond.
class UiSoundsSetting extends StatefulWidget {
  const UiSoundsSetting({super.key});

  @override
  State<UiSoundsSetting> createState() => _UiSoundsSettingState();
}

class _UiSoundsSettingState extends State<UiSoundsSetting> {
  String? _status;

  Future<void> _try(UiSound sound) async {
    final r = await UiSounds.test(sound);
    if (mounted) setState(() => _status = r);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final status = _status;
    final failed = status != null && !status.startsWith('ok');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          key: const ValueKey('settings-ui-sounds'),
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.music_note_outlined),
          title: const Text('Sons de l\'app'),
          subtitle: Text(UiSounds.enabled ? 'Coche, +1, tir du Sniper, rang, blocs · au volume du téléphone' : 'Coupés · les vibrations restent'),
          value: UiSounds.enabled,
          onChanged: (v) async {
            await UiSounds.setEnabled(v);
            if (!mounted) return;
            setState(() => _status = null);
            if (v) _try(UiSound.check);
          },
        ),
        if (UiSounds.enabled)
          Padding(
            padding: const EdgeInsets.only(left: 56, bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Écouter :', style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: .6))),
                    for (final (sound, label) in const [
                      (UiSound.check, 'Coche'),
                      (UiSound.plus, '+1'),
                      (UiSound.hit, 'Touché'),
                      (UiSound.rankUp, 'Rang gagné'),
                      (UiSound.rankDown, 'Rang perdu'),
                      (UiSound.blockTick, 'Bloc qui glisse'),
                      (UiSound.blockDrop, 'Bloc posé'),
                    ])
                      OutlinedButton(
                        key: ValueKey('settings-ui-sound-${sound.name}'),
                        onPressed: () => _try(sound),
                        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 12)),
                        child: Text(label),
                      ),
                  ],
                ),
                if (status != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      uiSoundStatusLabel(status),
                      key: const ValueKey('settings-ui-sound-status'),
                      style: TextStyle(fontSize: 12.5, color: failed ? cs.error : cs.onSurface.withValues(alpha: .6)),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
