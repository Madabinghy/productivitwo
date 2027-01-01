import 'package:flutter/material.dart';

/// Un sujet des Paramètres, replié par défaut.
class SettingsGroup extends StatelessWidget {
  final String id;
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> children;
  const SettingsGroup({super.key, required this.id, required this.icon, required this.title, required this.subtitle, required this.children});

  @override
  Widget build(BuildContext context) => Theme(
        // Sans les deux traits qu'un groupe ouvert dessine.
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey('settings-$id'),
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(left: 12, bottom: 8),
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          children: children,
        ),
      );
}
