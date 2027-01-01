import 'package:productivitwo_v1/catalog/rank_story_drawings.dart';

/// L'histoire des 25 rangs (2027-01-01, idée d'Emeric) : Micha part de la brouette où il fait la sieste. Un rang = un épisode,
/// cinq chapitres de cinq rangs. Le mot « Udarnik » n'apparaît qu'au dernier : ne rien annoncer avant.
class RankEpisode {
  final int rank;
  final String title, text;
  const RankEpisode(this.rank, this.title, this.text);
  String get svg => kRankStoryDrawings[rank - 1];
  int get chapter => (rank - 1) ~/ 5;
}

const kRankChapters = ['L’apprenti', 'L’élève', 'Le métier', 'La forge', 'La légende'];

const kRankStory = [
  RankEpisode(1, 'La sieste', 'Micha a trouvé la meilleure place de l’usine : la brouette. Il a de grands projets. Il les commence demain.'),
  RankEpisode(2, 'Le réveil qui sonne', 'Le réveil sonne. Micha le déteste. Mais aujourd’hui, une jambe est déjà hors du lit.'),
  RankEpisode(3, 'La porte de l’atelier', 'De la lumière sort de l’atelier. Il voulait juste jeter un œil. Il entre.'),
  RankEpisode(4, 'Perdu entre les machines', 'On lui a donné un plan. Il le tient sûrement à l’envers. Personne n’a ri, sauf lui.'),
  RankEpisode(5, 'La première étincelle', 'Un éclair, un petit bruit, et ses yeux s’ouvrent grand. Cette nuit-là, il n’a pas pensé à la brouette.'),
  RankEpisode(6, 'Chaque matin à l’heure', 'Six heures pile, sa gamelle à la main. Le gardien ne lui demande plus son nom.'),
  RankEpisode(7, 'Le seau renversé', 'Deux cents boulons par terre, tout l’atelier qui regarde. Il les a tous ramassés, et il est revenu le lendemain.'),
  RankEpisode(8, 'Les gants trop grands', 'On lui a donné ses propres gants. Ils sont trop grands. « Tu grandiras », a dit la cheffe.'),
  RankEpisode(9, 'Le premier cordon', 'Ce n’est pas droit, ce n’est pas beau, mais ça tient. Il l’a montré à tout le monde, deux fois.'),
  RankEpisode(10, 'Le tabouret', 'Le premier objet fait de ses mains. Il monte dessus. Il attend. Le tabouret tient debout.'),
  RankEpisode(11, 'Le carnet', 'La casquette est bleue maintenant. Le soir, sous la lampe, il dessine ce qui n’existe pas encore.'),
  RankEpisode(12, 'La nuit au chaudron', 'Le village aura froid demain si le chaudron ne repart pas. Il est reparti à quatre heures du matin.'),
  RankEpisode(13, 'Le pont', 'Les gens passent dessus sans y penser. C’est le plus beau compliment qu’on fait à un pont.'),
  RankEpisode(14, 'La tempête', 'Le vent poussait la poutre, Micha poussait le vent. Au matin, la poutre était toujours là. Lui aussi.'),
  RankEpisode(15, 'Le trousseau de clés', 'La cheffe lui a tendu les clés sans rien dire. Il ouvre l’atelier le matin, maintenant.'),
  RankEpisode(16, 'Le marteau', 'La barbe a poussé, la forge est à lui. Le fer écoute quand il frappe.'),
  RankEpisode(17, 'La cloche du village', 'On l’entend à trois vallées d’ici. Les enfants jurent qu’elle sonne son prénom.'),
  RankEpisode(18, 'Le fourneau', 'Mille deux cents degrés. Il y cuit ses œufs sur une pelle. L’équipe a pris l’habitude de passer à midi.'),
  RankEpisode(19, 'La locomotive', 'Onze mille pièces, une seule clé, et de la patience. Il la remonte boulon par boulon.'),
  RankEpisode(20, 'En route', 'Elle a toussé, craché, puis elle est partie. Il a klaxonné tout le long, sans aucune raison.'),
  RankEpisode(21, 'Le grand chantier', 'Il ne porte plus les poutres, il montre où elles vont. On le suit, parce qu’il les a toutes portées.'),
  RankEpisode(22, 'L’élève à son tour', 'Un gamin dormait dans la brouette. Micha n’a rien dit. Il lui a tendu un fer à souder.'),
  RankEpisode(23, 'La médaille', 'Il ne savait pas où regarder. Ce soir-là, elle a servi à caler une table à l’atelier.'),
  RankEpisode(24, 'L’affiche', 'C’est bien lui, là, sur le mur. « Je n’ai pas le nez comme ça », a-t-il dit. Si, exactement comme ça.'),
  RankEpisode(25, 'Le poing levé', 'On dit qu’un Udarnik ne se fatigue jamais. C’est faux. Il se souvient juste de la brouette, et il y retourne.'),
];
