import 'package:productivitwo_v1/ai_consent.dart';
import 'package:productivitwo_v1/widgets/undo_snack.dart' show ClosingSnackBar;
import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/widgets/proposals_sheet.dart';

const _kOrionBriefUrl = 'https://orionbrief-dzos75b65q-uc.a.run.app';

Future<void> showInboxSheet(BuildContext context, FirestoreSync sync) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (_) => _InboxSheet(sync: sync),
  );
}

class _InboxSheet extends StatefulWidget {
  final FirestoreSync sync;
  const _InboxSheet({required this.sync});

  @override
  State<_InboxSheet> createState() => _InboxSheetState();
}

class _InboxSheetState extends State<_InboxSheet> {
  List<CaptureItem> _items = [];
  StreamSubscription<List<CaptureItem>>? _sub;
  // Propositions ORION en attente, affichées ET validables ici (2026-10-30 :
  // plus besoin d'ouvrir une tuile pour atteindre la liste).
  List<OrionProposal> _proposals = [];
  StreamSubscription<List<OrionProposal>>? _propSub;
  bool _showProcessed = false;
  static const _kProcessedShown = 20;
  String? _editingId;
  final _editCtrl = TextEditingController();

  Future<void> _addItem() async {
    final ctrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouvelle idée'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Ton idée, note rapide...'),
          onSubmitted: (_) => Navigator.pop(ctx, true),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Capturer')),
        ],
      ),
    );
    final text = ctrl.text.trim();
    ctrl.dispose();
    if (confirmed == true && text.isNotEmpty) {
      await widget.sync.saveCaptureItem(CaptureItem(text: text, createdAt: DateTime.now()));
    }
  }

  @override
  void initState() {
    super.initState();
    _sub = widget.sync.streamCaptures().listen((items) {
      if (mounted) setState(() => _items = items);
    });
    _propSub = widget.sync.streamProposals().listen((items) {
      if (mounted) setState(() {
        _proposals = items;
        _propsLoaded = true;
      });
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _propSub?.cancel();
    _editCtrl.dispose();
    super.dispose();
  }

  List<CaptureItem> get _pending =>
      _items.where((i) => i.status == 'pending').toList();
  // Idées transformées en proposition ORION, en attente dans « À valider ».
  // Idée « proposée » dont la proposition est déjà affichée : pas de doublon.
  // Tant que les propositions ne sont pas chargées, on ne sait pas lesquelles
  // ont disparu.
  bool _propsLoaded = false;

  List<CaptureItem> get _proposed {
    if (!_propsLoaded) return const [];
    final shown = {for (final p in _proposals) ...p.captureIds};
    return _items.where((i) => i.status == 'proposed' && !shown.contains(i.id)).toList();
  }
  List<CaptureItem> get _processed => _items.where((i) => i.status == 'processed').toList()
    ..sort((a, b) => (b.processedAt ?? b.createdAt).compareTo(a.processedAt ?? a.createdAt));

  Future<void> _delete(CaptureItem item) async {
    await widget.sync.deleteCaptureItem(item.id);
  }

  bool _sweeping = false;

  /// Tri à la demande par ORION (clé API serveur, force le passage du jour) :
  /// idées actionnables → défis 🔥 datés dans le programme, structure →
  /// propositions « À valider », notes vagues laissées. Résultat annoncé.
  Future<void> _sweepNow() async {
    if (_sweeping) return;
    if (!await AiConsent.ensure(context, widget.sync)) return;
    if (!mounted) return;
    setState(() => _sweeping = true);
    String msg;
    try {
      final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (idToken == null) throw Exception('non connecté');
      final resp = await http
          .post(
            Uri.parse(_kOrionBriefUrl),
            headers: {
              'Authorization': 'Bearer $idToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'action': 'sweepInbox'}),
          )
          .timeout(const Duration(seconds: 60));
      if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
      final r = jsonDecode(resp.body) as Map<String, dynamic>;
      final parts = <String>[
        if ((r['scheduled'] ?? 0) > 0) '${r['scheduled']} défi(s) programmé(s) 🔥',
        if ((r['events'] ?? 0) > 0) '${r['events']} événement(s) posé(s) 📅',
        if ((r['created'] ?? 0) > 0) '${r['created']} projet(s) proposé(s)',
        if ((r['appended'] ?? 0) > 0) '${r['appended']} tâche(s) proposée(s)',
        if ((r['skipped'] ?? 0) > 0) '${r['skipped']} idée(s) laissée(s)',
      ];
      msg = (r['found'] ?? 0) == 0
          ? 'Rien à trier — la boîte est vide.'
          : parts.isEmpty
              ? 'ORION a regardé ${r['found']} idée(s) — rien d\'actionnable pour l\'instant.'
              : '✨ ${parts.join(' · ')} — les propositions sont dans « À valider ».';
    } catch (_) {
      msg = 'Tri impossible — réessaie dans un instant.';
    }
    if (!mounted) return;
    setState(() => _sweeping = false);
    ScaffoldMessenger.of(context)
        .showClosingSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 4)));
  }

  Future<void> _saveEdit(CaptureItem item) async {
    final text = _editCtrl.text.trim();
    if (text.isEmpty) return;
    await widget.sync.updateCaptureItem(item.id, {'text': text});
    setState(() => _editingId = null);
  }

  void _startEdit(CaptureItem item) {
    _editCtrl.text = item.text;
    setState(() => _editingId = item.id);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      minChildSize: 0.4,
      expand: false,
      builder: (_, ctrl) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Row(
              children: [
                Icon(Icons.lightbulb_outline,
                    color: Colors.amber.shade600, size: 20),
                const SizedBox(width: 8),
                Text('Inbox',
                    style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: cs.onSurface)),
                const Spacer(),
                if (_pending.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade600,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('${_pending.length}',
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.white)),
                  ),
                if (_pending.isNotEmpty)
                  IconButton(
                    icon: _sweeping
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.auto_awesome, size: 20),
                    tooltip: 'Trier avec ORION',
                    onPressed: _sweeping ? null : _sweepNow,
                  ),
                IconButton(
                  icon: const Icon(Icons.add_rounded, size: 22),
                  tooltip: 'Nouvelle idée',
                  onPressed: _addItem,
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: ctrl,
              // + viewInsets : le champ d'édition reste visible au-dessus du clavier.
              padding: EdgeInsets.fromLTRB(
                  16, 0, 16, 32 + MediaQuery.of(context).viewInsets.bottom),
              children: [
                // ── À valider : les propositions ORION, validables sur place ─
                if (_proposals.isNotEmpty) ...[
                  _sectionHeader('À VALIDER · ${_proposals.length}', cs),
                  for (final p in _proposals)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: ProposalCard(key: ValueKey(p.id), sync: widget.sync, proposal: p),
                    ),
                  const SizedBox(height: 8),
                ],
                // ── En attente ───────────────────────────────────────────────
                if (_pending.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 20, 0, 8),
                    child: Column(
                      children: [
                        Text('Aucune idée en attente',
                            style: TextStyle(
                                color: cs.onSurface.withOpacity(.4),
                                fontSize: 14)),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cs.surfaceContainerHighest.withOpacity(.45),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: cs.onSurface.withOpacity(.06)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('💡',
                                  style: TextStyle(fontSize: 15)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'ORION récupère tes idées et les structure automatiquement toutes les 6h — il peut créer des projets, planifier des rappels ou les ajouter à tes tâches existantes.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurface.withOpacity(.55),
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  _sectionHeader('EN ATTENTE', cs),
                  for (final item in _pending)
                    _editingId == item.id
                        ? _buildEditTile(item, cs)
                        : _buildPendingTile(item, cs),
                ],

                // ── Idées proposées dont la proposition n'est plus en file ───
                if (_proposed.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _sectionHeader('PROPOSITIONS DISPARUES · ${_proposed.length}', cs),
                  for (final item in _proposed) _buildProposedTile(item, cs),
                ],

                // ── Historique ORION : replié, les plus récents d'abord ──────
                if (_processed.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => _showProcessed = !_showProcessed),
                    child: Row(children: [
                      Expanded(child: _sectionHeader('TRAITÉ PAR ORION · ${_processed.length}', cs)),
                      Icon(_showProcessed ? Icons.expand_less : Icons.expand_more, size: 18, color: cs.onSurface.withOpacity(.4)),
                    ]),
                  ),
                  if (_showProcessed) ...[
                    for (final item in _processed.take(_kProcessedShown)) _buildProcessedTile(item, cs),
                    if (_processed.length > _kProcessedShown)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
                        child: Text('${_processed.length - _kProcessedShown} plus ancien(s) non affiché(s)',
                            style: TextStyle(fontSize: 11.5, color: cs.onSurface.withOpacity(.4))),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String label, ColorScheme cs) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
        child: Text(label,
            style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
                color: cs.onSurface.withOpacity(.4))),
      );

  Widget _buildPendingTile(CaptureItem item, ColorScheme cs) => Dismissible(
        key: Key(item.id),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            color: Colors.red.shade400,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.delete_outline, color: Colors.white),
        ),
        onDismissed: (_) => _delete(item),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withOpacity(.4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cs.outlineVariant.withOpacity(.2)),
          ),
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            leading: Icon(Icons.lightbulb_outline,
                size: 18, color: Colors.amber.shade600),
            title: Text(item.text,
                style: const TextStyle(fontSize: 14)),
            subtitle: Text(
              _formatDate(item.createdAt),
              style: TextStyle(
                  fontSize: 11, color: cs.onSurface.withOpacity(.4)),
            ),
            trailing: IconButton(
              icon: Icon(Icons.edit_outlined,
                  size: 18, color: cs.onSurface.withOpacity(.4)),
              onPressed: () => _startEdit(item),
            ),
          ),
        ),
      );

  Widget _buildEditTile(CaptureItem item, ColorScheme cs) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: cs.primaryContainer.withOpacity(.3),
          borderRadius: BorderRadius.circular(12),
          border:
              Border.all(color: cs.primary.withOpacity(.3)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _editCtrl,
                  autofocus: true,
                  maxLines: null,
                  minLines: 1,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  style: const TextStyle(fontSize: 14),
                  decoration: const InputDecoration(
                      isDense: true, border: InputBorder.none),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.check, size: 18),
                onPressed: () => _saveEdit(item),
              ),
              IconButton(
                icon: Icon(Icons.close,
                    size: 18, color: cs.onSurface.withOpacity(.4)),
                onPressed: () => setState(() => _editingId = null),
              ),
            ],
          ),
        ),
      );

  /// Idée devenue proposition ORION — tap = ouvrir la file « À valider ».
  Widget _buildProposedTile(CaptureItem item, ColorScheme cs) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: cs.primaryContainer.withOpacity(.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.primary.withOpacity(.2)),
        ),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          leading: Icon(Icons.fact_check_outlined,
              size: 18, color: cs.primary.withOpacity(.8)),
          title: Text(item.text,
              style: TextStyle(
                  fontSize: 14, color: cs.onSurface.withOpacity(.75))),
          subtitle: Text(
            'Plus de proposition en attente · touche pour décider',
            style: TextStyle(
                fontSize: 11,
                color: cs.primary.withOpacity(.7),
                fontStyle: FontStyle.italic),
          ),
          onTap: () => _decideOrphan(item),
        ),
      );

  /// Idée restée « proposée » sans proposition en attente (déjà traitée,
  /// expirée ou supprimée côté ORION) : rien ne s'ouvrait au tap. On la
  /// débloque à la main (retour user 2026-10-30).
  Future<void> _decideOrphan(CaptureItem item) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(item.text, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.replay_rounded),
            title: const Text('Remettre dans les idées'),
            subtitle: const Text('ORION la reprendra à son prochain passage'),
            onTap: () => Navigator.pop(c, 'pending'),
          ),
          ListTile(
            leading: const Icon(Icons.check_circle_outline),
            title: const Text('Marquer traitée'),
            subtitle: const Text('elle passe dans « Traité »'),
            onTap: () => Navigator.pop(c, 'processed'),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: Theme.of(c).colorScheme.error),
            title: Text('Supprimer', style: TextStyle(color: Theme.of(c).colorScheme.error)),
            onTap: () => Navigator.pop(c, 'delete'),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'delete') {
      await _delete(item);
    } else if (choice == 'pending') {
      await widget.sync.updateCaptureItem(item.id, {'status': 'pending'});
    } else {
      await widget.sync.updateCaptureItem(item.id, {
        'status': 'processed',
        'processedAt': DateTime.now().toIso8601String(),
        'orionNote': item.orionNote ?? 'Traitée à la main',
      });
    }
  }

  Widget _buildProcessedTile(CaptureItem item, ColorScheme cs) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest.withOpacity(.2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.outlineVariant.withOpacity(.15)),
        ),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          leading: Icon(Icons.check_circle_outline,
              size: 18, color: Colors.green.withOpacity(.7)),
          title: Text(item.text,
              style: TextStyle(
                  fontSize: 14, color: cs.onSurface.withOpacity(.55))),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (item.orionNote != null && item.orionNote!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    '→ ${item.orionNote}',
                    style: TextStyle(
                        fontSize: 11,
                        color: cs.primary.withOpacity(.7),
                        fontStyle: FontStyle.italic),
                  ),
                ),
              Text(
                _formatDate(item.processedAt ?? item.createdAt),
                style: TextStyle(
                    fontSize: 11, color: cs.onSurface.withOpacity(.3)),
              ),
            ],
          ),
        ),
      );

  String _formatDate(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'À l\'instant';
    if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Il y a ${diff.inHours}h';
    return '${dt.day}/${dt.month}';
  }
}
