import 'dart:math' as math;

import 'package:aurora_drilling_report/data/local/db/app_database.dart';
import 'package:aurora_drilling_report/features/auth/presentation/employee_form_screen.dart';
import 'package:aurora_drilling_report/features/auth/presentation/fuel_form_screen.dart';
import 'package:aurora_drilling_report/features/auth/presentation/materiel_form_screen.dart';
import 'package:aurora_drilling_report/features/auth/presentation/recap_screen.dart';
import 'package:aurora_drilling_report/shared/providers/app_providers.dart';
import 'package:aurora_drilling_report/shared/providers/report_draft_provider.dart';
import 'package:aurora_drilling_report/shared/widgets/confirm_delete_dialog.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

class _ProductionTimeLogDraft {
  _ProductionTimeLogDraft({
    required this.category,
    this.selectedTaskOdooId,
    String heureDebut = '',
    String heureFin = '',
    String codeTache = '',
    String holeNo = '',
    String fromDe = '',
    String toA = '',
    String total = '',
    String commentaire = '',
    String distance = '',
    String duree = '',
  }) {
    this.heureDebut.text = heureDebut;
    this.heureFin.text = heureFin;
    this.codeTache.text = codeTache;
    this.holeNo.text = holeNo;
    this.fromDe.text = fromDe;
    this.toA.text = toA;
    this.total.text = total;
    this.commentaire.text = commentaire;
    this.distance.text = distance;
    this.duree.text = duree;
  }

  factory _ProductionTimeLogDraft.fromReportDraft(
    ReportTimeLogDraft draft,
    String category,
  ) {
    return _ProductionTimeLogDraft(
      category: category,
      selectedTaskOdooId: draft.selectedTaskOdooId,
      heureDebut: draft.heureDebut,
      heureFin: draft.heureFin,
      codeTache: draft.codeTache,
      holeNo: draft.holeNo,
      fromDe: draft.fromDe,
      toA: draft.toA,
      total: draft.total,
      commentaire: draft.commentaire,
      distance: draft.distance,
      duree: draft.duree,
    );
  }

  final String category;
  int? selectedTaskOdooId;
  final TextEditingController heureDebut = TextEditingController();
  final TextEditingController heureFin = TextEditingController();
  final TextEditingController codeTache = TextEditingController();
  final TextEditingController holeNo = TextEditingController();
  final TextEditingController fromDe = TextEditingController();
  final TextEditingController toA = TextEditingController();
  final TextEditingController total = TextEditingController();
  final TextEditingController commentaire = TextEditingController();
  final TextEditingController distance = TextEditingController();
  final TextEditingController duree = TextEditingController();

  ReportTimeLogDraft toReportDraft() {
    return ReportTimeLogDraft(
      heureDebut: heureDebut.text.trim(),
      heureFin: heureFin.text.trim(),
      codeTache: codeTache.text.trim(),
      holeNo: holeNo.text.trim(),
      fromDe: fromDe.text.trim(),
      toA: toA.text.trim(),
      total: total.text.trim(),
      commentaire: commentaire.text.trim(),
      distance: distance.text.trim(),
      duree: duree.text.trim(),
      selectedTaskOdooId: selectedTaskOdooId,
    );
  }

  void dispose() {
    heureDebut.dispose();
    heureFin.dispose();
    codeTache.dispose();
    holeNo.dispose();
    fromDe.dispose();
    toA.dispose();
    total.dispose();
    commentaire.dispose();
    distance.dispose();
    duree.dispose();
  }
}

class _ActivityProgressSegment {
  const _ActivityProgressSegment({
    required this.label,
    required this.category,
    required this.durationHours,
  });

  final String label;
  final String category;
  final double durationHours;
}

/// Construit la liste des trous proposes dans le champ "Hole No.".
///
/// Ordre de priorite : trous de la feuille en cours (pas encore forcement
/// enregistres), puis trous recents enregistres, puis trous connus du serveur.
/// Les valeurs vides et les doublons (insensibles a la casse) sont ignores.
/// [limit] vaut 3 par defaut.
List<String> buildHoleSuggestions({
  required Iterable<String> draftHoles,
  required Iterable<String> recentHoles,
  required Iterable<String> knownHoles,
  required String query,
  int limit = 3,
}) {
  if (limit <= 0) {
    return const [];
  }
  final normalizedQuery = query.trim().toLowerCase();
  final suggestions = <String>[];
  final seen = <String>{};

  void addCandidate(String value) {
    if (suggestions.length >= limit) {
      return;
    }
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final key = trimmed.toLowerCase();
    if (seen.contains(key)) {
      return;
    }
    if (normalizedQuery.isNotEmpty && !key.contains(normalizedQuery)) {
      return;
    }
    seen.add(key);
    suggestions.add(trimmed);
  }

  for (final hole in draftHoles) {
    addCandidate(hole);
    if (suggestions.length >= limit) {
      return suggestions;
    }
  }
  for (final hole in recentHoles) {
    addCandidate(hole);
    if (suggestions.length >= limit) {
      return suggestions;
    }
  }
  for (final hole in knownHoles) {
    addCandidate(hole);
    if (suggestions.length >= limit) {
      break;
    }
  }
  return suggestions;
}

class ProductionScreen extends ConsumerStatefulWidget {
  const ProductionScreen({
    super.key,
    required this.quart,
    required this.dateText,
    required this.projectOdooId,
    required this.projectDateDJ,
    required this.projectDateDN,
    required this.foreuseOdooId,
    required this.locationOdooId,
    this.currentFeuilleLocalId,
    this.initialEditIndex,
  });

  final String quart;
  final String dateText;
  final int projectOdooId;
  final double? projectDateDJ;
  final double? projectDateDN;
  final int foreuseOdooId;
  final int locationOdooId;
  final int? currentFeuilleLocalId;
  final int? initialEditIndex;

  @override
  ConsumerState<ProductionScreen> createState() => _ProductionScreenState();
}

class _ProductionScreenState extends ConsumerState<ProductionScreen> {
  static const List<String> _categories = ['NOH', 'DOWN', 'DELAY', 'STANDBY'];
  static const Map<String, String> _categoryLabels = {
    'NOH': 'Net Operating Hours',
    'DOWN': 'PANNE / DOWN',
    'DELAY': 'RETARD / DELAY',
    'STANDBY': 'ATTENTE / STANDBY',
  };
  static const Map<String, String> _categoryCodes = {
    'NOH': '1',
    'DELAY': '2',
    'DOWN': '3',
    'STANDBY': '4',
  };
  static const String _drillingActivityCode = '3';
  static const String _specialActivityCode = '5';

  static const Color _accentOrange = Color(0xFFF18E28);
  static const Color _designNavy = Color(0xFF13233F);
  static const Color _textDark = Color(0xFF18243E);
  static const Color _muted = Color(0xFF69758C);
  static const Color _border = Color(0xFFD7DFEA);
  static const Color _softBg = Color(0xFFFDF8E1);

  bool get _isNightShift =>
      widget.quart.toLowerCase().contains('night') ||
      widget.quart.toLowerCase().contains('nuit');

  String get _quartShort => _isNightShift ? 'Nuit' : 'Jour';

  String _categoryLabel(String category) =>
      _categoryLabels[category] ?? category;

  final List<_ProductionTimeLogDraft> _timeLogs = [];
  List<Task> _tasks = [];
  List<MaterialReference> _materialReferences = const [];
  List<int> _projectDrillingTaskIds = const [];
  List<String> _projectDrillingTypes = const [];
  List<String> _recentHoleNos = const [];
  Map<String, int> _projectHoleProgressMap = const {};
  Map<int, List<String>> _materialTagMap = const {};
  Project? _project;
  Equipment? _foreuse;
  Location? _location;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_initialize);
  }

  @override
  void dispose() {
    // Ne pas appeler _persistDraft() ici : il fait ref.read(...notifier), et ref
    // est deja invalide pendant finalizeTree -> StateError "Cannot use ref after
    // the widget was disposed". Le draft est deja persiste a chaque onChanged.
    for (final log in _timeLogs) {
      log.dispose();
    }
    super.dispose();
  }

  Future<void> _initialize() async {
    final db = ref.read(appDatabaseProvider);
    final tasks = await db.getAllTasks();
    final projects = await db.getAllProjects();
    final equipments = await db.getAllEquipments();
    final locations = await db.getAllLocations();
    final materialReferences = await db.getAllMaterialReferences();
    materialReferences.sort(
      (a, b) =>
          a.description.toLowerCase().compareTo(b.description.toLowerCase()),
    );
    final draft = ref.read(reportDraftProvider);
    final projectDrillingTaskIds = await ref
        .read(projectDrillingTaskStoreProvider)
        .getTaskIdsForProject(widget.projectOdooId);
    final projectHoleProgressMap = await ref
        .read(projectHoleProgressStoreProvider)
        .getHoleProgressForProject(widget.projectOdooId);
    final projectDrillingTypes = await ref
        .read(projectDrillingTypeStoreProvider)
        .getDrillingTypesForProject(widget.projectOdooId);
    final materialTagMapRaw = await ref
        .read(materialTagStoreProvider)
        .readMap();
    final materialTagMap = materialTagMapRaw.map(
      (key, value) => MapEntry(int.tryParse(key) ?? 0, value),
    );
    final recentHoleNos = await db.getRecentHoleNosByProject(
      projectOdooId: widget.projectOdooId,
      limit: 1,
    );

    final sameContext =
        draft.projectOdooId == widget.projectOdooId &&
        draft.foreuseOdooId == widget.foreuseOdooId &&
        draft.locationOdooId == widget.locationOdooId &&
        draft.dateText == widget.dateText &&
        draft.quart == widget.quart;

    final restoredLogs = sameContext
        ? draft.timeLogs
              .map(
                (row) => _ProductionTimeLogDraft.fromReportDraft(
                  row,
                  _resolveTaskCategory(
                    _findTaskById(tasks, row.selectedTaskOdooId),
                    fallbackCode: row.codeTache,
                  ),
                ),
              )
              .toList()
        : <_ProductionTimeLogDraft>[];

    if (!mounted) {
      return;
    }

    setState(() {
      _tasks = tasks;
      _materialReferences = materialReferences;
      _projectDrillingTaskIds = projectDrillingTaskIds;
      _projectDrillingTypes = projectDrillingTypes;
      _recentHoleNos = recentHoleNos;
      _projectHoleProgressMap = projectHoleProgressMap;
      _materialTagMap = materialTagMap;
      _project = _findByOdooId<Project>(
        projects,
        widget.projectOdooId,
        (item) => item.odooId,
      );
      _foreuse = _findByOdooId<Equipment>(
        equipments,
        widget.foreuseOdooId,
        (item) => item.odooId,
      );
      _location = _findByOdooId<Location>(
        locations,
        widget.locationOdooId,
        (item) => item.odooId,
      );
      _timeLogs
        ..clear()
        ..addAll(restoredLogs);
      _loading = false;
    });

    if (_timeLogs.isNotEmpty) {
      _rechainFrom(0);
      _persistDraft();
    }

    if (widget.initialEditIndex != null &&
        widget.initialEditIndex! >= 0 &&
        widget.initialEditIndex! < _timeLogs.length) {
      Future.microtask(() => _editLog(widget.initialEditIndex!));
    }
  }

  T? _findByOdooId<T>(List<T> items, int? id, int Function(T) pickId) {
    if (id == null) {
      return null;
    }
    for (final item in items) {
      if (pickId(item) == id) {
        return item;
      }
    }
    return null;
  }

  Task? _findTaskById(List<Task> tasks, int? taskId) {
    if (taskId == null) {
      return null;
    }
    for (final task in tasks) {
      if (task.odooId == taskId) {
        return task;
      }
    }
    return null;
  }

  Task? _findTaskByLog(_ProductionTimeLogDraft log) {
    return _findTaskById(_tasks, log.selectedTaskOdooId);
  }

  String _resolveTaskCategory(Task? task, {String? fallbackCode}) {
    final categoryCode = (task?.categorie ?? '').trim();
    for (final entry in _categoryCodes.entries) {
      if (entry.value == categoryCode) {
        return entry.key;
      }
    }

    final directCategory = (task?.categorie ?? '').trim().toUpperCase();
    if (_categories.contains(directCategory)) {
      return directCategory;
    }

    final fallbackCategory = (task?.typeTache ?? '').trim().toUpperCase();
    if (_categories.contains(fallbackCategory)) {
      return fallbackCategory;
    }

    final values = <String>[
      task?.categorie ?? '',
      task?.typeTache ?? '',
      task?.categorieActivity ?? '',
      task?.typeActivite ?? '',
      task?.libelle ?? '',
      fallbackCode ?? '',
    ];

    for (final category in _categories) {
      final normalizedCategory = category.toUpperCase();
      for (final value in values) {
        if (value.toUpperCase().contains(normalizedCategory)) {
          return category;
        }
      }
    }
    return 'NOH';
  }

  List<Task> _tasksForCategory(String category, {String? nohType}) {
    return _tasks
        .where((task) {
          final categoryCode = _categoryCodes[category];
          final taskCategoryCode = (task.categorie ?? '').trim();

          if (categoryCode != null) {
            if (taskCategoryCode != categoryCode) {
              return false;
            }
          } else if (_resolveTaskCategory(task) != category) {
            return false;
          }

          final activityCode = (task.categorieActivity ?? '').trim();
          final activityLabel = (task.typeActivite ?? '').trim().toLowerCase();
          final isSpecialActivity =
              activityCode == _specialActivityCode ||
              activityLabel == 'special';

          if ((category == 'DELAY' || category == 'STANDBY') &&
              isSpecialActivity) {
            return false;
          }

          if (category == 'NOH' && nohType != null) {
            if (nohType == 'DRILLING') {
              if (activityCode != _drillingActivityCode) {
                return false;
              }
              return _projectDrillingTaskIds.contains(task.odooId);
            }
            return activityCode != _drillingActivityCode;
          }
          return true;
        })
        .toList(growable: false);
  }

  void _persistDraft() {
    if (!mounted) {
      return;
    }
    ref
        .read(reportDraftProvider.notifier)
        .setTimeLogs(
          _timeLogs.map((row) => row.toReportDraft()).toList(growable: false),
        );
    Future.microtask(_autoSaveTimeLogs);
  }

  Future<void> _autoSaveTimeLogs() async {
    // Le microtask planifie par _persistDraft peut s'executer apres la
    // destruction de l'ecran : ref n'est plus utilisable a ce moment-la.
    if (!mounted) {
      return;
    }
    final draft = ref.read(reportDraftProvider);
    final feuilleLocalId = draft.currentFeuilleLocalId;
    if (feuilleLocalId == null) {
      return;
    }

    final uuid = const Uuid();
    final rows = _timeLogs
        .map((row) {
          return <String, dynamic>{
            'mobile_uuid': uuid.v4(),
            'item': row.codeTache.text.trim(),
            'tache_odoo_id': row.selectedTaskOdooId,
            'hole_no': row.holeNo.text.trim().isEmpty
                ? null
                : row.holeNo.text.trim(),
            'note': row.commentaire.text.trim().isEmpty
                ? null
                : row.commentaire.text.trim(),
            'date_d': _persistHour(row.heureDebut.text),
            'date_f': _persistHour(row.heureFin.text),
            // rr est une duree : ne jamais la ramener dans le poste.
            'rr': _parseHour(row.duree.text.trim()),
            'distance': int.tryParse(row.distance.text.trim()),
            'from_dim': int.tryParse(row.fromDe.text.trim()),
            'to_dim': int.tryParse(row.toA.text.trim()),
            'total_dim': int.tryParse(row.total.text.trim()),
            'sequence': 10 * (_timeLogs.indexOf(row) + 1),
          };
        })
        .where((row) => (row['item'] as String).isNotEmpty)
        .toList(growable: false);

    await ref
        .read(appDatabaseProvider)
        .replaceFeuilleLignesDraft(feuilleLocalId: feuilleLocalId, rows: rows);
  }

  bool _isDrillingLog(_ProductionTimeLogDraft log) {
    final task = _findTaskByLog(log);
    if (task == null) {
      return false;
    }
    return (task.categorie ?? '').trim() == _categoryCodes['NOH'] &&
        (task.categorieActivity ?? '').trim() == _drillingActivityCode;
  }

  /// Plus grand `A` des lignes de forage d'un trou.
  ///
  /// Quand [beforeIndex] est fourni (edition ou insertion), seules les lignes
  /// qui PRECEDENT la ligne concernee representent une progression deja
  /// realisee. Les lignes suivantes sont des successeurs : elles ne doivent
  /// jamais servir a bloquer la modification d'une passe anterieure.
  int? _maxToDimFromCurrentDraft(
    String holeNo, {
    int? excludeIndex,
    int? beforeIndex,
  }) {
    final normalizedHole = holeNo.trim().toLowerCase();
    if (normalizedHole.isEmpty) {
      return null;
    }

    int? maxToDim;
    for (var index = 0; index < _timeLogs.length; index++) {
      if (beforeIndex != null) {
        if (index >= beforeIndex) {
          continue;
        }
      } else if (excludeIndex != null && index == excludeIndex) {
        continue;
      }
      final row = _timeLogs[index];
      if (!_isDrillingLog(row)) {
        continue;
      }
      if (row.holeNo.text.trim().toLowerCase() != normalizedHole) {
        continue;
      }
      final toDim = int.tryParse(row.toA.text.trim());
      if (toDim == null) {
        continue;
      }
      if (maxToDim == null || toDim > maxToDim) {
        maxToDim = toDim;
      }
    }
    return maxToDim;
  }

  /// Prochain `A` de forage sur le meme trou, en demarrant a [fromIndex].
  /// Avec [deepest], parcourt tous les successeurs et renvoie le plus grand.
  int? _nextDrillingToDim(
    String holeNo,
    int fromIndex, {
    bool deepest = false,
  }) {
    final normalizedHole = holeNo.trim().toLowerCase();
    if (normalizedHole.isEmpty || fromIndex < 0) {
      return null;
    }

    int? result;
    for (var index = fromIndex; index < _timeLogs.length; index++) {
      final row = _timeLogs[index];
      if (!_isDrillingLog(row) ||
          row.holeNo.text.trim().toLowerCase() != normalizedHole) {
        continue;
      }
      final toDim = int.tryParse(row.toA.text.trim());
      if (toDim == null) {
        continue;
      }
      if (!deepest) {
        return toDim;
      }
      if (result == null || toDim > result) {
        result = toDim;
      }
    }
    return result;
  }

  List<String> _holeSuggestions(String query, {int? excludeIndex}) {
    // Les trous de la feuille en cours d'abord (du plus recent au plus ancien) :
    // ils ne sont pas encore forcement enregistres en base.
    final draftHoles = <String>[];
    for (var index = _timeLogs.length - 1; index >= 0; index--) {
      if (excludeIndex != null && index == excludeIndex) {
        continue;
      }
      draftHoles.add(_timeLogs[index].holeNo.text);
    }

    return buildHoleSuggestions(
      draftHoles: draftHoles,
      recentHoles: _recentHoleNos,
      knownHoles: _projectHoleProgressMap.keys,
      query: query,
      limit: 1,
    );
  }

  Future<int?> _maxToDimForHole(
    String holeNo, {
    int? excludeIndex,
    int? beforeIndex,
  }) async {
    final normalizedHole = holeNo.trim();
    if (normalizedHole.isEmpty) {
      return null;
    }

    // Si on edite une ligne existante sur ce meme trou, on recupere sa valeur
    // actuelle. Elle sert a filtrer le serverMax : si la ligne editee est
    // (probablement) l'origine du serverMax, on ne doit pas se bloquer soi-meme.
    int? editedLineToDim;
    if (excludeIndex != null &&
        excludeIndex >= 0 &&
        excludeIndex < _timeLogs.length) {
      final row = _timeLogs[excludeIndex];
      if (row.holeNo.text.trim().toLowerCase() ==
          normalizedHole.toLowerCase()) {
        editedLineToDim = int.tryParse(row.toA.text.trim());
      }
    }

    final values = <int>[];
    int? serverMax;
    for (final entry in _projectHoleProgressMap.entries) {
      if (entry.key.trim().toLowerCase() == normalizedHole.toLowerCase()) {
        serverMax = entry.value;
        break;
      }
    }
    // Un serverMax deja couvert par une ligne de la feuille en cours ne vient
    // pas d'une feuille precedente : c'est cette feuille qui l'a produit lors
    // d'une synchronisation anterieure. Le garder bloquerait la correction
    // d'une passe anterieure (ex. 10->20 / 20->30, serverMax = 30).
    // En edition les successeurs commencent apres la ligne modifiee ; en
    // insertion ils commencent a la position visee (la ligne y est decalee).
    final int? successorStart;
    if (excludeIndex != null) {
      successorStart = excludeIndex + 1;
    } else if (beforeIndex != null) {
      successorStart = beforeIndex;
    } else {
      successorStart = null;
    }
    final successorMax =
        successorStart != null
            ? _nextDrillingToDim(
              normalizedHole,
              successorStart,
              deepest: true,
            )
            : null;
    final shouldIgnoreServerMax =
        serverMax != null &&
        ((editedLineToDim != null && serverMax <= editedLineToDim) ||
            (successorMax != null && serverMax <= successorMax));
    if (serverMax != null && !shouldIgnoreServerMax) {
      values.add(serverMax);
    }

    // Guard : si le widget est deja dispose (ex : user a ferme le dialog
    // pendant le await d'un appel precedent), ref est inutilisable →
    // "Cannot use ref after the widget was disposed".
    if (!mounted) {
      return values.isEmpty ? null : (values..sort()).last;
    }

    // Utiliser draft.currentFeuilleLocalId (mis a jour par _autoSaveTimeLogs)
    // plutot que widget.currentFeuilleLocalId (fige a la construction du widget,
    // null pour une feuille nouvellement creee et jamais rafraichi).
    final currentFeuilleLocalId =
        ref.read(reportDraftProvider).currentFeuilleLocalId ??
        widget.currentFeuilleLocalId;
    final db = ref.read(appDatabaseProvider);
    final localMax = await db.getLocalMaxToDimForHole(
      projectOdooId: widget.projectOdooId,
      holeNo: normalizedHole,
      excludeFeuilleLocalId: currentFeuilleLocalId,
    );
    if (localMax != null) {
      values.add(localMax);
    }

    final draftMax = _maxToDimFromCurrentDraft(
      normalizedHole,
      excludeIndex: excludeIndex,
      beforeIndex: beforeIndex,
    );
    if (draftMax != null) {
      values.add(draftMax);
    }

    if (values.isEmpty) {
      return null;
    }
    values.sort();
    return values.last;
  }

  bool _isMaterialAlreadyAdded(int materialOdooId) {
    final materielLogs = ref.read(reportDraftProvider).materielLogs;
    return materielLogs.any((item) => item.materialOdooId == materialOdooId);
  }

  List<String> _forageTagsForCurrentProject() {
    final tags = <String>{};
    for (final type in _projectDrillingTypes) {
      final normalized = type.trim().toUpperCase();
      if (normalized.isEmpty) {
        continue;
      }
      if (normalized.startsWith('FORAGE ')) {
        tags.add(normalized);
        continue;
      }
      if (normalized.startsWith('DRILLING ')) {
        tags.add(normalized.replaceFirst('DRILLING ', 'FORAGE '));
        continue;
      }
      tags.add(normalized);
    }
    return tags.toList(growable: false);
  }

  bool _hasRequiredTaggedMaterial(String functionTag) {
    final normalizedFunctionTag = functionTag.trim().toUpperCase();
    final allowedForageTags = _forageTagsForCurrentProject();
    final materielLogs = ref.read(reportDraftProvider).materielLogs;

    for (final item in materielLogs) {
      final materialOdooId = item.materialOdooId;
      if (materialOdooId == null) {
        continue;
      }
      final tags = (_materialTagMap[materialOdooId] ?? const [])
          .map((tag) => tag.trim().toUpperCase())
          .toList(growable: false);
      if (!tags.contains(normalizedFunctionTag)) {
        continue;
      }
      if (allowedForageTags.isEmpty || tags.any(allowedForageTags.contains)) {
        return true;
      }
    }
    return false;
  }

  Future<String?> _pickQuickMaterialQuantity() async {
    // Le controller n'est PAS dispose : le disposer via addPostFrameCallback
    // apres showDialog est unsafe car l'animation de fermeture du dialog dure
    // ~300ms et le TextField rebuild plusieurs fois pendant cette periode.
    // Le disposer maintenant provoque "TextEditingController was used after
    // being disposed". Le GC nettoie automatiquement en fin de fonction.
    final controller = TextEditingController(text: '1');

    final quantity = await showDialog<String>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            void updateQuantity(int delta) {
              final currentVal = int.tryParse(controller.text) ?? 0;
              final nextVal = currentVal + delta;
              if (nextVal < 0) {
                return;
              }
              setDialogState(() {
                controller.text = nextVal.toString();
              });
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              title: const Text(
                'Quantite',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              content: SizedBox(
                width: 320,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: const Color(0xFFE5E7EB)),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: IntrinsicHeight(
                        child: Row(
                          children: [
                            Container(width: 4, color: const Color(0xFF1E3A5F)),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.remove,
                                size: 18,
                                color: Colors.redAccent,
                              ),
                              onPressed: () => updateQuantity(-1),
                            ),
                            Expanded(
                              child: TextField(
                                controller: controller,
                                textAlign: TextAlign.center,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                                decoration: const InputDecoration(
                                  hintText: 'Quantite',
                                  border: InputBorder.none,
                                  isDense: true,
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.add,
                                size: 18,
                                color: Colors.green,
                              ),
                              onPressed: () => updateQuantity(1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  onPressed: () {
                    final value = controller.text.trim();
                    if (value.isEmpty || value == '0') {
                      return;
                    }
                    // Retirer le focus proprement AVANT le pop, sans passer
                    // par FocusScope.of(context) qui peut affecter des scopes
                    // parents (activity dialog, etc.) et provoquer l'assertion
                    // _dependents.isEmpty. primaryFocus est le focus courant
                    // le plus local (le TextField quantite).
                    FocusManager.instance.primaryFocus?.unfocus();
                    Navigator.of(context, rootNavigator: true).pop(value);
                  },
                  child: const Text('Valider'),
                ),
              ],
            );
          },
        );
      },
    );
    return quantity;
  }

  Future<bool> _openQuickMaterialPicker({
    String? requiredFunctionTag,
    String? dialogTitle,
    String? emptyMessage,
  }) async {
    final allowedForageTags = _forageTagsForCurrentProject();
    final normalizedFunctionTag = requiredFunctionTag?.trim().toUpperCase();

    bool matchesMaterialTags(MaterialReference material) {
      final tags = (_materialTagMap[material.odooId] ?? const [])
          .map((tag) => tag.trim().toUpperCase())
          .toList(growable: false);

      if (normalizedFunctionTag != null &&
          normalizedFunctionTag.isNotEmpty &&
          !tags.contains(normalizedFunctionTag)) {
        return false;
      }

      if (allowedForageTags.isEmpty) {
        return normalizedFunctionTag == null ||
            normalizedFunctionTag.isEmpty ||
            tags.contains(normalizedFunctionTag);
      }

      return tags.any(allowedForageTags.contains);
    }

    final selectedMaterial = await showDialog<MaterialReference>(
      context: context,
      builder: (context) {
        final controller = TextEditingController();
        var filtered = _materialReferences
            .where(
              (material) =>
                  !_isMaterialAlreadyAdded(material.odooId) &&
                  matchesMaterialTags(material),
            )
            .toList(growable: false);

        return StatefulBuilder(
          builder: (context, setDialogState) {
            void applyFilter(String query) {
              final normalized = query.trim().toLowerCase();
              setDialogState(() {
                filtered = _materialReferences
                    .where((material) {
                      if (_isMaterialAlreadyAdded(material.odooId) ||
                          !matchesMaterialTags(material)) {
                        return false;
                      }
                      if (normalized.isEmpty) {
                        return true;
                      }
                      final haystack =
                          '${material.reference ?? ''} ${material.description}'
                              .toLowerCase();
                      return haystack.contains(normalized);
                    })
                    .toList(growable: false);
              });
            }

            // Approche bulletproof : SingleChildScrollView englobe TOUT.
            // La liste a une hauteur BORNEE (max 300px, virtualisee) donc jamais
            // de freeze meme avec 1000 items. Si la hauteur totale (titre +
            // recherche + liste + bouton) depasse l'espace du dialog, le tout
            // devient scrollable → AUCUN overflow possible.
            final mq = MediaQuery.of(context);
            final keyboardOpen = mq.viewInsets.bottom > 0;

            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              insetPadding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: keyboardOpen ? 8 : 24,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(
                    bottom: mq.viewInsets.bottom.clamp(0.0, 32.0),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          dialogTitle ?? 'Ajouter un materiel',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: controller,
                          onChanged: applyFilter,
                          decoration: InputDecoration(
                            hintText: 'Rechercher',
                            prefixIcon: const Icon(Icons.search),
                            isDense: true,
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (filtered.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: Text(
                                emptyMessage ?? 'Aucun materiel disponible.',
                              ),
                            ),
                          )
                        else
                          // Hauteur bornee : le contenu de la liste occupe
                          // au plus 300px ou (nb items * 72), le plus petit
                          // des deux. ListView.builder virtualise, donc pas
                          // de freeze meme avec beaucoup d'items.
                          SizedBox(
                            height: math.min(filtered.length * 72.0, 300.0),
                            child: ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (context, index) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final material = filtered[index];
                                return Material(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(16),
                                  child: ListTile(
                                    dense: true,
                                    title: Text(
                                      material.reference?.isNotEmpty == true
                                          ? material.reference!
                                          : '--',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    subtitle: Text(material.description),
                                    trailing: const Icon(
                                      Icons.add_circle_outline_rounded,
                                    ),
                                    onTap: () {
                                      FocusManager.instance.primaryFocus
                                          ?.unfocus();
                                      Navigator.of(
                                        context,
                                        rootNavigator: true,
                                      ).pop(material);
                                    },
                                  ),
                                );
                              },
                            ),
                          ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Fermer'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (!mounted || selectedMaterial == null) {
      return false;
    }

    final quantityText = await _pickQuickMaterialQuantity();
    if (!mounted || quantityText == null) {
      return false;
    }

    final quantity = double.tryParse(quantityText) ?? 0;
    if (quantity <= 0) {
      return false;
    }

    final draft = ref.read(reportDraftProvider);
    final updatedMaterielLogs = [
      ...draft.materielLogs,
      ReportMaterielDraft(
        materialOdooId: selectedMaterial.odooId,
        description: selectedMaterial.description,
        serie: selectedMaterial.reference ?? '',
        quantite: quantity == quantity.roundToDouble()
            ? quantity.toInt().toString()
            : quantity.toString(),
      ),
    ];

    // Notifier Riverpod immediatement : setMaterielLogs met a jour un provider
    // que le dialog d'activite ne watch pas directement (il utilise ref.read
    // dans _hasRequiredTaggedMaterial via setModalState). Le notify est donc
    // sans effet sur des widgets en cours de demontage.
    ref.read(reportDraftProvider.notifier).setMaterielLogs(updatedMaterielLogs);
    return true;
  }

  double? _parseHour(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final parts = trimmed.split(':');
    if (parts.length != 2) {
      return null;
    }
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) {
      return null;
    }
    return hour + (minute / 60.0);
  }

  String _formatHour(double value) {
    final totalMinutes = (value * 60).round();
    // Minuit pile s'affiche 24:00 : c'est la valeur attendue par Odoo.
    // Au-dela, on reprend l'affichage d'une horloge (00:01, 00:05...).
    if (totalMinutes == 24 * 60) {
      return '24:00';
    }
    final hours = ((totalMinutes ~/ 60) % 24).toString().padLeft(2, '0');
    final minutes = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$hours:$minutes';
  }

  String _formatDuration(double value) {
    final totalMinutes = (value * 60).round();
    final hours = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final minutes = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$hours:$minutes';
  }

  double _shiftStart() {
    if (widget.quart == 'Night/Nuit') {
      return widget.projectDateDN ?? 0.0;
    }
    return widget.projectDateDJ ?? 0.0;
  }

  double _shiftEnd() {
    if (widget.quart == 'Night/Nuit') {
      final start = _shiftStart();
      final rawEnd = widget.projectDateDJ ?? start;
      return rawEnd <= start ? rawEnd + 24.0 : rawEnd;
    }
    return widget.projectDateDN ?? _shiftStart();
  }

  double _normalizeForShift(double value) {
    if (widget.quart != 'Night/Nuit') {
      return value;
    }
    final shiftStart = _shiftStart();
    return value < shiftStart ? value + 24.0 : value;
  }

  /// Heure affichee sous forme d'horloge (00:05 apres minuit) mais enregistree
  /// avec le decalage du poste de nuit (24.083...), attendu par Odoo.
  double? _persistHour(String text) {
    final value = _parseHour(text.trim());
    return value == null ? null : _normalizeForShift(value);
  }

  String _shiftStartText() => _formatHour(_shiftStart());

  String _shiftEndText() => _formatHour(_shiftEnd());

  String _nextStartText() {
    if (_timeLogs.isNotEmpty) {
      final previousEnd = _timeLogs.last.heureFin.text.trim();
      if (previousEnd.isNotEmpty) {
        return previousEnd;
      }
    }
    return _shiftStartText();
  }

  int _clampLogIndex(int index) {
    if (index < 0) {
      return 0;
    }
    if (index > _timeLogs.length) {
      return _timeLogs.length;
    }
    return index;
  }

  String _insertStartText(int index) {
    final safeIndex = _clampLogIndex(index);
    if (safeIndex == 0) {
      return _shiftStartText();
    }
    final previousEnd = _timeLogs[safeIndex - 1].heureFin.text.trim();
    return previousEnd.isEmpty ? _shiftStartText() : previousEnd;
  }

  String _insertEndText(int index, String startText) {
    final safeIndex = _clampLogIndex(index);
    if (safeIndex < _timeLogs.length) {
      final nextStart = _timeLogs[safeIndex].heureDebut.text.trim();
      if (nextStart.isNotEmpty && _isEndAllowed(startText, nextStart)) {
        return nextStart;
      }
    }
    return _defaultEndText(startText);
  }

  String _defaultEndText(String startText, {int minutesToAdd = 15}) {
    final start = _parseHour(startText);
    if (start == null) {
      return startText;
    }

    final startMinutes = (_normalizeForShift(start) * 60).round();
    final shiftEndMinutes = (_shiftEnd() * 60).round();
    final targetMinutes = startMinutes + minutesToAdd;
    final boundedMinutes = targetMinutes > shiftEndMinutes
        ? shiftEndMinutes
        : targetMinutes;
    return _formatHour(boundedMinutes / 60.0);
  }

  String _adjustEndText(
    String startText,
    String currentEndText,
    int minutesDelta,
  ) {
    final start = _parseHour(startText);
    if (start == null) {
      return currentEndText;
    }

    final currentEnd = _parseHour(currentEndText);
    final fallbackEnd = _parseHour(_defaultEndText(startText));
    final startMinutes = (_normalizeForShift(start) * 60).round();
    final shiftEndMinutes = (_shiftEnd() * 60).round();
    final baseMinutes = currentEnd != null
        ? (_normalizeForShift(currentEnd) * 60).round()
        : (fallbackEnd != null
              ? (_normalizeForShift(fallbackEnd) * 60).round()
              : startMinutes);
    final adjustedMinutes = baseMinutes + minutesDelta;
    final boundedMinutes = adjustedMinutes < startMinutes
        ? startMinutes
        : (adjustedMinutes > shiftEndMinutes
              ? shiftEndMinutes
              : adjustedMinutes);
    return _formatHour(boundedMinutes / 60.0);
  }

  String _nowWithinShiftText(String startText) {
    final start = _parseHour(startText);
    if (start == null) {
      return _defaultEndText(startText);
    }

    final now = DateTime.now();
    final nowValue = now.hour + (now.minute / 60.0);
    final normalizedNow = _normalizeForShift(nowValue);
    final startMinutes = (_normalizeForShift(start) * 60).round();
    final shiftEndMinutes = (_shiftEnd() * 60).round();
    final nowMinutes = (normalizedNow * 60).round();
    final boundedMinutes = nowMinutes < startMinutes
        ? startMinutes
        : (nowMinutes > shiftEndMinutes ? shiftEndMinutes : nowMinutes);
    return _formatHour(boundedMinutes / 60.0);
  }

  void _recomputeTotals(_ProductionTimeLogDraft log) {
    final fromValue = double.tryParse(
      log.fromDe.text.trim().replaceAll(',', '.'),
    );
    final toValue = double.tryParse(log.toA.text.trim().replaceAll(',', '.'));
    if (fromValue == null || toValue == null) {
      log.total.text = '';
    } else {
      final delta = toValue - fromValue;
      log.total.text = delta == delta.roundToDouble()
          ? delta.toInt().toString()
          : delta.toStringAsFixed(2);
    }

    final start = _parseHour(log.heureDebut.text);
    final end = _parseHour(log.heureFin.text);
    if (start == null || end == null) {
      log.duree.text = '';
      return;
    }

    final normalizedStart = _normalizeForShift(start);
    final normalizedEnd = _normalizeForShift(end);
    if (normalizedEnd < normalizedStart) {
      log.duree.text = '';
      return;
    }
    log.duree.text = _formatDuration(normalizedEnd - normalizedStart);
  }

  bool _isEndAllowed(String startText, String endText) {
    final start = _parseHour(startText);
    final end = _parseHour(endText);
    if (start == null || end == null) {
      return false;
    }

    final normalizedStart = _normalizeForShift(start);
    final normalizedEnd = _normalizeForShift(end);
    if (normalizedEnd < normalizedStart) {
      return false;
    }
    return normalizedEnd <= _shiftEnd();
  }

  void _rechainFrom(int startIndex) {
    if (_timeLogs.isEmpty) {
      return;
    }

    final safeIndex = startIndex < 0 ? 0 : startIndex;
    for (var index = safeIndex; index < _timeLogs.length; index++) {
      final log = _timeLogs[index];
      log.heureDebut.text = index == 0
          ? _shiftStartText()
          : _timeLogs[index - 1].heureFin.text.trim();

      if (log.heureFin.text.trim().isEmpty ||
          !_isEndAllowed(log.heureDebut.text, log.heureFin.text)) {
        log.heureFin.text = log.heureDebut.text;
      }
      _recomputeTotals(log);
    }
  }

  /// Realigne le `De` des lignes de forage qui suivent [index] sur le meme trou.
  /// Le `A` des successeurs n'est jamais modifie : seule la frontiere entre deux
  /// passes est corrigee (10->20 devient 10->21, 20->30 devient 21->30).
  int _rechainHoleDepthsFrom(int index, _ProductionTimeLogDraft edited) {
    if (index < 0 || index >= _timeLogs.length || !_isDrillingLog(edited)) {
      return 0;
    }
    final holeNo = edited.holeNo.text.trim().toLowerCase();
    if (holeNo.isEmpty) {
      return 0;
    }
    final editedTo = int.tryParse(edited.toA.text.trim());
    if (editedTo == null) {
      return 0;
    }

    var previousTo = editedTo;
    var adjusted = 0;
    for (var i = index + 1; i < _timeLogs.length; i++) {
      final log = _timeLogs[i];
      if (!_isDrillingLog(log) ||
          log.holeNo.text.trim().toLowerCase() != holeNo) {
        continue;
      }
      final nextTo = int.tryParse(log.toA.text.trim());
      if (nextTo == null) {
        continue;
      }
      final alignedFrom = previousTo.toString();
      if (log.fromDe.text.trim() != alignedFrom) {
        log.fromDe.text = alignedFrom;
        adjusted++;
      }
      _recomputeTotals(log);
      previousTo = nextTo;
    }
    return adjusted;
  }

  List<String> _allowedEndTimes(String startText) {
    final start = _parseHour(startText);
    if (start == null) {
      return const [];
    }

    final startMinutes = (_normalizeForShift(start) * 60).round();
    final endMinutes = (_shiftEnd() * 60).round();
    if (endMinutes < startMinutes) {
      return const [];
    }

    final values = <String>[];
    final firstFive = ((startMinutes + 4) ~/ 5) * 5;

    if (firstFive > startMinutes) {
      values.add(_formatHour(startMinutes / 60.0));
    }

    for (var minute = firstFive; minute <= endMinutes; minute += 5) {
      values.add(_formatHour(minute / 60.0));
    }

    final endText = _formatHour(endMinutes / 60.0);
    if (values.isEmpty || values.last != endText) {
      values.add(endText);
    }
    return values;
  }

  void _showMessage(String message, {bool isError = true}) {
    if (isError) {
      showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text(
              'Erreur',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            content: Text(message),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('OK'),
              ),
            ],
          );
        },
      );
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF1F7A1F),
        ),
      );
  }

  Future<String?> _pickEndTime(String startText, {String? currentValue}) async {
    final allowedTimes = _allowedEndTimes(startText);
    if (allowedTimes.isEmpty) {
      return null;
    }

    // Les anciens brouillons peuvent contenir 00:00 pour la fin de poste.
    // La nouvelle selection propose 24:00 : on la preselectionne pour ne pas
    // repartir de l'heure de debut.
    var selectedValue = currentValue ?? '';
    if (selectedValue == '00:00' &&
        !allowedTimes.contains('00:00') &&
        allowedTimes.contains('24:00')) {
      selectedValue = '24:00';
    }
    var selectedIndex = allowedTimes.indexOf(selectedValue);
    if (selectedIndex < 0) {
      selectedIndex = 0;
    }

    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final mq = MediaQuery.of(context);
        final targetHeight = (mq.size.height - mq.viewInsets.bottom) / 3;
        return Container(
          height: targetHeight.clamp(240.0, 380.0),
          padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
          color: Colors.white,
          child: Column(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Colors.grey[200],
                  border: const Border(
                    bottom: BorderSide(color: Colors.black12),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text(
                        'Annuler',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          Navigator.pop(context, allowedTimes[selectedIndex]),
                      child: const Text(
                        'OK',
                        style: TextStyle(
                          color: Colors.blue,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: CupertinoPicker(
                  itemExtent: 40,
                  scrollController: FixedExtentScrollController(
                    initialItem: selectedIndex,
                  ),
                  onSelectedItemChanged: (index) {
                    selectedIndex = index;
                  },
                  children: allowedTimes
                      .map(
                        (time) => Center(
                          child: Text(
                            time,
                            style: const TextStyle(fontSize: 20),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openTaskSelector(
    String category, {
    String? nohType,
    int? insertIndex,
    int? replaceIndex,
  }) async {
    final tasks = _tasksForCategory(category, nohType: nohType);
    if (tasks.isEmpty) {
      final label = nohType == null
          ? _categoryLabel(category)
          : '${_categoryLabel(category)} - $nohType';
      _showMessage(
        'Aucune activite disponible pour $label.\n'
        'Verifie que les donnees ont bien ete synchronisees.',
      );
      return;
    }

    final selectedTask = await _openTaskDialog(
      category: category,
      tasks: tasks,
      nohType: nohType,
    );

    if (selectedTask == null || !mounted) {
      return;
    }

    if (replaceIndex != null) {
      await _replaceActivityTask(
        replaceIndex,
        category: category,
        task: selectedTask,
        nohType: nohType,
      );
      return;
    }

    await _openEventEditor(
      category: category,
      task: selectedTask,
      nohType: nohType,
      insertIndex: insertIndex,
    );
  }

  Future<Task?> _openTaskDialog({
    required String category,
    required List<Task> tasks,
    String? nohType,
  }) {
    return showDialog<Task>(
      context: context,
      builder: (context) {
        final controller = TextEditingController();
        var filtered = List<Task>.from(tasks);

        return StatefulBuilder(
          builder: (context, setDialogState) {
            void applyFilter(String query) {
              final normalized = query.trim().toLowerCase();
              setDialogState(() {
                filtered = tasks
                    .where((task) {
                      final haystack =
                          '${task.libelle} ${task.numItem ?? ''} ${task.typeTache ?? ''} ${task.categorieActivity ?? ''}'
                              .toLowerCase();
                      return haystack.contains(normalized);
                    })
                    .toList(growable: false);
              });
            }

            // Approche bulletproof : SingleChildScrollView + liste hauteur
            // bornee (virtualisee). Le tout scrolle si l'espace du dialog
            // est trop petit → aucun overflow possible.
            final mq = MediaQuery.of(context);
            final keyboardOpen = mq.viewInsets.bottom > 0;

            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              insetPadding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: keyboardOpen ? 8 : 24,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(
                    bottom: mq.viewInsets.bottom.clamp(0.0, 32.0),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          nohType == null
                              ? 'Activites ${_categoryLabel(category)}'
                              : 'Activites ${_categoryLabel(category)} - $nohType',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: controller,
                          onChanged: applyFilter,
                          decoration: InputDecoration(
                            hintText: 'Rechercher',
                            prefixIcon: const Icon(Icons.search),
                            isDense: true,
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (filtered.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: Text('Aucune activite disponible.'),
                            ),
                          )
                        else
                          SizedBox(
                            height: math.min(filtered.length * 72.0, 300.0),
                            child: ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (context, index) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final task = filtered[index];
                                return Material(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(16),
                                  child: ListTile(
                                    dense: true,
                                    title: Text(
                                      task.libelle,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    subtitle: Text(
                                      task.numItem?.isNotEmpty == true
                                          ? 'Code ${task.numItem}'
                                          : 'Sans Code',
                                    ),
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                    ),
                                    onTap: () => Navigator.pop(context, task),
                                  ),
                                );
                              },
                            ),
                          ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Fermer'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openNohTypeSelector({
    int? insertIndex,
    int? replaceIndex,
  }) async {
    final selectedType = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: const Text(
            'NOH',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Choisis la sous-categorie.',
                style: TextStyle(color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _buildNohTypeButton(
                      label: 'Drilling',
                      color: const Color(0xFF0F9D8A),
                      onTap: () => Navigator.pop(context, 'DRILLING'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildNohTypeButton(
                      label: 'Autres',
                      color: const Color(0xFF1E3A5F),
                      onTap: () => Navigator.pop(context, 'AUTRES'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (selectedType == null || !mounted) {
      return;
    }

    await _openTaskSelector(
      'NOH',
      nohType: selectedType,
      insertIndex: insertIndex,
      replaceIndex: replaceIndex,
    );
  }

  Widget _buildNohTypeButton({
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        padding: const EdgeInsets.symmetric(vertical: 24),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openEventEditor({
    required String category,
    required Task task,
    String? nohType,
    _ProductionTimeLogDraft? existingLog,
    int? existingIndex,
    int? insertIndex,
  }) async {
    final isEditing = existingLog != null;
    final originalLog = existingLog;
    final insertStart = insertIndex == null
        ? null
        : _insertStartText(insertIndex);
    final insertEnd = insertIndex == null || insertStart == null
        ? null
        : _insertEndText(insertIndex, insertStart);
    final log = originalLog != null
        ? _ProductionTimeLogDraft(
            category: originalLog.category,
            selectedTaskOdooId: originalLog.selectedTaskOdooId,
            heureDebut: originalLog.heureDebut.text.trim(),
            heureFin: originalLog.heureFin.text.trim(),
            codeTache: originalLog.codeTache.text.trim(),
            holeNo: originalLog.holeNo.text.trim(),
            fromDe: originalLog.fromDe.text.trim(),
            toA: originalLog.toA.text.trim(),
            total: originalLog.total.text.trim(),
            commentaire: originalLog.commentaire.text.trim(),
            distance: originalLog.distance.text.trim(),
            duree: originalLog.duree.text.trim(),
          )
        : _ProductionTimeLogDraft(
            category: category,
            selectedTaskOdooId: task.odooId,
            heureDebut: insertStart ?? _nextStartText(),
            heureFin: insertEnd ?? _nextStartText(),
            codeTache: task.numItem ?? '',
          );

    if (!isEditing) {
      log.selectedTaskOdooId = task.odooId;
      log.codeTache.text = task.numItem ?? '';
    }
    if (log.heureDebut.text.trim().isEmpty) {
      log.heureDebut.text = insertStart ?? _nextStartText();
    }
    if (log.heureFin.text.trim().isEmpty ||
        !_isEndAllowed(log.heureDebut.text, log.heureFin.text)) {
      log.heureFin.text = log.heureDebut.text;
    }
    _recomputeTotals(log);

    // En edition, la ligne elle-meme et ses successeurs ne sont pas une
    // progression deja realisee. En insertion, les lignes a partir de la
    // position visee sont des successeurs. En ajout en fin, insertIndex vaut
    // null et toutes les lignes comptent.
    final progressBeforeIndex = existingIndex ?? insertIndex;

    final effectiveNohType = category == 'NOH'
        ? (nohType ??
              (((task.categorieActivity ?? '').trim() == _drillingActivityCode)
                  ? 'DRILLING'
                  : 'AUTRES'))
        : null;
    final taskCode = (task.numItem ?? '').trim();
    final isNohAutres = category == 'NOH' && effectiveNohType == 'AUTRES';
    final isDown = category == 'DOWN';
    final isStandby = category == 'STANDBY';
    final isDelay = category == 'DELAY';
    final isDelayHoleFromToCode =
        isDelay && (taskCode == '40' || taskCode == '107');
    final isDelayDistanceCode =
        isDelay && (taskCode == '50' || taskCode == '51');
    final isDelayChangeBit = isDelay && taskCode == '41';
    final isDelayChangeHammer = isDelay && taskCode == '42';
    final hideOperationalFields = isNohAutres || isDown || isStandby;

    final showHoleField = isDelay
        ? isDelayHoleFromToCode
        : !hideOperationalFields;
    final showFromToFields = isDelay
        ? isDelayHoleFromToCode
        : !hideOperationalFields;
    final showDistanceField = isDelay
        ? isDelayDistanceCode
        : category != 'NOH' && !hideOperationalFields;
    final useDialogEditor = const {
      'NOH',
      'DOWN',
      'DELAY',
      'STANDBY',
    }.contains(category);
    final isLockedDrillingFromField =
        category == 'NOH' && effectiveNohType == 'DRILLING' && showFromToFields;
    // Le De d'une passe de forage est normalement calcule automatiquement.
    // Il reste protege tant que l'utilisateur n'a pas explicitement accepte
    // l'avertissement : l'accord ne vaut que pour cette ouverture de l'editeur.
    bool drillingFromUnlocked = false;
    final FocusNode drillingFromFocus = FocusNode();
    int? lastKnownToDim;
    var holeProgressInitialized = false;

    Future<void> refreshKnownHoleProgress(
      StateSetter setModalState, {
      bool autofillIfEmpty = false,
      bool forceAutofill = false,
    }) async {
      if (!(category == 'NOH' && effectiveNohType == 'DRILLING')) {
        return;
      }

      final normalizedHole = log.holeNo.text.trim();
      if (normalizedHole.isEmpty) {
        // Defer setModalState pour eviter "dirty widget in wrong build scope"
        // si refreshKnownHoleProgress est appele pendant un rebuild
        // (ex: fermeture du clavier apres tap dans le vide).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setModalState(() {
            lastKnownToDim = null;
          });
        });
        return;
      }

      final int? maxToDim;
      try {
        maxToDim = await _maxToDimForHole(
          normalizedHole,
          excludeIndex: existingIndex,
          beforeIndex: progressBeforeIndex,
        );
      } catch (_) {
        // Peut arriver si le widget est dispose pendant l'await (ref invalide).
        return;
      }
      if (!mounted) {
        return;
      }

      // Defer le setModalState apres la frame en cours. La mutation de
      // log.fromDe.text notifie les listeners du TextField synchronement,
      // ce qui provoque "dirty widget in wrong build scope" si un rebuild
      // (fermeture clavier, changement MediaQuery, etc.) est en cours.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setModalState(() {
          lastKnownToDim = maxToDim;
          final shouldAutofill =
              forceAutofill ||
              (autofillIfEmpty && log.fromDe.text.trim().isEmpty);
          if (shouldAutofill) {
            if (maxToDim != null) {
              log.fromDe.text = maxToDim.toString();
            } else {
              log.fromDe.text = '0';
            }
            _recomputeTotals(log);
          }
        });
      });
    }

    bool isStepEnabled(String field) {
      final hasEnd =
          log.heureFin.text.trim().isNotEmpty &&
          log.heureFin.text.trim() != log.heureDebut.text.trim();
      final hasHole = log.holeNo.text.trim().isNotEmpty;
      final hasFrom = log.fromDe.text.trim().isNotEmpty;
      final hasTo = log.toA.text.trim().isNotEmpty;
      switch (field) {
        case 'end':
          return true;
        case 'hole':
          return hasEnd;
        case 'from':
          return hasEnd && (!showHoleField || hasHole);
        case 'to':
          return hasEnd &&
              (!showHoleField || hasHole) &&
              (!showFromToFields || hasFrom);
        case 'comment':
          return hasEnd &&
              (!showHoleField || hasHole) &&
              (!showFromToFields || (hasFrom && hasTo));
        default:
          return true;
      }
    }

    final shouldSave = await (useDialogEditor
        ? showDialog<bool>(
            context: context,
            builder: (context) {
              return StatefulBuilder(
                builder: (context, setModalState) {
                  Future<void> pickEndTime() async {
                    final picked = await _pickEndTime(
                      log.heureDebut.text.trim(),
                      currentValue: log.heureFin.text.trim(),
                    );
                    if (picked == null) {
                      return;
                    }
                    setModalState(() {
                      log.heureFin.text = picked;
                      _recomputeTotals(log);
                    });
                  }

                  void applyQuickEnd(String value) {
                    setModalState(() {
                      log.heureFin.text = value;
                      _recomputeTotals(log);
                    });
                  }

                  Future<void> openMateriel() async {
                    final added = await _openQuickMaterialPicker();
                    if (!mounted || !added) {
                      return;
                    }
                    setModalState(() {});
                  }

                  Future<void> openTaggedMaterial(
                    String functionTag,
                    String label,
                  ) async {
                    final added = await _openQuickMaterialPicker(
                      requiredFunctionTag: functionTag,
                      dialogTitle: 'Ajouter un $label',
                      emptyMessage: 'Aucun $label disponible pour ce projet.',
                    );
                    if (!mounted || !added) {
                      return;
                    }
                    setModalState(() {});
                  }

                  return AlertDialog(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                    content: SizedBox(
                      width: 620,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _categoryColor(
                                      category,
                                    ).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    category,
                                    style: TextStyle(
                                      color: _categoryColor(category),
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                IconButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  icon: const Icon(Icons.close_rounded),
                                ),
                              ],
                            ),
                            Text(
                              task.libelle,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              task.numItem?.isNotEmpty == true
                                  ? 'Code ${task.numItem}'
                                  : 'Sans Code',
                              style: TextStyle(color: Colors.grey.shade700),
                            ),
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildReadonlyField(
                                    'Heure debut',
                                    log.heureDebut.text.trim(),
                                    inlineLabel: true,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildTapField(
                                    label: 'Heure fin',
                                    value: log.heureFin.text.trim().isEmpty
                                        ? '--:--'
                                        : log.heureFin.text.trim(),
                                    onTap: pickEndTime,
                                    inlineLabel: true,
                                    enabled: true,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _buildQuickTimeButton(
                                  '+5',
                                  () => applyQuickEnd(
                                    _adjustEndText(
                                      log.heureDebut.text.trim(),
                                      log.heureFin.text.trim(),
                                      5,
                                    ),
                                  ),
                                ),
                                _buildQuickTimeButton(
                                  '+10',
                                  () => applyQuickEnd(
                                    _adjustEndText(
                                      log.heureDebut.text.trim(),
                                      log.heureFin.text.trim(),
                                      10,
                                    ),
                                  ),
                                ),
                                _buildQuickTimeButton(
                                  '+15',
                                  () => applyQuickEnd(
                                    _adjustEndText(
                                      log.heureDebut.text.trim(),
                                      log.heureFin.text.trim(),
                                      15,
                                    ),
                                  ),
                                ),
                                _buildQuickTimeButton(
                                  '+30',
                                  () => applyQuickEnd(
                                    _adjustEndText(
                                      log.heureDebut.text.trim(),
                                      log.heureFin.text.trim(),
                                      30,
                                    ),
                                  ),
                                ),
                                _buildQuickTimeButton(
                                  'Maintenant',
                                  () => applyQuickEnd(
                                    _nowWithinShiftText(
                                      log.heureDebut.text.trim(),
                                    ),
                                  ),
                                ),
                                _buildQuickTimeButton(
                                  'Fin shift',
                                  () => applyQuickEnd(_shiftEndText()),
                                ),
                                _buildQuickTimeButton(
                                  'Materiel',
                                  openMateriel,
                                  backgroundColor: const Color(0xFF1E3A5F),
                                  foregroundColor: Colors.white,
                                  borderColor: const Color(0xFF1E3A5F),
                                ),
                                if (isDelayChangeBit)
                                  _buildQuickTimeButton(
                                    'Taillant',
                                    () => openTaggedMaterial(
                                      'Taillant',
                                      'taillant',
                                    ),
                                    backgroundColor: const Color(0xFF2457C5),
                                    foregroundColor: Colors.white,
                                    borderColor: const Color(0xFF2457C5),
                                  ),
                                if (isDelayChangeHammer)
                                  _buildQuickTimeButton(
                                    'Marteau',
                                    () => openTaggedMaterial(
                                      'Marteau',
                                      'marteau',
                                    ),
                                    backgroundColor: const Color(0xFF2457C5),
                                    foregroundColor: Colors.white,
                                    borderColor: const Color(0xFF2457C5),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                if (showHoleField)
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        _buildTextField(
                                          controller: log.holeNo,
                                          label: 'Hole No.',
                                          onChanged: (_) {
                                            setModalState(() {});
                                            refreshKnownHoleProgress(
                                              setModalState,
                                              forceAutofill: true,
                                            );
                                          },
                                          inlineLabel: true,
                                          enabled: isStepEnabled('hole'),
                                        ),
                                        Builder(
                                          builder: (context) {
                                            final suggestions =
                                                _holeSuggestions(
                                                  log.holeNo.text.trim(),
                                                  excludeIndex: existingIndex,
                                                );
                                            if (!holeProgressInitialized &&
                                                category == 'NOH' &&
                                                effectiveNohType ==
                                                    'DRILLING') {
                                              holeProgressInitialized = true;
                                              // Utiliser addPostFrameCallback (pas Future.microtask)
                                              // pour eviter que refreshKnownHoleProgress declenche un
                                              // setModalState pendant que ce Builder est encore en build.
                                              WidgetsBinding.instance
                                                  .addPostFrameCallback(
                                                    (_) =>
                                                        refreshKnownHoleProgress(
                                                          setModalState,
                                                          autofillIfEmpty: true,
                                                        ),
                                                  );
                                            }
                                            if (suggestions.isEmpty &&
                                                lastKnownToDim == null) {
                                              return const SizedBox.shrink();
                                            }
                                            return Padding(
                                              padding: const EdgeInsets.only(
                                                top: 8,
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  if (suggestions.isNotEmpty)
                                                    Wrap(
                                                      spacing: 8,
                                                      runSpacing: 8,
                                                      children: suggestions
                                                          .map((hole) {
                                                            return ActionChip(
                                                              label: Text(hole),
                                                              onPressed: () {
                                                                setModalState(() {
                                                                  log
                                                                          .holeNo
                                                                          .text =
                                                                      hole;
                                                                });
                                                                refreshKnownHoleProgress(
                                                                  setModalState,
                                                                  forceAutofill:
                                                                      true,
                                                                );
                                                              },
                                                              backgroundColor:
                                                                  const Color(
                                                                    0xFFF3F6FB,
                                                                  ),
                                                              side: const BorderSide(
                                                                color: Color(
                                                                  0xFFD7DFEA,
                                                                ),
                                                              ),
                                                            );
                                                          })
                                                          .toList(
                                                            growable: false,
                                                          ),
                                                    ),
                                                  if (lastKnownToDim != null)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                            top: 8,
                                                          ),
                                                      child: Text(
                                                        'Dernier Metttrage : $lastKnownToDim',
                                                        style: const TextStyle(
                                                          color: Color(
                                                            0xFF536177,
                                                          ),
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                if (showHoleField && showDistanceField)
                                  const SizedBox(width: 12),
                                if (showDistanceField)
                                  Expanded(
                                    child: _buildDistanceField(
                                      controller: log.distance,
                                      compactWithUnit: isDelayDistanceCode,
                                      inlineLabel: true,
                                    ),
                                  ),
                              ],
                            ),
                            if (showHoleField || showDistanceField)
                              const SizedBox(height: 16),
                            if (showFromToFields)
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildTextField(
                                      controller: log.fromDe,
                                      label: 'De',
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'[0-9.,]'),
                                        ),
                                      ],
                                      onChanged: (_) => setModalState(
                                        () => _recomputeTotals(log),
                                      ),
                                      inlineLabel: true,
                                      enabled: isStepEnabled('from'),
                                      focusNode:
                                          isLockedDrillingFromField
                                              ? drillingFromFocus
                                              : null,
                                      onTap:
                                          isLockedDrillingFromField &&
                                                  !drillingFromUnlocked
                                              ? () async {
                                                  final accepted =
                                                      await showDialog<bool>(
                                                    context: context,
                                                    builder: (alertContext) {
                                                      return AlertDialog(
                                                        shape:
                                                            RoundedRectangleBorder(
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                            24,
                                                          ),
                                                        ),
                                                        title: const Text(
                                                          'Modifier le debut du trou ?',
                                                        ),
                                                        content: const Text(
                                                          'Le modifier peut creer un ecart ou un chevauchement dans la chaine des passes de forage. ',
                                                        ),
                                                        actions: [
                                                          TextButton(
                                                            onPressed: () =>
                                                                Navigator.of(
                                                                  alertContext,
                                                                ).pop(false),
                                                            child: const Text(
                                                              'Annuler',
                                                            ),
                                                          ),
                                                          FilledButton(
                                                            onPressed: () =>
                                                                Navigator.of(
                                                                  alertContext,
                                                                ).pop(true),
                                                            child: const Text(
                                                              'Modifier quand meme',
                                                            ),
                                                          ),
                                                        ],
                                                      );
                                                    },
                                                  );
                                                  if (accepted != true ||
                                                      !context.mounted) {
                                                    return;
                                                  }
                                                  setModalState(() {
                                                    drillingFromUnlocked = true;
                                                  });
                                                  WidgetsBinding.instance
                                                      .addPostFrameCallback((_) {
                                                    if (context.mounted) {
                                                      drillingFromFocus
                                                          .requestFocus();
                                                    }
                                                  });
                                                }
                                              : null,
                                      readOnly:
                                          isLockedDrillingFromField &&
                                          !drillingFromUnlocked,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _buildTextField(
                                      controller: log.toA,
                                      label: 'A',
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'[0-9.,]'),
                                        ),
                                      ],
                                      onChanged: (_) => setModalState(
                                        () => _recomputeTotals(log),
                                      ),
                                      inlineLabel: true,
                                      enabled: isStepEnabled('to'),
                                    ),
                                  ),
                                ],
                              ),
                            if (showFromToFields) const SizedBox(height: 16),
                            _buildTextField(
                              controller: log.commentaire,
                              label: 'Commentaire',
                              maxLines: 1,
                              inlineLabel: true,
                              enabled: isStepEnabled('comment'),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('Annuler'),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 23,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: () async {
                                      if (showHoleField &&
                                          log.holeNo.text.trim().isEmpty) {
                                        _showMessage(
                                          'Hole No. est obligatoire.',
                                        );
                                        return;
                                      }
                                      if (showFromToFields &&
                                          log.fromDe.text.trim().isEmpty) {
                                        _showMessage('De est obligatoire.');
                                        return;
                                      }
                                      if (showFromToFields &&
                                          log.toA.text.trim().isEmpty) {
                                        _showMessage('A est obligatoire.');
                                        return;
                                      }
                                      // MOVE 50/51 : la distance reste visible
                                      // mais n'est plus obligatoire.
                                      if (showDistanceField &&
                                          !isDelayDistanceCode &&
                                          log.distance.text.trim().isEmpty) {
                                        _showMessage(
                                          'Distance est obligatoire.',
                                        );
                                        return;
                                      }
                                      if (showFromToFields) {
                                        final fromValue = double.tryParse(
                                          log.fromDe.text.trim().replaceAll(
                                            ',',
                                            '.',
                                          ),
                                        );
                                        final toValue = double.tryParse(
                                          log.toA.text.trim().replaceAll(
                                            ',',
                                            '.',
                                          ),
                                        );
                                        if (fromValue == null ||
                                            toValue == null) {
                                          _showMessage(
                                            'De et A doivent etre numeriques.',
                                          );
                                          return;
                                        }
                                        if (toValue <= fromValue) {
                                          _showMessage(
                                            'A doit etre strictement superieur a De.',
                                          );
                                          return;
                                        }
                                        if (category == 'NOH' &&
                                            effectiveNohType == 'DRILLING' &&
                                            log.holeNo.text.trim().isNotEmpty) {
                                          final maxToDim =
                                              await _maxToDimForHole(
                                                log.holeNo.text.trim(),
                                                excludeIndex: existingIndex,
                                                beforeIndex:
                                                    progressBeforeIndex,
                                              );
                                          if (maxToDim != null &&
                                              fromValue < maxToDim) {
                                            _showMessage(
                                              'Pour le hole ${log.holeNo.text.trim()}, De doit etre superieur ou egal a $maxToDim.',
                                            );
                                            return;
                                          }

                                          // Le rechainage ne modifie pas le A des
                                          // passes suivantes : la nouvelle borne ne
                                          // doit donc pas les empieter.
                                          final successorStart =
                                              (existingIndex ??
                                                  insertIndex ??
                                                  _timeLogs.length) +
                                              (existingIndex != null ? 1 : 0);
                                          final nextToDim = _nextDrillingToDim(
                                            log.holeNo.text.trim(),
                                            successorStart,
                                          );
                                          if (nextToDim != null &&
                                              toValue >= nextToDim) {
                                            _showMessage(
                                              'A doit etre strictement inferieur au mettrage de l activite suivante ($nextToDim).',
                                            );
                                            return;
                                          }
                                        }
                                      }
                                      if (log.heureDebut.text.trim() ==
                                          log.heureFin.text.trim()) {
                                        _showMessage(
                                          "Heure fin doit etre differente de l'heure debut.",
                                        );
                                        return;
                                      }
                                      if (!_isEndAllowed(
                                        log.heureDebut.text.trim(),
                                        log.heureFin.text.trim(),
                                      )) {
                                        _showMessage(
                                          'Heure fin hors plage du shift. Reste entre ${_shiftStartText()} et ${_shiftEndText()}.',
                                        );
                                        return;
                                      }
                                      if (isDelayChangeBit &&
                                          !_hasRequiredTaggedMaterial(
                                            'Taillant',
                                          )) {
                                        _showMessage(
                                          'Ajoute un taillant avant de valider cette activite.',
                                        );
                                        return;
                                      }
                                      if (isDelayChangeHammer &&
                                          !_hasRequiredTaggedMaterial(
                                            'Marteau',
                                          )) {
                                        _showMessage(
                                          'Ajoute un marteau avant de valider cette activite.',
                                        );
                                        return;
                                      }
                                      Navigator.pop(context, true);
                                    },
                                    style: FilledButton.styleFrom(
                                      backgroundColor: _categoryColor(category),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 23,
                                      ),
                                    ),
                                    child: Text(
                                      isEditing ? 'Mettre a jour' : 'Valider',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          )
        : showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (context) {
              return StatefulBuilder(
                builder: (context, setModalState) {
                  Future<void> pickEndTime() async {
                    final picked = await _pickEndTime(
                      log.heureDebut.text.trim(),
                      currentValue: log.heureFin.text.trim(),
                    );
                    if (picked == null) {
                      return;
                    }
                    setModalState(() {
                      log.heureFin.text = picked;
                      _recomputeTotals(log);
                    });
                  }

                  return Container(
                    padding: EdgeInsets.only(
                      left: 20,
                      right: 20,
                      top: 20,
                      bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                    ),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _categoryColor(
                                      category,
                                    ).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    category,
                                    style: TextStyle(
                                      color: _categoryColor(category),
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                IconButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false),
                                  icon: const Icon(Icons.close_rounded),
                                ),
                              ],
                            ),
                            Text(
                              task.libelle,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              task.numItem?.isNotEmpty == true
                                  ? 'Code ${task.numItem}'
                                  : 'Sans Code',
                              style: TextStyle(color: Colors.grey.shade700),
                            ),
                            const SizedBox(height: 20),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildReadonlyField(
                                    'Heure debut',
                                    log.heureDebut.text.trim(),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _buildTapField(
                                    label: 'Heure fin',
                                    value: log.heureFin.text.trim().isEmpty
                                        ? '--:--'
                                        : log.heureFin.text.trim(),
                                    onTap: pickEndTime,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                if (showHoleField)
                                  Expanded(
                                    child: _buildTextField(
                                      controller: log.holeNo,
                                      label: 'Hole No.',
                                    ),
                                  ),
                                if (showHoleField && showDistanceField)
                                  const SizedBox(width: 12),
                                if (showDistanceField)
                                  Expanded(
                                    child: _buildDistanceField(
                                      controller: log.distance,
                                      compactWithUnit: isDelayDistanceCode,
                                    ),
                                  ),
                              ],
                            ),
                            if (showHoleField || showDistanceField)
                              const SizedBox(height: 16),
                            if (showFromToFields)
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildTextField(
                                      controller: log.fromDe,
                                      label: 'De',
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'[0-9.,]'),
                                        ),
                                      ],
                                      onChanged: (_) => setModalState(
                                        () => _recomputeTotals(log),
                                      ),
                                      readOnly: isLockedDrillingFromField,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _buildTextField(
                                      controller: log.toA,
                                      label: 'A',
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      inputFormatters: [
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'[0-9.,]'),
                                        ),
                                      ],
                                      onChanged: (_) => setModalState(
                                        () => _recomputeTotals(log),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            if (showFromToFields) const SizedBox(height: 16),
                            _buildTextField(
                              controller: log.commentaire,
                              label: 'Commentaire',
                              maxLines: 1,
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('Annuler'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton(
                                    onPressed: () {
                                      if (!_isEndAllowed(
                                        log.heureDebut.text.trim(),
                                        log.heureFin.text.trim(),
                                      )) {
                                        _showMessage(
                                          'Heure fin hors plage du shift. Reste entre ${_shiftStartText()} et ${_shiftEndText()}.',
                                        );
                                        return;
                                      }
                                      Navigator.pop(context, true);
                                    },
                                    style: FilledButton.styleFrom(
                                      backgroundColor: _categoryColor(category),
                                    ),
                                    child: Text(
                                      isEditing ? 'Mettre a jour' : 'Valider',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ));

    // Le FocusNode du champ De suit le meme cycle de vie que les controllers :
    // le disposer apres l'animation de fermeture du dialog, dans les deux cas.
    Future.delayed(const Duration(milliseconds: 400), () {
      drillingFromFocus.dispose();
    });

    if (shouldSave != true || !mounted) {
      // Le dispose doit attendre la fin de l'animation de fermeture du dialog
      // (~300ms Material default). Si l'utilisateur ferme le dialog en tapant
      // sur le barrier (tap "dans le vide" hors du dialog), showDialog resout
      // immediatement mais le dialog continue son animation de sortie. Pendant
      // cette animation, les TextField rebuildent (RawGestureDetector,
      // AnimatedBuilder pour le curseur…) et essayent d'ajouter un listener
      // aux controllers du log → "TextEditingController was used after being
      // disposed" cascade vers _dependents.isEmpty + wrong build scope.
      Future.delayed(const Duration(milliseconds: 400), () {
        log.dispose();
      });
      return;
    }

    var depthRowsAdjusted = 0;
    setState(() {
      if (isEditing && existingIndex != null) {
        final previousLog = _timeLogs[existingIndex];
        _timeLogs[existingIndex] = log;
        // Meme raison qu'au-dessus : le dispose doit attendre la fin de
        // l'animation de fermeture du dialog pour ne pas laisser les TextField
        // du dialog animer avec un controller detruit.
        Future.delayed(const Duration(milliseconds: 400), () {
          previousLog.dispose();
        });
        _rechainFrom(existingIndex);
        depthRowsAdjusted = _rechainHoleDepthsFrom(existingIndex, log);
      } else if (insertIndex != null) {
        final targetIndex = _clampLogIndex(insertIndex);
        _timeLogs.insert(targetIndex, log);
        _rechainFrom(targetIndex);
        depthRowsAdjusted = _rechainHoleDepthsFrom(targetIndex, log);
      } else {
        _timeLogs.add(log);
        _rechainFrom(_timeLogs.length - 1);
      }
    });
    _persistDraft();
    if (insertIndex != null) {
      final insertAtEnd = _clampLogIndex(insertIndex) >= _timeLogs.length - 1;
      final baseMessage =
          insertAtEnd
              ? 'Activite ajoutee.'
              : 'Activite inseree. Verifie les horaires des activites suivantes.';
      _showMessage(
        depthRowsAdjusted > 0
            ? '$baseMessage Mettrages des activites suivantes ajustes.'
            : baseMessage,
        isError: false,
      );
    } else if (depthRowsAdjusted > 0) {
      _showMessage(
        'Mettrages des activites suivantes ajustes.',
        isError: false,
      );
    }
  }

  void _editLog(int index) {
    if (index < 0 || index >= _timeLogs.length) {
      return;
    }
    final log = _timeLogs[index];
    final task = _findTaskByLog(log) ?? _fallbackTaskFor(log);
    final isDrillingNoh =
        (task.categorieActivity ?? '').trim() == _drillingActivityCode ||
        log.fromDe.text.trim().isNotEmpty ||
        log.total.text.trim().isNotEmpty;
    _openEventEditor(
      category: log.category,
      task: task,
      nohType: log.category == 'NOH'
          ? (isDrillingNoh ? 'DRILLING' : 'AUTRES')
          : null,
      existingLog: log,
      existingIndex: index,
    );
  }

  /// Tache de secours quand la tache Odoo n'est plus presente dans la base
  /// locale : l'edition reste possible (horaires, champs) au lieu de bloquer
  /// avec « Tache introuvable ». Les identifiants deja stockes sont conserves.
  Task _fallbackTaskFor(_ProductionTimeLogDraft log) {
    final code = log.codeTache.text.trim();
    return Task(
      localId: -1,
      odooId: log.selectedTaskOdooId ?? -1,
      numItem: code.isEmpty ? null : code,
      libelle: code.isEmpty ? 'Activite' : 'Activite $code',
      categorie: _categoryCodes[log.category],
    );
  }

  Future<String?> _pickCategory({String title = 'Choisir la categorie'}) {
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final screenWidth = MediaQuery.of(dialogContext).size.width;
        final contentWidth =
            (screenWidth - 32).clamp(0.0, 760.0).toDouble() - 40;
        final horizontal = contentWidth >= 560;

        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const Text(
                      'Touche une categorie pour continuer.',
                      style: TextStyle(color: _muted),
                    ),
                    const SizedBox(height: 16),
                    if (horizontal)
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var index = 0;
                                index < _categories.length;
                                index++) ...[
                              if (index > 0) const SizedBox(width: 10),
                              Expanded(
                                child: _buildCategoryPickerCard(
                                  _categories[index],
                                  horizontal: true,
                                  onTap: () => Navigator.of(dialogContext)
                                      .pop(_categories[index]),
                                ),
                              ),
                            ],
                          ],
                        ),
                      )
                    else
                      Column(
                        children: [
                          for (var index = 0;
                              index < _categories.length;
                              index++) ...[
                            if (index > 0) const SizedBox(height: 10),
                            _buildCategoryPickerCard(
                              _categories[index],
                              horizontal: false,
                              onTap: () => Navigator.of(dialogContext)
                                  .pop(_categories[index]),
                            ),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCategoryPickerCard(
    String category, {
    required bool horizontal,
    required VoidCallback onTap,
  }) {
    final accent = _categoryColor(category);
    final iconBox = Container(
      width: horizontal ? 38 : 34,
      height: horizontal ? 38 : 34,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        Icons.bolt_rounded,
        color: accent,
        size: horizontal ? 20 : 18,
      ),
    );
    final label = Text(
      _categoryLabel(category),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: _textDark,
        fontSize: 15,
        fontWeight: FontWeight.w900,
      ),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: horizontal ? 14 : 12,
          ),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: accent.withValues(alpha: 0.30)),
          ),
          child: horizontal
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    iconBox,
                    const SizedBox(height: 12),
                    label,
                  ],
                )
              : Row(
                  children: [
                    iconBox,
                    const SizedBox(width: 12),
                    Expanded(child: label),
                    Icon(Icons.chevron_right_rounded, color: accent),
                  ],
                ),
        ),
      ),
    );
  }

  Future<void> _insertActivityAt(int index) async {
    final safeIndex = _clampLogIndex(index);
    final atEnd = safeIndex >= _timeLogs.length;
    final category = await _pickCategory(
      title: atEnd ? 'Ajouter une activite' : 'Inserer une activite',
    );
    if (category == null || !mounted) {
      return;
    }
    if (category == 'NOH') {
      await _openNohTypeSelector(insertIndex: safeIndex);
    } else {
      await _openTaskSelector(category, insertIndex: safeIndex);
    }
  }

  Future<void> _changeActivity(int index) async {
    if (index < 0 || index >= _timeLogs.length) {
      return;
    }
    final category = await _pickCategory(title: "Changer l'activite");
    if (category == null || !mounted) {
      return;
    }
    if (category == 'NOH') {
      await _openNohTypeSelector(replaceIndex: index);
    } else {
      await _openTaskSelector(category, replaceIndex: index);
    }
  }

  /// Remplace la tache d'une ligne existante en conservant sa position et ses
  /// horaires. Les champs operationnels ne sont conserves que si la categorie
  /// ne change pas.
  Future<void> _replaceActivityTask(
    int index, {
    required String category,
    required Task task,
    String? nohType,
  }) async {
    if (index < 0 || index >= _timeLogs.length) {
      return;
    }
    final current = _timeLogs[index];
    final sameCategory = current.category == category;
    final updated = _ProductionTimeLogDraft(
      category: category,
      selectedTaskOdooId: task.odooId,
      heureDebut: current.heureDebut.text.trim(),
      heureFin: current.heureFin.text.trim(),
      codeTache: task.numItem ?? '',
      holeNo: sameCategory ? current.holeNo.text.trim() : '',
      fromDe: sameCategory ? current.fromDe.text.trim() : '',
      toA: sameCategory ? current.toA.text.trim() : '',
      total: sameCategory ? current.total.text.trim() : '',
      commentaire: current.commentaire.text.trim(),
      distance: sameCategory ? current.distance.text.trim() : '',
      duree: sameCategory ? current.duree.text.trim() : '',
    );
    await _openEventEditor(
      category: category,
      task: task,
      nohType: nohType,
      existingLog: updated,
      existingIndex: index,
    );
    updated.dispose();
  }

  Future<void> _removeLog(int index) async {
    if (index < 0 || index >= _timeLogs.length) {
      return;
    }
    final log = _timeLogs[index];
    final task = _findTaskByLog(log);
    final label = (task?.libelle ?? '').trim();
    final period =
        '${log.heureDebut.text.trim()} - ${log.heureFin.text.trim()}';

    final confirmed = await showDeleteConfirmation(
      context,
      title: 'Supprimer l\'activite',
      message: label.isEmpty
          ? 'Voulez-vous vraiment supprimer cette ligne ($period) ? '
                'Cette action est irreversible.'
          : 'Voulez-vous vraiment supprimer « $label » ($period) ? '
                'Cette action est irreversible.',
    );
    if (!confirmed || !mounted) {
      return;
    }

    // La liste a pu changer pendant l'affichage de la confirmation.
    final currentIndex = _timeLogs.indexOf(log);
    if (currentIndex < 0) {
      return;
    }

    setState(() {
      _timeLogs.removeAt(currentIndex).dispose();
      if (_timeLogs.isNotEmpty) {
        _rechainFrom(currentIndex == 0 ? 0 : currentIndex - 1);
      }
    });
    _persistDraft();
  }

  void _goToPersonnel() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const DrillingStaffForm()));
  }

  void _goToMateriel() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const DrillingConsumableForm()));
  }

  void _goToFuel() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const DrillingFuelForm()));
  }

  void _goToRecap() {
    if (_timeLogs.isEmpty) {
      _showMessage('Ajoute au moins une activite avant le recapitulatif.');
      return;
    }
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const RecapScreen()));
  }

  Color _categoryColor(String category) {
    switch (category) {
      case 'DOWN':
        return const Color(0xFFD64545);
      case 'DELAY':
        return const Color(0xFFE58A1F);
      case 'STANDBY':
        return const Color.fromARGB(255, 216, 203, 28);
      case 'NOH':
      default:
        return const Color(0xFF0F9D8A);
    }
  }

  Widget _buildReadonlyField(
    String label,
    String value, {
    bool inlineLabel = false,
  }) {
    if (inlineLabel) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F6FB),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F6FB),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTapField({
    required String label,
    required String value,
    required VoidCallback onTap,
    bool inlineLabel = false,
    bool enabled = true,
  }) {
    if (inlineLabel) {
      return InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: enabled ? Colors.white : const Color(0xFFE5E7EB),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFD5DCE6)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      value,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: enabled
                            ? Colors.black87
                            : const Color(0xFF9CA3AF),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.schedule_rounded,
                color: enabled ? null : const Color(0xFF9CA3AF),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD5DCE6)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    value,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const Icon(Icons.schedule_rounded),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQuickTimeButton(
    String label,
    VoidCallback onTap, {
    Color backgroundColor = const Color(0xFFF3F6FB),
    Color foregroundColor = const Color(0xFF1F2937),
    Color borderColor = const Color(0xFFD5DCE6),
  }) {
    return ActionChip(
      label: Text(
        label,
        style: TextStyle(fontWeight: FontWeight.w700, color: foregroundColor),
      ),
      onPressed: onTap,
      backgroundColor: backgroundColor,
      side: BorderSide(color: borderColor),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  Widget _buildDistanceField({
    required TextEditingController controller,
    required bool compactWithUnit,
    bool inlineLabel = false,
  }) {
    final field = _buildTextField(
      controller: controller,
      label: 'Distance',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      inlineLabel: inlineLabel,
    );

    if (!compactWithUnit) {
      return field;
    }

    return Row(
      children: [
        SizedBox(width: 150, child: field),
        const SizedBox(width: 10),
        const Text(
          'Metre(m)',
          style: TextStyle(
            color: Color(0xFF536177),
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
    int maxLines = 1,
    bool inlineLabel = false,
    List<TextInputFormatter>? inputFormatters,
    bool enabled = true,
    bool readOnly = false,
    GestureTapCallback? onTap,
    FocusNode? focusNode,
  }) {
    if (inlineLabel) {
      return TextField(
        controller: controller,
        keyboardType: keyboardType,
        onChanged: enabled ? onChanged : null,
        onTap: onTap,
        focusNode: focusNode,
        maxLines: maxLines,
        inputFormatters: inputFormatters,
        enabled: enabled,
        readOnly: readOnly,
        decoration: InputDecoration(
          hintText: label,
          filled: true,
          fillColor: enabled
              ? (readOnly ? const Color(0xFFF3F6FB) : Colors.white)
              : const Color(0xFFE5E7EB),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: _accentOrange, width: 1.6),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          onChanged: enabled ? onChanged : null,
          onTap: onTap,
          focusNode: focusNode,
          maxLines: maxLines,
          inputFormatters: inputFormatters,
          enabled: enabled,
          readOnly: readOnly,
          decoration: InputDecoration(
            filled: true,
            fillColor: enabled
                ? (readOnly ? const Color(0xFFF3F6FB) : Colors.white)
                : const Color(0xFFE5E7EB),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: _accentOrange, width: 1.6),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContextCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F5),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2213233F),
            blurRadius: 22,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: _accentOrange,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'SHIFT EN COURS',
                style: TextStyle(
                  color: _muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Feuille de production',
            style: TextStyle(
              color: _designNavy,
              fontSize: 24,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _buildInfoChip(
                _isNightShift
                    ? Icons.nightlight_round
                    : Icons.wb_sunny_outlined,
                _quartShort,
                highlight: true,
              ),
              _buildInfoChip(
                Icons.precision_manufacturing_outlined,
                _foreuse?.name ?? '-',
              ),
              _buildInfoChip(Icons.place_outlined, _location?.name ?? '-'),
              _buildInfoChip(Icons.calendar_today_outlined, widget.dateText),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _buildShiftMetric('Projet', _project?.name ?? '-'),
                ),
                Expanded(
                  child: _buildShiftMetric(
                    'Shift',
                    '${_shiftStartText()} -> ${_shiftEndText()}',
                  ),
                ),
                Expanded(
                  child: _buildShiftMetric(
                    'Derniere activité',
                    _timeLogs.isEmpty
                        ? _shiftStartText()
                        : _timeLogs.last.heureFin.text.trim(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoChip(IconData icon, String text, {bool highlight = false}) {
    final foreground = highlight ? _designNavy : _textDark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: highlight ? _accentOrange : Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: highlight ? _accentOrange : _border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: highlight ? _designNavy : _muted),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: foreground, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShiftMetric(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: _muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              color: _textDark,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityProgressBar() {
    final shiftStart = _shiftStart();
    final shiftEnd = _shiftEnd();
    final shiftDuration = shiftEnd - shiftStart;

    final segments = <_ActivityProgressSegment>[];
    for (final log in _timeLogs) {
      final start = _parseHour(log.heureDebut.text.trim());
      final rawEnd = _parseHour(log.heureFin.text.trim());
      if (start == null || rawEnd == null) {
        continue;
      }
      final normalizedStart = _normalizeForShift(start);
      var normalizedEnd = _normalizeForShift(rawEnd);
      if (normalizedEnd < normalizedStart) {
        normalizedEnd += 24.0;
      }
      final duration = normalizedEnd - normalizedStart;
      if (duration <= 0) {
        continue;
      }
      final task = _findTaskByLog(log);
      segments.add(
        _ActivityProgressSegment(
          label: task?.libelle ?? log.category,
          category: log.category,
          durationHours: duration,
        ),
      );
    }

    final loggedDuration = segments.fold<double>(
      0,
      (sum, segment) => sum + segment.durationHours,
    );
    final remaining = shiftDuration > loggedDuration
        ? shiftDuration - loggedDuration
        : 0.0;

    if (segments.isEmpty && remaining <= 0) {
      return const SizedBox.shrink();
    }

    int toFlex(double hours) {
      final minutes = (hours * 60).round();
      return minutes < 1 ? 1 : minutes;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Progression des activites',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                shiftDuration > 0
                    ? '${_formatDuration(loggedDuration)} / ${_formatDuration(shiftDuration)}'
                    : _formatDuration(loggedDuration),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 26,
              child: Row(
                children: [
                  for (final segment in segments)
                    Expanded(
                      flex: toFlex(segment.durationHours),
                      child: Tooltip(
                        message:
                            '${segment.label} (${_formatDuration(segment.durationHours)})',
                        waitDuration: const Duration(milliseconds: 200),
                        child: Container(
                          height: double.infinity,
                          margin: const EdgeInsets.only(right: 1),
                          color: _categoryColor(segment.category),
                        ),
                      ),
                    ),
                  if (remaining > 0)
                    Expanded(
                      flex: toFlex(remaining),
                      child: Tooltip(
                        message: 'Non planifie (${_formatDuration(remaining)})',
                        waitDuration: const Duration(milliseconds: 200),
                        child: Container(
                          height: double.infinity,
                          color: const Color(0xFFE2E8F0),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_timeLogs.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                for (final category in _categories)
                  _buildProgressLegendItem(category),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProgressLegendItem(String category) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: _categoryColor(category),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          category,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Color(0xFF475569),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryButtons() {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 10.0;
        final columns = constraints.maxWidth >= 560 ? 4 : 2;
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final category in _categories)
              SizedBox(width: itemWidth, child: _buildCategoryCard(category)),
          ],
        );
      },
    );
  }

  Widget _buildCategoryCard(String category) {
    final count = _timeLogs.where((row) => row.category == category).length;
    final accent = _categoryColor(category);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          if (category == 'NOH') {
            _openNohTypeSelector();
            return;
          }
          _openTaskSelector(category);
        },
        borderRadius: BorderRadius.circular(18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 104),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0F13233F),
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.bolt_rounded, color: accent, size: 16),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F6FB),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  _categoryLabel(category),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _textDark,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimelineList() {
    if (_timeLogs.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          children: const [
            Icon(Icons.timeline_outlined, size: 36, color: Color(0xFF64748B)),
            SizedBox(height: 12),
            Text(
              'Aucune activite saisie',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 6),
            Text(
              'Choisis une categorie pour ajouter la premiere activite du shift.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF64748B)),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        for (var index = 0; index < _timeLogs.length; index++) ...[
          _buildInsertSeparator(index),
          _buildLogCard(index),
        ],
        _buildAddActivityButton(),
      ],
    );
  }

  Widget _buildAddActivityButton() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: () => _insertActivityAt(_timeLogs.length),
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text('Ajouter une activite'),
          style: FilledButton.styleFrom(
            backgroundColor: _designNavy,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInsertSeparator(int index) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => _insertActivityAt(index),
          icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
          label: const Text('Inserer une activite ici'),
          style: OutlinedButton.styleFrom(
            foregroundColor: _designNavy,
            backgroundColor: Colors.white,
            side: const BorderSide(color: _border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.symmetric(vertical: 10),
            textStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLogCard(int index) {
    final log = _timeLogs[index];
    final task = _findTaskByLog(log);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _categoryColor(
                      log.category,
                    ).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _categoryLabel(log.category),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: _categoryColor(log.category),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${log.heureDebut.text.trim()} - ${log.heureFin.text.trim()}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => _removeLog(index),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: Colors.redAccent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            task?.libelle ?? 'Activite introuvable',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (log.codeTache.text.trim().isNotEmpty)
                _smallMeta('Code ${log.codeTache.text.trim()}'),
              if (log.holeNo.text.trim().isNotEmpty)
                _smallMeta('Hole NO : ${log.holeNo.text.trim()}'),
              if (log.duree.text.trim().isNotEmpty)
                _smallMeta('Duree : ${log.duree.text.trim()}'),
              if (log.total.text.trim().isNotEmpty)
                _smallMeta('Total : ${log.total.text.trim()}'),
              if (log.distance.text.trim().isNotEmpty)
                _smallMeta('Dist.: ${log.distance.text.trim()}'),
            ],
          ),
          if (log.commentaire.text.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              log.commentaire.text.trim(),
              style: TextStyle(color: Colors.grey.shade700),
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton.icon(
                onPressed: () => _editLog(index),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Modifier'),
                style: TextButton.styleFrom(
                  foregroundColor: _designNavy,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
              TextButton.icon(
                onPressed: () => _changeActivity(index),
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text("Changer l'activite"),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF2457C5),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _smallMeta(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildFooterActions() {
    final secondaryStyle = OutlinedButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: _designNavy,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
      side: const BorderSide(color: _border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Contexte'),
                style: secondaryStyle,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _goToPersonnel,
                icon: const Icon(Icons.groups_2_outlined, size: 18),
                label: const Text('Personnel'),
                style: secondaryStyle,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _goToMateriel,
                icon: const Icon(Icons.inventory_2_outlined, size: 18),
                label: const Text('Materiel'),
                style: secondaryStyle,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _goToFuel,
                icon: const Icon(Icons.local_gas_station_outlined, size: 18),
                label: const Text('Equipement Auxilliere'),
                style: secondaryStyle,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _goToRecap,
            icon: const Icon(Icons.fact_check_outlined, size: 20),
            label: const Text('Recapitulatif'),
            style: FilledButton.styleFrom(
              backgroundColor: _accentOrange,
              foregroundColor: _designNavy,
              padding: const EdgeInsets.symmetric(vertical: 18),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Center(
          child: Text(
            'Étape 2 sur 2 · puis récapitulatif',
            style: TextStyle(
              color: _muted,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 520;

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        backgroundColor: _softBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 6,
        leadingWidth: 68,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: IconButton(
            tooltip: 'Retour',
            onPressed: () => Navigator.of(context).maybePop(),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: _designNavy,
              side: const BorderSide(color: Color(0xFFE3E8F0)),
            ),
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
          ),
        ),
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE3E8F0)),
              ),
              child: Image.asset(
                'assets/images/aurora_logo.png',
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(width: 10),
            const Flexible(
              child: Text(
                'Production',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _textDark,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _accentOrange,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isNightShift
                          ? Icons.nightlight_round
                          : Icons.wb_sunny_outlined,
                      size: 14,
                      color: _designNavy,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isWide
                          ? '$_quartShort · ${widget.dateText}'
                          : _quartShort,
                      style: const TextStyle(
                        color: _designNavy,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 920),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildContextCard(),
                        const SizedBox(height: 24),
                        const Text(
                          'Categories d\'activite',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 14),
                        _buildActivityProgressBar(),
                        _buildCategoryButtons(),
                        const SizedBox(height: 24),
                        const Text(
                          'Evenements saisis',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 14),
                        _buildTimelineList(),
                        const SizedBox(height: 20),
                        _buildFooterActions(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
