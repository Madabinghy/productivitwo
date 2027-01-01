import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:productivitwo_v1/catalog/rank_story.dart';
import 'package:productivitwo_v1/utils/hours_rank.dart';
import 'package:productivitwo_v1/utils/rank_story.dart';
import 'package:productivitwo_v1/utils/week_hours.dart' show spanExact;
import 'package:productivitwo_v1/widgets/fiche.dart';
import 'package:productivitwo_v1/widgets/udarnik_view.dart' show showBigCard;
import 'package:productivitwo_v1/widgets/weld.dart';
import 'package:productivitwo_v1/widgets/weld_card.dart';

const _gold = Color(0xFFFFB45C);
const _title = 'L’histoire de Micha';

/// Un épisode avec ses [pieces] soudées. [live] = la pièce en cours se soude ; [gain] = la dernière pièce se soude sous les yeux.
class EpisodeView extends StatefulWidget {
  final int rank;
  final double pieces, width;
  final bool live, gain, acquired;
  const EpisodeView({super.key, required this.rank, this.pieces = kEpisodePieces + .0, required this.width, this.live = false, this.gain = false, this.acquired = false});

  @override
  State<EpisodeView> createState() => _EpisodeViewState();
}

class _EpisodeViewState extends State<EpisodeView> with TickerProviderStateMixin {
  late final _weld = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200), value: 1);
  final _beat = ValueNotifier(0);
  late final Ticker _loop = createTicker((_) => _beat.value++);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !widget.gain) return;
    _started = true;
    if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) _weld.forward(from: 0);
  }

  @override
  void dispose() {
    _weld.dispose();
    _loop.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.width, art = kRankStory[widget.rank - 1].svg, whole = widget.pieces >= kEpisodePieces;
    final live = widget.live && !whole && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (live != _loop.isActive) live ? _loop.start() : _loop.stop();
    final paint = CustomPaint(
      size: Size.square(w),
      painter: _EpisodePainter(
        art: WeldPieces.of(art)!,
        // En grand et fini, le dessin lui-même est posé par-dessus : plus net que son image.
        frameOnly: whole && w > 140 && !widget.gain,
        acquired: widget.acquired,
        at: () => widget.pieces - (1 - _weld.value),
        arc: () => live ? weldArc(reflectBeats()) : (_weld.isAnimating ? 1 : 0),
        repaint: Listenable.merge([_weld, _beat, WeldPieces.ready]),
      ),
    );
    return RepaintBoundary(
      child: whole && w > 140 && !widget.gain
          ? Stack(alignment: Alignment.center, children: [paint, SvgPicture.string(art, width: w * .88, height: w * .88)])
          : paint,
    );
  }
}

class _EpisodePainter extends CustomPainter {
  final WeldPieces art;
  final bool frameOnly, acquired;
  final double Function() at, arc;
  _EpisodePainter({required this.art, required this.frameOnly, required this.acquired, required this.at, required this.arc, required Listenable repaint}) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final v = at(), box = RRect.fromRectAndRadius(const Rect.fromLTWH(1.5, 1.5, 97, 97), const Radius.circular(12));
    canvas.drawRRect(box, Paint()..shader = ui.Gradient.radial(const Offset(50, 50), 68, const [Color(0xFF26372E), Color(0xFF101A15)]));
    if (!frameOnly) {
      canvas.save();
      canvas.translate(6, 6);
      canvas.scale(.88);
      paintWeldPieces(canvas, art, v, force: arc(), big: size.width > 140);
      canvas.restore();
    }
    canvas.drawRRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = acquired ? 3 : 1.6
          ..color = acquired ? _gold : (v >= kEpisodePieces ? const Color(0xFF8A6238) : const Color(0xFF3A4D43)));
  }

  @override
  bool shouldRepaint(covariant _EpisodePainter o) => true;
}

String _s(int n, String word) => '$n $word${n > 1 ? 's' : ''}';

/// « 4 pièces sur 7 · encore 1 h 50 actives ».
String storyProgressLine(RankStoryNow s) {
  if (s.next == null) return 'L’histoire est complète.';
  if (s.rank.level < s.kept) return 'Reprends le rang ${s.kept} pour continuer.';
  final n = s.pieces.floor();
  return '${_s(n, 'pièce')} sur $kEpisodePieces · ${s.frozen ? 'figé pendant Le minimum' : 'encore ${spanExact(s.toNextMin)} actives'}';
}

/// « 11 épisodes acquis · l'épisode 12 : 9 jours sur 21 ».
String storyKeptLine(RankStoryNow s) {
  final have = s.kept == 0 ? 'Rien d’acquis encore' : '${_s(s.kept, 'épisode')} acquis';
  if (s.kept >= kRankMax) return 'Les $kRankMax épisodes sont acquis.';
  return s.streak == 0 ? have : '$have · l’épisode ${s.kept + 1} : ${_s(s.streak, 'jour')} sur $kRankKeepDays';
}

/// Sa place en tête de l'atelier et de la liste des rangs.
class RankStoryRow extends StatelessWidget {
  final RankStoryNow story;
  final VoidCallback onTap;
  const RankStoryRow({super.key, required this.story, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, n = story.next ?? kRankMax;
    return Material(
      color: cs.onSurface.withValues(alpha: .06),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: const Key('rank-story-row'),
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            EpisodeView(rank: n, pieces: story.next == null ? kEpisodePieces + .0 : story.pieces, width: 104, live: story.live),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.onSurface)),
                const SizedBox(height: 2),
                Text('Épisode $n sur $kRankMax', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _gold)),
                const SizedBox(height: 6),
                Text(storyProgressLine(story), style: TextStyle(fontSize: 13, height: 1.35, color: cs.onSurface.withValues(alpha: .65))),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: cs.onSurface.withValues(alpha: .5)),
          ]),
        ),
      ),
    );
  }
}

Future<void> showRankStory(BuildContext context, {required Listenable listenable, required RankStoryNow Function() story}) => showFiche<void>(
      context,
      builder: (ctx, scroll) => ListenableBuilder(listenable: listenable, builder: (ctx, _) => RankStoryView(story: story(), scroll: scroll)),
    );

/// L'histoire : l'épisode qui se construit en grand, ce qui est acquis, puis les épisodes déjà vécus, chapitre par chapitre.
class RankStoryView extends StatelessWidget {
  final RankStoryNow story;
  final ScrollController? scroll;
  const RankStoryView({super.key, required this.story, this.scroll});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, s = story, n = s.next;
    final mute = cs.onSurface.withValues(alpha: .65);
    final known = [for (final e in kRankStory) if (s.known(e.rank)) e];
    return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 4, 20, 32), children: [
      FicheHeader(title: _title, chip: '${s.done} / $kRankMax', chipColor: _gold),
      const SizedBox(height: 14),
      if (n != null) ...[
        Center(
          child: GestureDetector(
            key: const Key('story-building'),
            onTap: s.known(n) ? () => showEpisode(context, kRankStory[n - 1], s) : null,
            child: EpisodeView(rank: n, pieces: s.pieces, width: 220, live: s.live),
          ),
        ),
        const SizedBox(height: 12),
        Text(s.known(n) ? '$n · ${kRankStory[n - 1].title}' : 'Épisode $n', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: cs.onSurface)),
        const SizedBox(height: 2),
        Text(storyProgressLine(s), key: const Key('story-progress'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _gold)),
        const SizedBox(height: 16),
      ],
      _Kept(story: s),
      for (var c = 0; c < kRankChapters.length; c++)
        if (known.any((e) => e.chapter == c)) ...[
          FicheTitle('CHAPITRE ${c + 1} · ${kRankChapters[c].toUpperCase()}'),
          for (final e in known) if (e.chapter == c) _EpisodeRow(episode: e, story: s),
        ],
      if (known.length < kRankMax)
        Padding(
          padding: const EdgeInsets.only(top: 18),
          child: Text('La suite se découvre au rang ${known.length + 1}.', key: const Key('story-next'), textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: mute)),
        ),
    ]);
  }
}

/// Le rang qu'on est en train de rendre définitif : une case par jour tenu.
class _Kept extends StatelessWidget {
  final RankStoryNow story;
  const _Kept({required this.story});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, days = math.min(story.streak, kRankKeepDays);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: cs.onSurface.withValues(alpha: .06), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(storyKeptLine(story), key: const Key('story-kept'), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurface)),
        if (story.kept < kRankMax) ...[
          const SizedBox(height: 10),
          Row(children: [
            for (var i = 0; i < kRankKeepDays; i++)
              Expanded(
                child: Container(
                  height: 8,
                  margin: EdgeInsets.only(right: i == kRankKeepDays - 1 ? 0 : (i % 7 == 6 ? 6 : 2)),
                  decoration: BoxDecoration(color: i < days ? _gold : cs.onSurface.withValues(alpha: .14), borderRadius: BorderRadius.circular(2)),
                ),
              ),
          ]),
        ],
        const SizedBox(height: 10),
        Text('Un rang tenu 3 semaines de suite est acquis : son épisode et ceux d’avant ne repartent plus.',
            style: TextStyle(fontSize: 12.5, height: 1.35, color: cs.onSurface.withValues(alpha: .65))),
      ]),
    );
  }
}

class _EpisodeRow extends StatelessWidget {
  final RankEpisode episode;
  final RankStoryNow story;
  const _EpisodeRow({required this.episode, required this.story});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, e = episode, st = story.stateOf(e.rank);
    final gone = st == EpisodeState.lost || st == EpisodeState.building, acquired = st == EpisodeState.acquired;
    return InkWell(
      key: ValueKey('story-${e.rank}'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => showEpisode(context, e, story),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Opacity(opacity: gone ? .3 : 1, child: EpisodeView(rank: e.rank, width: 92, acquired: acquired)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${e.rank} · ${e.title}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: cs.onSurface.withValues(alpha: gone ? .6 : 1))),
              const SizedBox(height: 3),
              Text(e.text, style: TextStyle(fontSize: 13, height: 1.35, color: cs.onSurface.withValues(alpha: gone ? .5 : .75))),
              if (gone || acquired)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(acquired ? 'Acquis' : 'À regagner', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: acquired ? _gold : cs.onSurface.withValues(alpha: .6))),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Un épisode en grand, avec son texte.
Future<void> showEpisode(BuildContext context, RankEpisode e, RankStoryNow s) {
  final st = s.stateOf(e.rank), whole = st == EpisodeState.acquired || st == EpisodeState.reached;
  return showBigCard(context, EpisodeFace(episode: e, width: 310, pieces: whole || st == EpisodeState.lost ? kEpisodePieces + .0 : s.pieces, acquired: st == EpisodeState.acquired), null, '', key: const Key('story-big'));
}

/// Le dessin et son texte sur fond sombre.
class EpisodeFace extends StatelessWidget {
  final RankEpisode episode;
  final double width, pieces;
  final bool gain, acquired;
  const EpisodeFace({super.key, required this.episode, required this.width, this.pieces = kEpisodePieces + .0, this.gain = false, this.acquired = false});

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        EpisodeView(rank: episode.rank, width: width, pieces: pieces, gain: gain, acquired: acquired),
        const SizedBox(height: 14),
        SizedBox(width: 310, child: Text('${episode.rank} · ${episode.title}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: Colors.white))),
        const SizedBox(height: 6),
        SizedBox(width: 310, child: Text(episode.text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.4, color: Color(0xFFD6E8DE)))),
      ]);
}

/// Un rang gagné : la dernière pièce de son épisode se soude, l'Udarnik gagne la sienne en parallèle. Un épisode déjà acquis
/// était entier : il se montre sans se refaire.
Future<void> showRankEpisode(BuildContext context, {required int to, required int kept, required String line, required Widget udarnik, required String pieces, VoidCallback? onStory}) => showBigCard(
      context,
      Column(mainAxisSize: MainAxisSize.min, children: [
        EpisodeFace(episode: kRankStory[to - 1], width: 270, gain: to > kept, acquired: to <= kept),
        const SizedBox(height: 16),
        SizedBox(
          width: 310,
          child: Row(children: [
            udarnik,
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(line, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)),
                const SizedBox(height: 2),
                Text(pieces, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _gold)),
              ]),
            ),
          ]),
        ),
      ]),
      null,
      '',
      key: const Key('rank-change'),
      action: onStory == null ? null : ('Lire l’histoire', onStory),
    );
