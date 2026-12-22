import 'package:flutter/material.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Politique de confidentialité')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
        children: [
          Text(
            'Politique de confidentialité — Productivitwo',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800,
                color: cs.onSurface),
          ),
          const SizedBox(height: 4),
          Text('Dernière mise à jour : 22 décembre 2026',
              style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(.5))),
          const SizedBox(height: 24),
          _section('1. Qui est responsable ?',
              'Productivitwo est une application de productivité et de coaching développée et exploitée par Emeric Edmond, responsable du traitement. Contact : emeric.edmond@gmail.com'),
          _section('2. Les données traitées',
              'L\'application enregistre ce que vous y mettez et ce que son usage produit :\n'
              '\n'
              '• Compte : identifiant technique et, si vous vous connectez, votre adresse email (avec Apple, elle peut être masquée)\n'
              '• Organisation : domaines, projets, actions, routines, objectifs, programme, chronos, idées et notes\n'
              '• Suivis facultatifs : sommeil, sport et séances de musculation, poids ou autres relevés, repas et courses, état du moment, dépenses et rentrées d\'argent, habitudes que vous voulez arrêter\n'
              '• Technique : jeton de notification de l\'appareil et journaux de fonctionnement du serveur\n'
              '\n'
              'Les suivis facultatifs n\'existent que si vous les remplissez. L\'application ne lit pas Apple Santé ni Health Connect, vos contacts, votre position ou votre compte bancaire. Elle ne contient ni publicité, ni outil de suivi publicitaire.'),
          _section('3. À quoi elles servent',
              'Vos données servent à faire fonctionner l\'application : afficher vos suivis, les synchroniser entre vos appareils, vous envoyer les rappels choisis, répondre à vos demandes et, si vous l\'avez accepté, vous accompagner avec un coach. Elles ne sont ni vendues, ni louées, ni utilisées pour de la publicité.\n'
              '\n'
              'Les bases légales sont l\'exécution du service que vous demandez et, pour les données sensibles, le partage avec un coach, l\'assistant IA et Google Agenda, votre consentement.'),
          _section('4. Votre coach',
              'Un coach ne voit rien tant que vous n\'avez pas accepté son invitation. Vous choisissez ensuite ce qu\'il voit, domaine par domaine : engagements, temps et programme, état du moment, jeux de la journée, sommeil. Vos paliers de badges et vos modules allumés lui sont aussi visibles une fois le lien accepté. Il ne voit jamais le texte de vos idées et notes, ni le montant de vos dépenses, ni vos habitudes à arrêter.\n'
              '\n'
              'Vous pouvez modifier ou couper ce partage à tout moment dans Paramètres, « Mon coach ».'),
          _section('5. L\'assistant IA',
              'L\'assistant ORION s\'appuie sur Claude, une intelligence artificielle de la société Anthropic. Il est facultatif : rien ne lui est envoyé avant votre accord, demandé dans l\'application. Avec votre accord, les données utiles à la réponse lui sont transmises : projets, actions, routines, activités et temps passé, programme, idées notées et ce que vous lui écrivez.\n'
              '\n'
              'Vous pouvez retirer cet accord dans Paramètres, « Assistant IA ». Si vous reliez vous-même votre compte Claude à Productivitwo avec un jeton d\'accès, Claude peut lire et modifier les données de votre compte, y compris vos suivis, jusqu\'à ce que vous supprimiez ce jeton.'),
          _section('6. Google Agenda',
              'Si vous connectez Google Agenda, l\'application lit vos événements pour les montrer dans votre programme, y écrit vos blocs et lit la liste de vos agendas pour vous laisser en choisir un. Vous pouvez vous déconnecter dans l\'application : l\'accès est alors révoqué.\n'
              '\n'
              'L\'utilisation des informations reçues des API Google respecte les règles de Google sur les données utilisateur (Google API Services User Data Policy), y compris les exigences d\'utilisation limitée (Limited Use).'),
          _section('7. Les prestataires',
              'Ces services traitent des données pour faire fonctionner Productivitwo :\n'
              '\n'
              '• Google (Firebase et Google Cloud) : connexion, stockage, serveur, notifications\n'
              '• Apple : connexion avec Apple et notifications sur iPhone\n'
              '• Anthropic : assistant IA, seulement avec votre accord\n'
              '• RevenueCat : état d\'un éventuel abonnement\n'
              '• Brevo : envoi des liens de connexion par email\n'
              '• systeme.io : uniquement pour les personnes inscrites à une formation\n'
              '\n'
              'Certains de ces prestataires peuvent traiter des données hors de l\'Union européenne, notamment aux États-Unis.'),
          _section('8. Conservation et suppression',
              'Vos données sont gardées sur votre appareil et sur les serveurs de Google tant que votre compte existe. Vous pouvez supprimer votre compte dans l\'application : Paramètres, « Supprimer mon compte ». Cela efface votre compte et les données enregistrées dessus, coupe le lien avec votre coach et révoque l\'accès à Google Agenda. L\'opération est définitive.\n'
              '\n'
              'Votre coach peut conserver sa propre fiche de suivi (votre email, ses notes, la trace de vos consentements). Des copies techniques peuvent subsister pour une durée limitée dans les journaux et sauvegardes des prestataires.\n'
              '\n'
              'Vous n\'avez plus l\'application ? Demandez la suppression par email à emeric.edmond@gmail.com, depuis l\'adresse de votre compte.'),
          _section('9. Vos droits',
              'Vous pouvez accéder à vos données, les corriger, les supprimer, limiter leur usage, vous y opposer, retirer un consentement et les récupérer (Paramètres, « Mes données », pour en télécharger une copie). Écrivez à emeric.edmond@gmail.com. Vous pouvez aussi saisir la CNIL (www.cnil.fr).'),
          _section('10. Modifications',
              'Cette politique peut évoluer. La date de mise à jour figure en haut. Un changement important vous sera signalé dans l\'application.'),
        ],
      ),
    );
  }

  Widget _section(String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(body,
              style: const TextStyle(fontSize: 14, height: 1.5)),
        ],
      ),
    );
  }
}
