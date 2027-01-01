import 'dart:math' as math;

import 'package:productivitwo_v1/utils/hours_rank.dart';

/// L'avancée de l'histoire des rangs. L'épisode du rang SUIVANT se construit en sept pièces, au fil des 4 h qui y mènent ; un rang
/// tenu [kRankKeepDays] jours de suite est acquis : ses épisodes, et ceux d'avant, ne repartent plus.
const kRankKeepDays = 21;
const kEpisodePieces = 7;

/// Le plus haut rang tenu [kRankKeepDays] fins de journée d'affilée ; [levels] = un rang par jour clos, du plus ancien au dernier.
int keptRank(List<int> levels) {
  var best = 0;
  for (var i = kRankKeepDays; i <= levels.length; i++) {
    best = math.max(best, levels.sublist(i - kRankKeepDays, i).reduce(math.min));
  }
  return best;
}

/// Depuis combien de jours clos le rang [level] est tenu.
int heldDays(List<int> levels, int level) {
  var n = 0;
  while (n < levels.length && levels[levels.length - 1 - n] >= level) {
    n++;
  }
  return n;
}

/// acquired = ne repart plus · reached = gagné, à tenir · building = en cours · lost = déjà vu, à regagner · hidden = à découvrir.
enum EpisodeState { acquired, reached, building, lost, hidden }

class RankStoryNow {
  final HoursRank rank;

  /// Le plus haut rang acquis, et depuis combien de jours le suivant est tenu.
  final int kept, streak;
  final int? top;

  /// Le minimum : le rang ne bouge plus.
  final bool frozen;

  /// Un chrono d'heures actives tourne : la pièce se soude.
  final bool live;
  const RankStoryNow({required this.rank, this.kept = 0, this.streak = 0, this.top, this.frozen = false, this.live = false});

  /// Les épisodes entiers.
  int get done => math.max(rank.level, kept);

  /// L'épisode en cours ; null quand l'histoire est complète.
  int? get next => done >= kRankMax ? null : done + 1;

  /// Ses pièces déjà soudées (4,3 = la cinquième est commencée). Sous un rang acquis, il attend que ce rang soit repris.
  double get pieces => rank.level < kept ? 0 : rank.progress * kEpisodePieces;
  int get toNextMin => next == null ? 0 : math.max(0, rankFloorMin(next!) - rank.activeMin);

  EpisodeState stateOf(int n) => n <= kept
      ? EpisodeState.acquired
      : n <= rank.level
          ? EpisodeState.reached
          : n == next
              ? EpisodeState.building
              : rankUnlocked(n, top)
                  ? EpisodeState.lost
                  : EpisodeState.hidden;

  /// Un titre ne se lit qu'une fois son rang atteint.
  bool known(int n) => n <= done || rankUnlocked(n, top);
}
