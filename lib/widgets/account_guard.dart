import 'package:flutter/material.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/pro_manager.dart';
import 'package:productivitwo_v1/storage.dart';

/// Se déconnecter, après confirmation. L'appareil est vidé (les données d'un
/// compte ne passent jamais au suivant), donc seulement une fois tout envoyé.
/// Faux = on est resté connecté.
Future<bool> confirmSignOut(BuildContext context, FirestoreSync sync, AppState state) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Se déconnecter ?'),
      content: const Text('Tes données restent sur ton compte. Ce téléphone sera vidé ; '
          'reconnecte-toi au même compte pour les retrouver.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Se déconnecter')),
      ],
    ),
  );
  if (yes != true || !context.mounted) return false;
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 16),
          Expanded(child: Text('Envoi de tes dernières données…')),
        ]),
      ),
    ),
  );
  final error = await sync.retryPush(state);
  nav.pop();
  if (error != null) {
    if (!context.mounted) return false;
    final force = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tes dernières données ne sont pas parties'),
        content: const Text('Si tu te déconnectes maintenant, elles seront effacées de ce téléphone. '
            'Réessaie avec du réseau, ou fais d’abord une sauvegarde dans « Mes données ».'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Me déconnecter quand même')),
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Rester connecté')),
        ],
      ),
    );
    if (force != true) return false;
  }
  await sync.signOut();
  await ProManager.logoutUser();
  await FileStore().wipe();
  return true;
}

/// La connexion vient de créer un compte VIDE alors que l'appareil en avait
/// déjà un : presque toujours une autre façon de se connecter (Apple au lieu de
/// l'email). Vrai = continuer avec ce nouveau compte.
Future<bool> confirmNewAccount(BuildContext context, String previous) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Ce n’est pas ton compte habituel'),
        content: Text('Ce compte vient d’être créé, il est vide. Avant, ce téléphone était connecté avec : $previous.\n\n'
            'Tes projets et tes objectifs sont sur l’autre compte.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Garder le nouveau')),
          FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Reprendre mon compte')),
        ],
      ),
    ) ??
    false;
