import 'package:productivitwo_v1/widgets/undo_snack.dart' show ClosingSnackBar;
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:productivitwo_v1/web/coach_contract_view.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

// ─── CONSOLE COACHING (web) — brique coaching v1 ─────────────────────────────
//
// Le pipeline des coachés du coach connecté (coachApi, scopé coachUid côté
// serveur) : fiches prospect → explo → actif → autonome → terminé, invitation
// (allowlist), lien de consentement partageable, tableau de bord en LECTURE
// (composé côté serveur, consentement requis), message dans l'app du coaché.

const _kCoachApiUrl = 'https://coachapi-dzos75b65q-uc.a.run.app';

const kCoachingStatuses = [
  ('prospect', 'Prospect', Color(0xFF8E24AA)),
  ('explo', 'Exploration', Color(0xFF1E88E5)),
  ('actif', 'Actif', Color(0xFF1a9e6e)),
  ('autonome', 'Autonome', Color(0xFF00897B)),
  ('termine', 'Terminé', Color(0xFF757575)),
];

/// Appel coachApi authentifié (ID token Firebase). Lève une exception avec le
/// message serveur en cas d'erreur ; 403 = pas coach (géré par l'appelant).
Future<Map<String, dynamic>> coachCall(Map<String, dynamic> body) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw Exception('Non connecté');
  final idToken = await user.getIdToken();
  final resp = await http
      .post(
        Uri.parse(_kCoachApiUrl),
        headers: {
          'Authorization': 'Bearer $idToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      )
      .timeout(const Duration(seconds: 30));
  final data = resp.body.isNotEmpty
      ? jsonDecode(resp.body) as Map<String, dynamic>
      : <String, dynamic>{};
  if (resp.statusCode == 403) throw CoachAccessDenied();
  if (resp.statusCode >= 400) {
    throw Exception((data['error'] as String?) ?? 'HTTP ${resp.statusCode}');
  }
  return data;
}

class CoachAccessDenied implements Exception {}

/// Affiche le lien de consentement : SÉLECTIONNABLE + bouton Copier.
/// Sur Flutter web, Clipboard.setData échoue souvent après un aller-retour
/// réseau (l'activation utilisateur du clic a expiré → copy_fail) — le clic
/// direct sur « Copier » dans le dialog, lui, a une activation fraîche.
/// Avant le premier envoi : sous quel nom ses clients voient le coach (invitation, messages, « Mon coach »).
Future<String?> askCoachName(BuildContext context, {String current = ''}) async {
  final ctrl = TextEditingController(text: current);
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: const Text('Ton nom de coach'),
      content: TextField(
        key: const ValueKey('coach-name'),
        controller: ctrl,
        autofocus: true,
        maxLength: 60,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
            hintText: 'Prénom, ou prénom et nom',
            helperText: 'Tes clients le lisent dans l’invitation et dans tes messages.'),
        onSubmitted: (_) => Navigator.pop(d, true),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Enregistrer')),
      ],
    ),
  );
  final name = ctrl.text.trim();
  if (ok != true || name.isEmpty) return null;
  final r = await coachCall({'action': 'setCoachName', 'name': name});
  return (r['coachName'] as String?) ?? name;
}

/// Demande un lien d'invitation pour la fiche [id] et l'affiche, après avoir demandé son nom au coach s'il n'en a pas.
Future<void> sendCoachInvite(BuildContext context, String id) async {
  final me = await coachCall({'action': 'listClients'});
  if (me['coachNameSet'] != true) {
    if (!context.mounted) return;
    if (await askCoachName(context) == null) return;
  }
  final r = await coachCall({'action': 'consentLink', 'id': id});
  final url = r['url'] as String?;
  if (url != null && context.mounted) await showConsentLinkDialog(context, url, code: (r['code'] as String?) ?? '');
}

Future<void> showConsentLinkDialog(BuildContext context, String url, {String code = ''}) async {
  // Tentative de copie immédiate — best-effort, sans bloquer si le
  // navigateur refuse.
  final message = 'Bonjour, voici ton invitation Productivitwo : $url'
      '${code.isEmpty ? '' : '\nSi le lien ne s’ouvre pas sur ton téléphone, tape ce code dans l’app, '
          'Paramètres puis « Mon coach » : $code'}';
  var copied = false;
  try {
    await Clipboard.setData(ClipboardData(text: message));
    copied = true;
  } catch (_) {}
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Invitation à envoyer'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText(message, style: const TextStyle(fontSize: 13, height: 1.45)),
          const SizedBox(height: 10),
          Text(
            copied
                ? 'Message déjà copié : colle-le dans WhatsApp ou un mail. '
                    'Valable 14 jours.'
                : 'Envoie ce message par WhatsApp ou mail. Valable 14 jours.',
            style: TextStyle(
                fontSize: 12.5,
                color: Theme.of(ctx).colorScheme.onSurface.withOpacity(.6)),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            try {
              await Clipboard.setData(ClipboardData(text: message));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showClosingSnackBar(
                    const SnackBar(content: Text('Message copié')));
              }
            } catch (_) {
              // Refus navigateur : le lien reste sélectionnable à la main.
            }
          },
          icon: const Icon(Icons.copy, size: 16),
          label: const Text('Copier'),
        ),
        FilledButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
      ],
    ),
  );
}

/// Sonde discrète : le compte connecté est-il coach ? (bouton 🎓 de l'AppBar)
Future<bool> probeCoachAccess() async {
  try {
    await coachCall({'action': 'listClients'});
    return true;
  } catch (_) {
    return false;
  }
}

class CoachingScreen extends StatefulWidget {
  const CoachingScreen({super.key});

  @override
  State<CoachingScreen> createState() => _CoachingScreenState();
}

class _CoachingScreenState extends State<CoachingScreen> {
  List<Map<String, dynamic>> _clients = [];
  bool _loading = true;
  String? _error;
  String _coachName = '';
  bool _nameSet = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _rename() async {
    try {
      final name = await askCoachName(context, current: _nameSet ? _coachName : '');
      if (name != null && mounted) {
        setState(() {
          _coachName = name;
          _nameSet = true;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await coachCall({'action': 'listClients'});
      _clients = ((r['clients'] as List?) ?? [])
          .map((c) => Map<String, dynamic>.from(c as Map))
          .toList();
      _coachName = (r['coachName'] as String?) ?? 'Ton coach';
      _nameSet = r['coachNameSet'] == true;
    } on CoachAccessDenied {
      _error = 'Accès coach requis — active le droit dans /admin.html (🎓).';
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _createClient() async {
    final emailCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Nouveau coaché'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Prénom / nom'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                  labelText: 'Email',
                  helperText:
                      'La fiche existe avant le compte — phase exploratoire.'),
              onSubmitted: (_) => Navigator.pop(d, true),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Créer la fiche')),
        ],
      ),
    );
    final email = emailCtrl.text.trim();
    if (ok != true || email.isEmpty) return;
    try {
      await coachCall({
        'action': 'createClient',
        'email': email,
        'name': nameCtrl.text.trim(),
      });
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showClosingSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Coaching — mes coachés'),
        actions: [
          IconButton(
              tooltip: 'Rafraîchir',
              icon: const Icon(Icons.refresh),
              onPressed: _load),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createClient,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Nouveau coaché'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(_error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: cs.error)),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text('Tes clients te voient comme : $_coachName',
                            style: TextStyle(fontSize: 13, color: cs.onSurface.withOpacity(.65))),
                      ),
                      TextButton(
                          key: const ValueKey('coach-rename'),
                          onPressed: _rename,
                          child: Text(_nameSet ? 'Modifier' : 'Mettre ton nom')),
                    ]),
                    if (_clients.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          'Aucune fiche — crée ton premier coaché dès la phase '
                          'exploratoire : la fiche vit avant le compte.',
                          textAlign: TextAlign.center,
                          style:
                              TextStyle(color: cs.onSurface.withOpacity(.5)),
                        ),
                      ),
                    for (final (key, label, color) in kCoachingStatuses)
                      ..._section(cs, key, label, color),
                  ],
                ),
    );
  }

  List<Widget> _section(
      ColorScheme cs, String key, String label, Color color) {
    final items = _clients.where((c) => c['status'] == key).toList();
    if (items.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Row(children: [
          Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text('${label.toUpperCase()} · ${items.length}',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                  color: cs.onSurface.withOpacity(.5))),
        ]),
      ),
      for (final c in items)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: color.withOpacity(.15),
              child: Text(
                ((c['name'] ?? c['email']) as String)
                    .substring(0, 1)
                    .toUpperCase(),
                style: TextStyle(color: color, fontWeight: FontWeight.w800),
              ),
            ),
            title: Text((c['name'] as String?) ?? (c['email'] as String)),
            subtitle: Text(
              [
                c['email'],
                if ((c['nextSession'] as String?)?.isNotEmpty == true)
                  '📅 ${c['nextSession']}',
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: _consentBadge(cs, c),
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => CoachClientScreen(client: c)));
              _load();
            },
          ),
        ),
    ];
  }

  Widget _consentBadge(ColorScheme cs, Map<String, dynamic> c) {
    final consent = c['consent'] as String?;
    final sharing = (c['sharing'] as Map?) ?? const {};
    final domainCount = (sharing['domainCount'] as num?)?.toInt() ?? 0;
    final granLabel =
        sharing['granularity'] == 'detail' ? 'détail' : 'statuts';
    final (label, color) = switch (consent) {
      'granted' when domainCount > 0 => (
          '✓ $domainCount dom. · $granLabel',
          const Color(0xFF1a9e6e)
        ),
      'granted' => ('rien de partagé', const Color(0xFFB7791F)),
      'revoked' => ('révoqué', cs.error),
      _ => ('en attente', cs.onSurface.withOpacity(.4)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

// ─── Fiche coaché ─────────────────────────────────────────────────────────────

class CoachClientScreen extends StatefulWidget {
  final Map<String, dynamic> client;
  const CoachClientScreen({super.key, required this.client});

  @override
  State<CoachClientScreen> createState() => _CoachClientScreenState();
}

class _CoachClientScreenState extends State<CoachClientScreen> {
  late Map<String, dynamic> c;
  late final TextEditingController _notes;
  late final TextEditingController _nextSession;
  Map<String, dynamic>? _dashboard;
  bool _dashLoading = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    c = Map<String, dynamic>.from(widget.client);
    _notes = TextEditingController(text: (c['notes'] as String?) ?? '');
    _nextSession =
        TextEditingController(text: (c['nextSession'] as String?) ?? '');
    if (c['consent'] == 'granted') _loadDashboard();
  }

  @override
  void dispose() {
    _notes.dispose();
    _nextSession.dispose();
    super.dispose();
  }

  Future<void> _update(Map<String, dynamic> patch) async {
    setState(() => _busy = true);
    try {
      await coachCall({'action': 'updateClient', 'id': c['id'], ...patch});
      c = {...c, ...patch};
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showClosingSnackBar(SnackBar(content: Text('$e')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _loadDashboard() async {
    setState(() => _dashLoading = true);
    try {
      final r = await coachCall({'action': 'dashboard', 'id': c['id']});
      _dashboard = r['ok'] == true
          ? Map<String, dynamic>.from(r['dashboard'] as Map)
          : {'reason': r['reason']};
    } catch (e) {
      _dashboard = {'reason': '$e'};
    }
    if (mounted) setState(() => _dashLoading = false);
  }

  Future<void> _consentLink() async {
    setState(() => _busy = true);
    try {
      await sendCoachInvite(context, c['id'] as String);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showClosingSnackBar(SnackBar(content: Text('$e')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Suppression DURE (fiche mal créée — mauvais email…) : le serveur retire
  /// aussi l'invitation allowlist posée par ce coach et les jetons de
  /// consentement. Les données du coaché, elles, ne sont jamais touchées.
  Future<void> _deleteClient() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Supprimer la fiche « ${c['name'] ?? c['email']} » ?'),
        content: const Text(
            'La fiche, ses liens de consentement et l\'invitation partent. '
            'Les données du coaché dans SON app ne sont pas touchées.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Supprimer')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await coachCall({'action': 'deleteClient', 'id': c['id']});
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context)
            .showClosingSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _sendMessage() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Message à ${c['name'] ?? c['email']}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 4,
          minLines: 2,
          decoration: const InputDecoration(
              hintText:
                  'Il apparaîtra dans son app, signé de ton nom — même canal qu\'ORION.'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d), child: const Text('Annuler')),
          FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Envoyer')),
        ],
      ),
    );
    final text = ctrl.text.trim();
    if (ok != true || text.isEmpty) return;
    try {
      final r = await coachCall(
          {'action': 'message', 'id': c['id'], 'text': text});
      if (mounted) {
        ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(
            content: Text(r['ok'] == true
                ? '✉️ Envoyé — il le verra à sa prochaine ouverture.'
                : 'Impossible (${r['reason']}).')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showClosingSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final consent = (c['consent'] as String?) ?? 'pending';

    return Scaffold(
      appBar: AppBar(
        title: Text((c['name'] as String?) ?? (c['email'] as String)),
        actions: [
          IconButton(
            tooltip: 'Supprimer la fiche',
            icon: const Icon(Icons.delete_outline),
            onPressed: _busy ? null : _deleteClient,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 48),
        children: [
          Text(c['email'] as String,
              style: TextStyle(color: cs.onSurface.withOpacity(.6))),
          const SizedBox(height: 16),

          // Pipeline.
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (key, label, color) in kCoachingStatuses)
              ChoiceChip(
                label: Text(label),
                selected: c['status'] == key,
                selectedColor: color.withOpacity(.2),
                onSelected:
                    _busy ? null : (_) => _update({'status': key}),
              ),
          ]),
          const SizedBox(height: 16),

          // Accès & consentement.
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : _consentLink,
              icon: const Icon(Icons.link, size: 16),
              label: const Text('Inviter : lien et code'),
            ),
            FilledButton.icon(
              onPressed: consent == 'granted' ? _sendMessage : null,
              icon: const Icon(Icons.send, size: 16),
              label: const Text('Message dans son app'),
            ),
          ]),
          if (consent != 'granted')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                consent == 'revoked'
                    ? 'Accès révoqué par le coaché — renvoie un lien de consentement si vous en reparlez.'
                    : 'En attente de consentement : envoie-lui le lien — dashboard et messages s\'ouvriront quand il aura accepté.',
                style: TextStyle(
                    fontSize: 12.5, color: cs.onSurface.withOpacity(.55)),
              ),
            ),
          const SizedBox(height: 20),

          // Notes de coaching + prochaine séance.
          TextField(
            controller: _nextSession,
            decoration: const InputDecoration(
                labelText: 'Prochaine séance',
                hintText: 'ex. jeudi 18 h — bilan exploratoire'),
            onSubmitted: (v) => _update({'nextSession': v.trim()}),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            maxLines: 6,
            minLines: 3,
            decoration: const InputDecoration(
                labelText: 'Notes de coaching',
                alignLabelWithHint: true,
                hintText:
                    'Contexte, objectifs, points de la dernière séance…'),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _busy
                  ? null
                  : () => _update({
                        'notes': _notes.text.trim(),
                        'nextSession': _nextSession.text.trim(),
                      }).then((_) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showClosingSnackBar(
                              const SnackBar(
                                  content: Text('Fiche enregistrée.')));
                        }
                      }),
              icon: const Icon(Icons.save_outlined, size: 16),
              label: const Text('Enregistrer la fiche'),
            ),
          ),
          const Divider(height: 32),

          // Tableau de bord (lecture, consentement requis).
          Row(children: [
            Text('TABLEAU DE BORD',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                    color: cs.onSurface.withOpacity(.5))),
            const Spacer(),
            if (consent == 'granted')
              IconButton(
                  icon: const Icon(Icons.refresh, size: 18),
                  onPressed: _dashLoading ? null : _loadDashboard),
          ]),
          if (consent != 'granted')
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text('🔒 Visible après consentement du coaché.',
                  style: TextStyle(color: cs.onSurface.withOpacity(.5))),
            )
          else if (_dashLoading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_dashboard != null)
            ..._dashboardView(cs, _dashboard!),
        ],
      ),
    );
  }

  List<Widget> _dashboardView(ColorScheme cs, Map<String, dynamic> d) {
    if (d['reason'] != null) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text(
              switch (d['reason']) {
                'no_account' => 'Pas encore de compte — invite-le d\'abord.',
                'no_scope' =>
                  'Consentement donné, mais rien de partagé pour l\'instant — '
                      'il choisit ses domaines et le niveau de détail dans son '
                      'app (Paramètres → Mon coach).',
                _ => 'Indisponible : ${d['reason']}',
              },
              style: TextStyle(color: cs.onSurface.withOpacity(.5))),
        ),
      ];
    }
    final statusOnly = d['granularity'] == 'status';
    final activities = ((d['activities'] as List?) ?? [])
        .map((a) => Map<String, dynamic>.from(a as Map))
        .toList();
    final nameOf = {for (final a in activities) a['id']: a['name']};
    final minutes = Map<String, dynamic>.from(
        (d['weekMinutesByActivity'] as Map?) ?? {});
    final topTime = minutes.entries.toList()
      ..sort((a, b) => (b.value as num).compareTo(a.value as num));
    String fmtMin(num m) => m >= 60
        ? '${m ~/ 60}h${(m % 60) > 0 ? (m % 60).toString().padLeft(2, '0') : ''}'
        : '${m}min';

    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(t,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: cs.onSurface.withOpacity(.45))),
        );

    final objectives = ((d['objectives'] as List?) ?? []).map((o) => Map<String, dynamic>.from(o as Map)).toList();
    return [
      if (objectives.isNotEmpty) ...[
        label('OBJECTIFS EN COURS'),
        for (final o in objectives)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: CoachObjectiveCard(o)),
      ],
      if (statusOnly)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
              '🔒 Partage en mode « statuts seulement » — pas de temps ni de '
              'blocs de journée. Seuls les domaines et engagements partagés '
              'apparaissent.',
              style: TextStyle(
                  fontSize: 12.5, color: cs.onSurface.withOpacity(.55))),
        )
      else ...[
        label('PROGRAMME DU JOUR (${d['date']})'),
        if (((d['todayBlocks'] as List?) ?? []).isEmpty)
          Text('Rien de programmé.',
              style: TextStyle(color: cs.onSurface.withOpacity(.5)))
        else
          for (final b in (d['todayBlocks'] as List))
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '${b['startTime']} · ${b['title']}'
                '${b['status'] == 'done' ? '  ✓' : b['status'] == 'skipped' ? '  (sauté)' : ''}',
                style: TextStyle(
                    fontSize: 13.5,
                    decoration: b['status'] == 'done'
                        ? TextDecoration.lineThrough
                        : null,
                    color: cs.onSurface
                        .withOpacity(b['status'] == 'pending' ? .9 : .5)),
              ),
            ),
        label('TEMPS · 7 DERNIERS JOURS'),
        if (topTime.isEmpty)
          Text('Aucune session loggée.',
              style: TextStyle(color: cs.onSurface.withOpacity(.5)))
        else
          for (final e in topTime.take(8))
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                  '${nameOf[e.key] ?? e.key} — ${fmtMin(e.value as num)}',
                  style: const TextStyle(fontSize: 13.5)),
            ),
      ],
      label('DOMAINES'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final dom in ((d['domains'] as List?) ?? []))
          Chip(
            label: Text('${(dom as Map)['name']}'),
            visualDensity: VisualDensity.compact,
          ),
      ]),
      label('ROUTINES'),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final a in activities.where((a) => a['type'] == 'habit'))
          Chip(
            label: Text(
                '${a['name']}${a['habitTarget'] != null && (a['habitTarget'] as num) > 1 ? ' · ${a['habitTarget']}' : ''}'),
            visualDensity: VisualDensity.compact,
          ),
      ]),
      if (d['pendingIdeas'] != null) ...[
        const SizedBox(height: 8),
        Text('💡 ${d['pendingIdeas']} idée(s) en attente dans sa boîte.',
            style: TextStyle(
                fontSize: 12.5, color: cs.onSurface.withOpacity(.55))),
      ],
    ];
  }
}
