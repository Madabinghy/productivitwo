import 'package:productivitwo_v1/widgets/undo_snack.dart' show ClosingSnackBar;
import 'package:productivitwo_v1/utils/game_rules.dart';
import 'package:productivitwo_v1/widgets/info_dot.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:productivitwo_v1/app_logic.dart';
import 'package:productivitwo_v1/coach_link_api.dart';
import 'package:productivitwo_v1/firestore_sync.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/coach_invite.dart';
import 'package:productivitwo_v1/widgets/apple_sign_in_button.dart';
import 'package:productivitwo_v1/widgets/coach_messages.dart';
import 'package:productivitwo_v1/widgets/email_sign_in_tile.dart';

/// « Mon coach » (Espace Coach V1.1, côté coaché) — mobile ET web.
///
/// Le lien coach-coaché vit côté serveur (brique coaching : fiche
/// `coaching/{id}` server-only, consentement par lien web `coachConsent`).
/// Ici le coaché gère SON partage via `coacheeApi` :
/// - voir le lien (coach, consentement, périmètre) ;
/// - choisir les domaines partagés (opt-in) + la granularité ;
/// - tout révoquer, immédiatement.
/// Le rôle coach, lui, vit dans la console web (bouton 🎓 → console 8a).
/// Mobile : Paramètres → Mon coach (AppLogic fourni, domaines locaux).
/// Web : icône AppBar (logic null → domaines chargés depuis Firestore).

class CoachSpaceScreen extends StatefulWidget {
  /// Mobile : l'AppLogic fournit les domaines locaux. Web : null →
  /// les domaines sont chargés depuis Firestore (même source de vérité).
  final AppLogic? logic;

  /// Mobile : après une connexion Apple faite d'ici, l'app se recharge sur le
  /// nouveau compte puis rouvre cet écran (l'invitation est gardée).
  final VoidCallback? onSignedIn;

  const CoachSpaceScreen({super.key, this.logic, this.onSignedIn});

  @override
  State<CoachSpaceScreen> createState() => _CoachSpaceScreenState();
}

class _CoachSpaceScreenState extends State<CoachSpaceScreen> {
  bool _loading = true;
  String? _error;
  bool _linked = false;
  String _coachName = 'Ton coach';
  String _consent = 'pending';
  List<String> _domainIds = [];
  String _granularity = 'status';
  bool _shareState = false; // granularité « état » : élan, effort, humeur
  bool _shareGames = false; // parole tenue, Montre suisse, Métronome, posé la veille
  bool _shareSleep = false; // sommeil (à part : c'est intime)
  List<Domain> _domains = [];

  // Invitation reçue par lien ou par code, tant qu'on n'y a pas répondu.
  CoachInvite? _invite;
  String _inviteCoach = '';
  bool _inviteGranted = false; // déjà acceptée sur la page web : reste à relier
  bool _busy = false;
  final _codeCtrl = TextEditingController();
  String? _codeError;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  bool get _anonymous => FirestoreSync().isAnonymous;

  Future<void> _readInvite() async {
    _invite = null;
    final stored = await CoachInviteStore.load();
    if (stored == null) return;
    final r = await coacheeCall({'action': 'invitePreview', ...stored.params}, fresh: true);
    if (r['ok'] != true) {
      await CoachInviteStore.clear();
      _codeError = coachRefusalText(r['reason'] as String?);
      return;
    }
    if (r['consent'] == 'granted' && r['mine'] == true) {
      await CoachInviteStore.clear(); // déjà fait
      return;
    }
    _invite = stored;
    _inviteCoach = (r['coachName'] as String?) ?? 'Ton coach';
    _inviteGranted = r['consent'] == 'granted';
  }

  Future<void> _useCode() async {
    final code = cleanInviteCode(_codeCtrl.text);
    if (code == null) {
      setState(() => _codeError = 'Le code a 8 lettres ou chiffres.');
      return;
    }
    FocusScope.of(context).unfocus();
    _codeError = null;
    await CoachInviteStore.save(CoachInvite.code(code));
    await _reload();
  }

  /// Accepter ou refuser. Accepter enchaîne sur ce qu'on partage : sans ce
  /// choix, le coach ne voit rien.
  Future<void> _answer(bool accept) async {
    setState(() => _busy = true);
    try {
      final invite = _invite;
      final r = invite != null
          ? await coacheeCall({'action': 'claim', 'accept': accept, ...invite.params}, fresh: true)
          : await coacheeCall({'action': 'answer', 'accept': accept}, fresh: true);
      if (r['ok'] != true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showClosingSnackBar(
              SnackBar(content: Text(coachRefusalText(r['reason'] as String?)), duration: const Duration(seconds: 6)));
        }
        return;
      }
      await CoachInviteStore.clear();
      coachLinkChanged.value++;
      await _reload();
      if (accept && mounted && _consent == 'granted' && _domainIds.isEmpty && _domains.isNotEmpty) {
        await _editSharing();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showClosingSnackBar(SnackBar(content: Text(coachRefusalText(null))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _domains = widget.logic?.state.activeDomains ??
          await FirestoreSync().fetchDomains();
      await _readInvite();
      final r = await coacheeCall({'action': 'getLink'});
      _linked = r['linked'] == true;
      if (_linked) {
        _coachName = (r['coachName'] as String?) ?? 'Ton coach';
        _consent = (r['consent'] as String?) ?? 'pending';
        final sharing = (r['sharing'] as Map?) ?? const {};
        _domainIds =
            (sharing['domainIds'] as List?)?.cast<String>() ?? <String>[];
        _granularity =
            sharing['granularity'] == 'detail' ? 'detail' : 'status';
        _shareState = sharing['state'] == true;
        _shareGames = sharing['games'] == true;
        _shareSleep = sharing['sleep'] == true;
      }
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Éditeur de périmètre : domaines OPT-IN + granularité, validés serveur.
  Future<void> _editSharing() async {
    final domains = _domains;
    final selected = _domainIds.toSet();
    var granularity = _granularity;
    var shareState = _shareState;
    var shareGames = _shareGames;
    var shareSleep = _shareSleep;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setLocal) {
        final cs = Theme.of(ctx).colorScheme;
        Widget granCard(String value, String title, String body) {
          final sel = granularity == value;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => setLocal(() => granularity = value),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      width: 2, color: sel ? cs.primary : cs.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(body,
                        style: TextStyle(
                            fontSize: 11.5,
                            color: cs.onSurface.withOpacity(.65))),
                  ],
                ),
              ),
            ),
          );
        }

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              20, 4, 20, 24 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Ce que $_coachName verra',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                  'Il voit ce que tu as fait, pas tes états. Un domaine non '
                  'partagé n\'apparaît nulle part, même agrégé.',
                  style: TextStyle(
                      fontSize: 13.5, color: cs.onSurface.withOpacity(.6))),
              const SizedBox(height: 16),
              Text('DOMAINES PARTAGÉS',
                  style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .8,
                      color: cs.onSurface.withOpacity(.45))),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final d in domains)
                    FilterChip(
                      selected: selected.contains(d.id),
                      onSelected: (v) => setLocal(() =>
                          v ? selected.add(d.id) : selected.remove(d.id)),
                      label: Text(d.name),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              if (selected.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                      'Aucun domaine partagé : ton coach ne verra rien, '
                      'même pas les statuts.',
                      style: TextStyle(
                          fontSize: 11.5,
                          fontStyle: FontStyle.italic,
                          color: cs.onSurface.withOpacity(.5))),
                ),
              const SizedBox(height: 14),
              Text('GRANULARITÉ',
                  style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .8,
                      color: cs.onSurface.withOpacity(.45))),
              const SizedBox(height: 8),
              Row(children: [
                granCard('status', 'Statuts seulement',
                    'Engagements tenus / en retard. Pas de détail.'),
                const SizedBox(width: 8),
                granCard('detail', 'Détail',
                    'Statuts + heures, relevés et programme du jour.'),
              ]),
              const SizedBox(height: 14),
              Text('MON ÉTAT',
                  style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .8,
                      color: cs.onSurface.withOpacity(.45))),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: shareState,
                onChanged: (v) => setLocal(() => shareState = v),
                title: const Text('Partager mon élan, mes efforts et mon humeur',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                subtitle: Text(
                    'Les pointages de la semaine (élan moyen, fois où j\u2019ai fait quand même). '
                    'Sans ce réglage, il voit mes badges mais pas mes états.',
                    style: TextStyle(fontSize: 11.5, color: cs.onSurface.withOpacity(.65))),
              ),
              const SizedBox(height: 10),
              Text('MES JEUX DE LA JOURNÉE',
                  style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .8,
                      color: cs.onSurface.withOpacity(.45))),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: shareGames,
                onChanged: (v) => setLocal(() => shareGames = v),
                title: const Text('Partager parole tenue, Montre suisse, Métronome, journée posée la veille',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                subtitle: Text(
                    'Une case par jour sur 7 jours : tenu, manqué ou rien à mesurer. Quand la Montre suisse coince, '
                    'il voit le nom de l\u2019activité seulement si son domaine est partagé.',
                    style: TextStyle(fontSize: 11.5, color: cs.onSurface.withOpacity(.65))),
              ),
              const SizedBox(height: 6),
              Text('MON SOMMEIL',
                  style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .8,
                      color: cs.onSurface.withOpacity(.45))),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: shareSleep,
                onChanged: (v) => setLocal(() => shareSleep = v),
                title: const Text('Partager mon sommeil',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                subtitle: Text(
                    'Durée des 7 dernières nuits, dette, heure de coucher face à ton bloc Sommeil, et l\u2019effet '
                    'd\u2019une nuit courte sur ta flemme du lendemain. Désactivé tant que tu ne l\u2019actives pas.',
                    style: TextStyle(fontSize: 11.5, color: cs.onSurface.withOpacity(.65))),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Enregistrer le partage'),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  'Chaque changement est horodaté et journalisé (RGPD).',
                  style: TextStyle(
                      fontSize: 11.5, color: cs.onSurface.withOpacity(.45)),
                ),
              ),
            ],
          ),
        );
      }),
    );
    if (saved != true) return;
    try {
      await coacheeCall({
        'action': 'updateSharing',
        'domainIds': selected.toList(),
        'granularity': granularity,
        'state': shareState,
        'games': shareGames,
        'sleep': shareSleep,
      });
      coachLinkChanged.value++;
      await _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showClosingSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _revoke() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Révoquer le partage ?'),
        content: const Text(
            'Ton coach perd immédiatement tout accès, y compris à '
            'l\'historique. Tu gardes l\'app et toutes tes données. '
            'Tu pourras ré-accepter plus tard via un nouveau lien.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Révoquer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await coacheeCall({'action': 'revoke'});
      coachLinkChanged.value++;
      await _reload();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showClosingSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  /// Ce que le coach voit et ne voit pas, d'après le partage en cours.
  Widget _sharedList(ColorScheme cs) {
    final any = _domainIds.isNotEmpty;
    final seen = <(bool, String, String)>[
      (any, 'Tes objectifs et tes engagements', 'dans les domaines partagés : titre, échéance, au rythme ou en retard ; tes routines, avec leur compte'),
      (any && _granularity == 'detail', 'Ton temps et ton programme', 'heures faites sur heures promises, relevés, blocs du jour (un rendez-vous sans domaine reste sans titre), nombre d\u2019idées en attente'),
      (any, 'Tes badges', 'paliers obtenus ; séries des routines des domaines partagés seulement'),
      (_shareState, 'Ton état', 'élan, efforts, humeur de la semaine'),
      (_shareGames, 'Tes jeux de la journée', 'parole tenue, Montre suisse, Métronome, posé la veille'),
      (_shareSleep, 'Ton sommeil', 'durée, dette, heure de coucher, effet sur le lendemain'),
    ];
    Widget row(bool on, String title, String sub) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(on ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                size: 18, color: on ? cs.primary : cs.onSurface.withOpacity(.35)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700, color: on ? null : cs.onSurface.withOpacity(.5))),
                Text(on ? sub : 'non partagé · $sub',
                    style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(.55))),
              ]),
            ),
          ]),
        );
    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(bottom: 4, top: 6),
          child: Text(t,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .8, color: cs.onSurface.withOpacity(.45))),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: label('CE QUE ${_coachName.toUpperCase()} VOIT')),
        const InfoDot(kRuleCoachSharing),
      ]),
      for (final (_, t, sub) in seen.where((e) => e.$1)) row(true, t, sub),
      if (seen.every((e) => !e.$1)) Text('Rien pour l\u2019instant.', style: TextStyle(fontSize: 13, color: cs.onSurface.withOpacity(.55))),
      const SizedBox(height: 8),
      label('CE QU\u2019IL NE VOIT PAS'),
      for (final (_, t, sub) in seen.where((e) => !e.$1)) row(false, t, sub),
      row(false, 'Les domaines que tu ne partages pas', 'nulle part, même agrégés dans un total'),
      row(false, 'Le texte de tes idées et de tes notes', 'ni ta boîte d\u2019idées, ni le détail de tes actions'),
      row(false, 'De quoi télécharger tes données', 'il lit le cockpit, il n\u2019exporte rien'),
    ]);
  }

  /// L'invitation : se connecter d'abord si besoin, puis répondre.
  Widget _inviteCard(ColorScheme cs) {
    if (!_anonymous) return _answerCard(cs, _inviteCoach, granted: _inviteGranted);
    final state = widget.logic?.state;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('$_inviteCoach te propose de t’accompagner',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, height: 1.25)),
      const SizedBox(height: 8),
      Text(
          'Connecte-toi d’abord : le lien se fait avec ton compte, et tes données sont sauvegardées. '
          'Tu pourras répondre juste après.',
          style: TextStyle(fontSize: 14, height: 1.4, color: cs.onSurface.withOpacity(.65))),
      const SizedBox(height: 12),
      if (state != null && widget.onSignedIn != null) ...[
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) ...[
          AppleSignInTile(sync: FirestoreSync(), state: state, onDataChanged: widget.onSignedIn!),
          const Divider(height: 20),
        ],
        EmailSignInTile(sync: FirestoreSync(), state: state, onDataChanged: widget.onSignedIn!),
      ],
    ]);
  }

  Widget _answerCard(ColorScheme cs, String coach, {required bool granted}) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(granted ? 'Relier ton app à $coach' : '$coach te propose de t’accompagner',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, height: 1.25)),
          const SizedBox(height: 8),
          Text(
              granted
                  ? 'Tu as déjà accepté. Il reste à relier ce compte, puis à choisir ce que tu partages.'
                  : 'Accepter ne partage rien : tu choisis juste après quels domaines il voit. '
                      'Tu peux tout couper à n’importe quel moment.',
              style: TextStyle(fontSize: 14, height: 1.4, color: cs.onSurface.withOpacity(.65))),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('coach-accept'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            onPressed: _busy ? null : () => _answer(true),
            child: Text(granted ? 'Relier mon compte' : 'Accepter'),
          ),
          TextButton(
            key: const ValueKey('coach-refuse'),
            onPressed: _busy ? null : () => _answer(false),
            child: Text('Refuser', style: TextStyle(color: cs.onSurface.withOpacity(.6))),
          ),
        ],
      );

  Widget _codeField(ColorScheme cs) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: TextField(
              key: const ValueKey('coach-code'),
              controller: _codeCtrl,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              onSubmitted: (_) => _useCode(),
              decoration: InputDecoration(
                labelText: 'Code de ton coach',
                hintText: 'ABCD-EFGH',
                errorText: _codeError,
                errorMaxLines: 3,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: FilledButton(
                key: const ValueKey('coach-code-ok'), onPressed: _useCode, child: const Text('Valider')),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final domainNames = {for (final d in _domains) d.id: d.name};

    return Scaffold(
      appBar: AppBar(title: const Text('Mon coach')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                          'Impossible de joindre le serveur — tire pour '
                          'réessayer.\n($_error)',
                          style: TextStyle(fontSize: 12.5, color: cs.error)),
                    ),
                  if (_invite != null)
                    _inviteCard(cs)
                  else if (!_linked) ...[
                    Icon(Icons.supervisor_account_outlined,
                        size: 40, color: cs.onSurface.withOpacity(.25)),
                    const SizedBox(height: 12),
                    Text(
                      'Pas de coach relié pour l\'instant.\n\n'
                      'Ton coach t\'envoie un lien et un code. Ouvre le lien '
                      'sur ce téléphone, ou tape le code ici. Accepter ne '
                      'partage rien : tu choisis ensuite ce qu\'il voit.',
                      style: TextStyle(
                          fontSize: 14, color: cs.onSurface.withOpacity(.65)),
                    ),
                    _codeField(cs),
                  ] else if (_consent == 'granted') ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cs.primaryContainer.withOpacity(.3),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_coachName,
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          if (_domainIds.isEmpty)
                            Text(
                                _domains.isEmpty
                                    ? 'Le lien est actif, mais il ne voit encore rien. Crée d\'abord tes domaines de vie, puis reviens choisir ce que tu partages.'
                                    : 'Le lien est actif, mais il ne voit encore RIEN, même pas les statuts. À toi de choisir.',
                                style: TextStyle(fontSize: 13, color: cs.onSurface.withOpacity(.7)))
                          else
                            Text('Domaines partagés : ${_domainIds.map((id) => domainNames[id] ?? '…').join(' · ')}',
                                style: TextStyle(fontSize: 13, color: cs.onSurface.withOpacity(.7))),
                          const SizedBox(height: 12),
                          Row(children: [
                            FilledButton(
                              onPressed: _editSharing,
                              child: Text(_domainIds.isEmpty
                                  ? 'Choisir ce que je partage'
                                  : 'Modifier le partage'),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed: _revoke,
                              child: Text('Révoquer',
                                  style: TextStyle(color: cs.error)),
                            ),
                          ]),
                        ],
                      ),
                    ),
                    const CoachMessagesSection(),
                    const SizedBox(height: 18),
                    _sharedList(cs),
                  ] else if (_consent == 'pending')
                    _answerCard(cs, _coachName, granted: false)
                  else ...[
                    Text(
                      '$_coachName ne voit rien : le lien est coupé. Pour '
                      'reprendre, demande-lui un nouveau lien ou un code.',
                      style: TextStyle(
                          fontSize: 14, color: cs.onSurface.withOpacity(.65)),
                    ),
                    _codeField(cs),
                    const CoachMessagesSection(),
                  ],
                  const SizedBox(height: 24),
                  Center(
                    child: Text(
                      'Consentement explicite, granulaire, révocable — '
                      'à tout moment, en deux taps, sans préavis.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurface.withOpacity(.45)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
