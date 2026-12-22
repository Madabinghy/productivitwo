import 'dart:io';

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/pro_manager.dart';
import 'package:productivitwo_v1/storage.dart';

String deleteAccountErrorText(DeleteAccountFailure f) => switch (f) {
      DeleteAccountFailure.activeCoach =>
        'Ce compte est un compte coach : tes clients en dépendent. Écris à emeric.edmond@gmail.com pour le fermer.',
      DeleteAccountFailure.network =>
        'La suppression n\'a pas pu se terminer. Vérifie ta connexion internet, puis relance-la : ton compte existe encore.',
    };

/// Après confirmation : supprime le compte sur le serveur, puis vide
/// l'appareil et ferme l'app. En cas d'échec, l'appareil n'est pas touché.
Future<void> deleteAccountAndExit(BuildContext context, FirestoreSync sync, FileStore store) async {
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(canPop: false, child: Center(child: CircularProgressIndicator())),
  );

  try {
    if (!await sync.deleteAccount()) {
      nav.pop();
      return;
    }
  } on DeleteAccountException catch (e) {
    nav.pop();
    if (!nav.mounted) return;
    await showDialog<void>(
      context: nav.context,
      builder: (ctx) => AlertDialog(
        title: const Text('Compte non supprimé'),
        content: Text(deleteAccountErrorText(e.failure)),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
    return;
  }

  await store.wipe();
  await ProManager.deactivate();
  if (nav.mounted) {
    nav.pop();
    await showDialog<void>(
      context: nav.context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Compte supprimé'),
        content: const Text('Ton compte et tes données sont supprimés. L\'app va se fermer.'),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer'))],
      ),
    );
  }
  exit(0);
}
