import 'dart:async';

import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_font.dart';
import 'package:productivitwo_v1/sync_health.dart';
import 'package:productivitwo_v1/utils/sync_state.dart';
import 'package:productivitwo_v1/widgets/fiche.dart';

/// Bandeau en haut de l'app, seulement quand les données du téléphone ne
/// partent plus (voir [syncNeedsAttention]) ; tap = la feuille.
class SyncBanner extends StatefulWidget {
  final VoidCallback onOpen;
  const SyncBanner({super.key, required this.onOpen});

  @override
  State<SyncBanner> createState() => _SyncBannerState();
}

class _SyncBannerState extends State<SyncBanner> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    SyncHealth.load();
    // L'attente devient un problème avec le temps, sans autre événement.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ValueListenableBuilder<SyncState>(
      valueListenable: SyncHealth.state,
      builder: (_, s, __) {
        final now = DateTime.now();
        if (!syncNeedsAttention(s, now)) return const SizedBox.shrink();
        return Material(
          color: cs.errorContainer,
          child: ListTile(
            key: const ValueKey('sync-banner'),
            dense: true,
            leading: Icon(Icons.cloud_off_outlined, color: cs.onErrorContainer),
            title: Text(syncSentence(s, now), style: TextStyle(fontSize: 12.5, color: cs.onErrorContainer)),
            trailing: Icon(Icons.chevron_right, color: cs.onErrorContainer),
            onTap: widget.onOpen,
          ),
        );
      },
    );
  }
}

/// Feuille « Mes données en ligne » : où en est l'envoi, et quoi faire s'il est bloqué.
Future<void> showSyncSheet(
  BuildContext context, {
  required String? account,
  bool linked = true,
  VoidCallback? onConnect,
  required Future<String?> Function() onRetry,
  required VoidCallback onBackup,
  required VoidCallback onLogs,
}) =>
    showFiche<void>(context,
        builder: (ctx, scroll) => SyncStatusView(
              scroll: scroll,
              account: account,
              linked: linked,
              onConnect: onConnect,
              onRetry: onRetry,
              onBackup: onBackup,
              onLogs: onLogs,
            ));

class SyncStatusView extends StatefulWidget {
  final ScrollController? scroll;
  /// Compte connecté (email, ou « sans email »), null = aucun.
  final String? account;
  /// Faux = compte provisoire, ni Apple ni email.
  final bool linked;
  final VoidCallback? onConnect;
  final Future<String?> Function() onRetry;
  final VoidCallback onBackup;
  final VoidCallback onLogs;
  const SyncStatusView(
      {super.key, this.scroll, required this.account, this.linked = true, this.onConnect, required this.onRetry, required this.onBackup, required this.onLogs});

  @override
  State<SyncStatusView> createState() => _SyncStatusViewState();
}

class _SyncStatusViewState extends State<SyncStatusView> {
  bool _busy = false;
  String? _result;

  Future<void> _retry() async {
    setState(() {
      _busy = true;
      _result = null;
    });
    final e = await widget.onRetry();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = e == null ? 'Tout est parti.' : 'Toujours bloqué.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final soft = cs.onSurface.withValues(alpha: .65);
    return ValueListenableBuilder<SyncState>(
      valueListenable: SyncHealth.state,
      builder: (_, s, __) {
        final now = DateTime.now();
        final ok = s.pendingSince == null && widget.account != null && widget.linked;
        return ListView(
          controller: widget.scroll,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Row(children: [
              Icon(ok ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, size: 28, color: ok ? cs.primary : cs.error),
              const SizedBox(width: 12),
              Expanded(
                child: Text(syncMenuLabel(s, now, signedIn: widget.account != null, linked: widget.linked),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ),
            ]),
            const SizedBox(height: 12),
            Text(
                widget.account == null
                    ? 'Aucun compte connecté : tes données ne vivent que sur ce téléphone.'
                    : !widget.linked
                        ? 'Claude et le site ne voient pas ce que tu fais ici. Si tu avais un compte avant, reconnecte-toi '
                            'au même : ce que tu as fait entre-temps sera ajouté, rien n\'est perdu.'
                        : syncSentence(s, now),
                style: TextStyle(fontSize: 15, height: 1.4, color: soft)),
            const SizedBox(height: 6),
            Text('Compte : ${widget.linked ? widget.account ?? 'aucun' : 'aucun'}', style: TextStyle(fontSize: 13, color: soft)),
            if ((widget.account == null || !widget.linked) && widget.onConnect != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('sync-connect'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  textStyle: TextStyle(fontFamily: kAppFont, fontSize: 16, fontWeight: FontWeight.w800),
                ),
                onPressed: widget.onConnect,
                child: const Text('Me connecter'),
              ),
            ],
            if (s.error != null) ...[
              const SizedBox(height: 12),
              SelectableText(s.error!, key: const ValueKey('sync-error'), style: TextStyle(fontSize: 12.5, color: cs.error)),
            ],
            if (widget.linked) ...[
            const SizedBox(height: 20),
            FilledButton(
              key: const ValueKey('sync-retry'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                textStyle: TextStyle(fontFamily: kAppFont, fontSize: 16, fontWeight: FontWeight.w800),
              ),
              onPressed: _busy ? null : _retry,
              child: Text(_busy ? 'Envoi en cours…' : 'Envoyer maintenant'),
            ),
            ],
            if (_result != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_result!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              ),
            if (!ok)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text('Tant que ce n\'est pas réglé, ne désinstalle pas l\'app et garde une sauvegarde.',
                    style: TextStyle(fontSize: 13.5, height: 1.4, color: soft)),
              ),
            const SizedBox(height: 8),
            TextButton(key: const ValueKey('sync-backup'), onPressed: widget.onBackup, child: const Text('Faire une sauvegarde')),
            TextButton(onPressed: widget.onLogs, child: const Text('Journal technique')),
          ],
        );
      },
    );
  }
}
