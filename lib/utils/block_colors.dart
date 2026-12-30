import 'package:flutter/material.dart';
import 'package:productivitwo_v1/models.dart';
import 'package:productivitwo_v1/utils/domain_colors.dart';
import 'package:productivitwo_v1/utils/planning.dart' show kTimeBlockColors;

/// Couleur d'un bloc du programme, la même en liste et en frise : bloc de temps, puis domaine de
/// son activité, puis domaine de son projet. Null = bloc sans domaine.
Color? blockDomainColor(ScheduleBlock b, {required List<Activity> activities, required List<Project> projects, required List<Domain> domains}) =>
    kTimeBlockColors[b.timeBlock] ??
    domainColor(activities.where((a) => a.id == b.activityId).firstOrNull?.domainId, domains) ??
    domainColor(projects.where((p) => p.id == b.projectId).firstOrNull?.domainId, domains);
