import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aurora_drilling_report/data/local/db/app_database.dart';
import 'package:aurora_drilling_report/features/auth/presentation/employee_form_screen.dart';
import 'package:aurora_drilling_report/features/auth/presentation/fuel_form_screen.dart';
import 'package:aurora_drilling_report/features/auth/presentation/materiel_form_screen.dart';
import 'package:aurora_drilling_report/features/auth/presentation/post_login_menu_screen.dart';
import 'package:aurora_drilling_report/features/auth/presentation/production_screen.dart';
import 'package:aurora_drilling_report/features/auth/presentation/registration_screen.dart';
import 'package:aurora_drilling_report/shared/providers/api_providers.dart';
import 'package:aurora_drilling_report/shared/providers/app_providers.dart';
import 'package:aurora_drilling_report/shared/providers/report_draft_provider.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Vrai si la fonction de l'utilisateur autorise la synchronisation manuelle.
/// Comparaison insensible a la casse : "directeur de site" et "admin rh" sont
/// cherches comme sous-chaines (ex. "Directeur de Site - Abidjan", "ADMIN RH").
bool syncAllowedForJob(String? job) {
  final normalized = (job ?? '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();
  if (normalized.isEmpty) {
    return false;
  }
  return normalized.contains('directeur de site') ||
      normalized.contains('admin rh');
}

class RecapScreen extends ConsumerStatefulWidget {
  const RecapScreen({
    super.key,
    this.feuilleLocalId,
    this.openedFromList = false,
  });

  final int? feuilleLocalId;
  final bool openedFromList;

  @override
  ConsumerState<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends ConsumerState<RecapScreen> {
  static const Color _accentOrange = Color(0xFFF18E28);
  static const Color _designNavy = Color(0xFF13233F);
  static const Color _textDark = Color(0xFF18243E);
  static const Color _muted = Color(0xFF69758C);
  static const Color _border = Color(0xFFD7DFEA);
  static const Color _softBg = Color(0xFFFDF8E1);
  static const Color _fieldBg = Color(0xFFF3F6FB);

  Project? _project;
  Equipment? _foreuse;
  List<Equipment> _equipments = const [];
  Location? _location;
  List<Task> _tasks = const [];
  bool _loading = true;
  bool _saving = false;
  bool _syncing = false;
  bool _syncAllowedByRole = false;
  int? _currentFeuilleLocalId;
  String? _existingMobileUuid;
  int? _existingOdooId;
  String? _existingForageSignature;
  String? _existingClientSignature;
  final List<Offset?> _clientSignaturePoints = <Offset?>[];
  final List<Offset?> _companySignaturePoints = <Offset?>[];
  bool _isClientSignatureLocked = false;
  bool _isCompanySignatureLocked = false;
  // Vrai pendant que l'utilisateur signe : bloque le scroll du ListView parent
  // sinon le geste de dessin est vole par le scroll vertical.
  bool _signatureInteractionActive = false;
  final TextEditingController _hourMeterController = TextEditingController();
  final TextEditingController _fuelMeterController = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(_initializeScreen);
  }

  @override
  void dispose() {
    // Ne pas appeler _persistMeterFields() ici : il fait ref.read(...notifier),
    // et ref est deja invalide pendant finalizeTree -> StateError
    // "Cannot use ref after the widget was disposed".
    // Les champs compteur sont en lecture seule dans cet ecran : rien a persister.
    _hourMeterController.dispose();
    _fuelMeterController.dispose();
    super.dispose();
  }

  Future<void> _initializeScreen() async {
    if (widget.feuilleLocalId != null) {
      await _loadDraftFromLocalFeuille(widget.feuilleLocalId!);
    }

    final draft = ref.read(reportDraftProvider);
    _currentFeuilleLocalId = draft.currentFeuilleLocalId;
    _existingMobileUuid = draft.currentMobileUuid;
    _clientSignaturePoints
      ..clear()
      ..addAll(_fromDraftSignature(draft.clientSignature));
    _companySignaturePoints
      ..clear()
      ..addAll(_fromDraftSignature(draft.companySignature));
    _isClientSignatureLocked = _signatureHasContent(
      _clientSignaturePoints,
      _existingClientSignature,
    );
    _isCompanySignatureLocked = _signatureHasContent(
      _companySignaturePoints,
      _existingForageSignature,
    );
    _hourMeterController.text = draft.hourMeter;
    _fuelMeterController.text = draft.fuelMeter;

    await _loadSyncRolePermission();
    await _loadReferences();
    if (!mounted) {
      return;
    }
    _ensureForeuseFuelRow();
  }

  Future<void> _loadSyncRolePermission() async {
    var allowed = false;
    try {
      final scope = await ref.read(mobileScopeCacheProvider).readScope();
      final employeeId = (scope?['employee_id'] as num?)?.toInt();
      String? job;
      if (employeeId != null) {
        final employees = await ref.read(appDatabaseProvider).getAllEmployees();
        for (final employee in employees) {
          if (employee.odooId == employeeId) {
            job = employee.jobName;
            break;
          }
        }
      }
      job ??=
          (scope?['employee_job_name'] ??
                  scope?['job_name'] ??
                  scope?['employee_function'] ??
                  scope?['fonction'])
              ?.toString();
      allowed = syncAllowedForJob(job);
    } catch (_) {
      allowed = false;
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _syncAllowedByRole = allowed;
    });
  }

  Future<void> _loadReferences() async {
    final draft = ref.read(reportDraftProvider);
    final db = ref.read(appDatabaseProvider);
    final projects = await db.getAllProjects();
    final equipments = await db.getAllEquipments();
    final locations = await db.getAllLocations();
    final tasks = await db.getAllTasks();

    _equipments = equipments;

    if (!mounted) {
      return;
    }

    setState(() {
      _project = _findByOdooId<Project>(
        projects,
        draft.projectOdooId,
        (item) => item.odooId,
      );
      _foreuse = _findByOdooId<Equipment>(
        equipments,
        draft.foreuseOdooId,
        (item) => item.odooId,
      );
      _location = _findByOdooId<Location>(
        locations,
        draft.locationOdooId,
        (item) => item.odooId,
      );
      _tasks = tasks;
      _loading = false;
    });
  }

  Future<void> _loadDraftFromLocalFeuille(int feuilleLocalId) async {
    final db = ref.read(appDatabaseProvider);
    final notifier = ref.read(reportDraftProvider.notifier);

    final feuille = await (db.select(
      db.feuilles,
    )..where((tbl) => tbl.localId.equals(feuilleLocalId))).getSingle();
    final lignes = await db.getLignesByFeuille(feuilleLocalId);
    final fuels = await db.getFuelsByFeuille(feuilleLocalId);
    final employes = await db.getEmployesByFeuille(feuilleLocalId);
    final materiels = await db.getMaterielsByFeuille(feuilleLocalId);
    final projects = await db.getAllProjects();
    final employees = await db.getAllEmployees();
    final equipments = await db.getAllEquipments();

    final project = _findByOdooId<Project>(
      projects,
      feuille.nomProjetOdooId,
      (item) => item.odooId,
    );

    notifier.reset();
    notifier.setQuart(feuille.quart);
    notifier.setForeuseOdooId(feuille.foreuseOdooId);
    notifier.setLocationOdooId(feuille.locationOdooId);
    notifier.setDateText(feuille.dateForage);
    notifier.setProjectData(
      projectOdooId: feuille.nomProjetOdooId,
      projectDateDJ: project?.dateDJ,
      projectDateDN: project?.dateDN,
    );
    notifier.setHourMeter(_formatMeterValue(feuille.hourMeter));
    notifier.setFuelMeter(feuille.fuelMeter ?? '');
    notifier.setTimeLogs(
      lignes
          .map(
            (row) => ReportTimeLogDraft(
              heureDebut: _formatShiftClockHour(row.dateD),
              heureFin: _formatShiftClockHour(row.dateF),
              codeTache: row.item,
              holeNo: row.holeNo ?? '',
              fromDe: row.fromDim?.toString() ?? '',
              toA: row.toDim?.toString() ?? '',
              total: row.totalDim?.toString() ?? '',
              commentaire: row.note ?? '',
              distance: row.distance?.toString() ?? '',
              duree: _formatDecimalHour(row.rr),
              selectedTaskOdooId: row.tacheOdooId,
            ),
          )
          .toList(growable: false),
    );
    notifier.setStaffLogs(
      employes
          .map(
            (row) => ReportStaffLogDraft(
              employeNom:
                  _findByOdooId<Employee>(
                    employees,
                    row.employeeOdooId,
                    (item) => item.odooId,
                  )?.name ??
                  '',
              employeeOdooId: row.employeeOdooId,
              fonction: row.fonction ?? '',
              hDebut: row.dateDebut ?? '',
              hFin: row.dateFin ?? '',
              total: _formatDecimalHour(row.difference),
              obs: row.observation ?? '',
              isAbsent: row.absent,
            ),
          )
          .toList(growable: false),
    );
    notifier.setMaterielLogs(
      materiels
          .map(
            (row) => ReportMaterielDraft(
              description: row.description ?? '',
              serie: row.serialNumber ?? '',
              quantite: row.quantity?.toString() ?? '0',
              observation: row.observation ?? '',
              status: row.status ?? '',
            ),
          )
          .toList(growable: false),
    );
    notifier.setFuelLogs(
      fuels
          .map(
            (row) => ReportFuelLogDraft(
              equipmentOdooId: row.compresseurOdooId,
              equipement:
                  _findByOdooId<Equipment>(
                    equipments,
                    row.compresseurOdooId,
                    (item) => item.odooId,
                  )?.name ??
                  '',
              qtyFuel: _formatNumericValue(row.qytFuel),
              hDebut: _formatShiftClockHour(row.dateDEqui),
              hFin: _formatShiftClockHour(row.dateFEqui),
              hDebutRavi: _formatShiftClockHour(row.dateDRavi),
              hFinRavi: _formatShiftClockHour(row.dateFRavi),
            ),
          )
          .toList(growable: false),
    );
    notifier.setClientSignature(const []);
    notifier.setCompanySignature(const []);
    notifier.setCurrentFeuille(
      feuilleLocalId: feuille.localId,
      mobileUuid: feuille.mobileUuid,
      syncStatus: feuille.syncStatus,
    );

    _currentFeuilleLocalId = feuille.localId;
    _existingMobileUuid = feuille.mobileUuid;
    _existingOdooId = feuille.odooId;
    _existingForageSignature = feuille.forageSignature;
    _existingClientSignature = feuille.clientSignature;
  }

  List<Offset?> _fromDraftSignature(List<ReportSignaturePointDraft> signature) {
    return signature
        .map((point) => point.isBreak ? null : Offset(point.dx, point.dy))
        .toList(growable: true);
  }

  List<ReportSignaturePointDraft> _toDraftSignature(List<Offset?> points) {
    return points
        .map(
          (point) => point == null
              ? const ReportSignaturePointDraft(dx: 0, dy: 0, isBreak: true)
              : ReportSignaturePointDraft(dx: point.dx, dy: point.dy),
        )
        .toList(growable: false);
  }

  void _saveClientSignature() {
    ref
        .read(reportDraftProvider.notifier)
        .setClientSignature(_toDraftSignature(_clientSignaturePoints));
  }

  void _saveCompanySignature() {
    ref
        .read(reportDraftProvider.notifier)
        .setCompanySignature(_toDraftSignature(_companySignaturePoints));
  }

  void _persistMeterFields() {
    final notifier = ref.read(reportDraftProvider.notifier);
    notifier.setHourMeter(_hourMeterController.text.trim());
    notifier.setFuelMeter(_fuelMeterController.text.trim());
  }

  bool get _canSyncCurrentFeuille {
    final draft = ref.read(reportDraftProvider);
    return _syncAllowedByRole &&
        widget.openedFromList &&
        draft.currentSyncStatus == 'pending';
  }

  /// Signatures obligatoires pour synchroniser (mais pas pour l'enregistrement local).
  List<String> get _missingSignatures {
    return [
      if (!_signatureHasContent(
        _companySignaturePoints,
        _existingForageSignature,
      ))
        'Signature Superviseur Aurora',
      if (!_signatureHasContent(
        _clientSignaturePoints,
        _existingClientSignature,
      ))
        'Signature Superviseur Client',
    ];
  }

  T? _findByOdooId<T>(List<T> items, int? odooId, int Function(T item) getId) {
    if (odooId == null) {
      return null;
    }
    for (final item in items) {
      if (getId(item) == odooId) {
        return item;
      }
    }
    return null;
  }

  int _parseInt(String value) {
    return int.tryParse(value.trim()) ?? 0;
  }

  double _parseDouble(String value) {
    return double.tryParse(value.trim().replaceAll(',', '.')) ?? 0.0;
  }

  String _formatMeterValue(double? value) {
    if (value == null) {
      return '';
    }
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();
  }

  int? _tryParseInt(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return int.tryParse(trimmed);
  }

  double? _tryParseDouble(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    return double.tryParse(trimmed.replaceAll(',', '.'));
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

  double? _parseDurationToHours(String value) {
    return _parseHour(value);
  }

  String _formatDecimalHour(double? value) {
    if (value == null) {
      return '';
    }
    final normalized = value < 0 ? 0.0 : value;
    final totalMinutes = (normalized * 60).round();
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}';
  }

  /// Heure de poste (pas une duree) : 24:00 a minuit, puis 00:01, 00:05...
  /// Les durees et totaux continuent a utiliser _formatDecimalHour.
  String _formatShiftClockHour(double? value) {
    if (value == null) {
      return '';
    }
    final totalMinutes = (value * 60).round();
    if (totalMinutes == 24 * 60) {
      return '24:00';
    }
    final hours = ((totalMinutes ~/ 60) % 24).toString().padLeft(2, '0');
    final minutes = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$hours:$minutes';
  }

  /// Duree en heures entre deux horaires "HH:MM".
  /// Gere le passage de minuit (ex. 20:00 -> 02:00 = 6 h).
  double _durationHours(String start, String end) {
    final startValue = _parseHour(start);
    final endValue = _parseHour(end);
    if (startValue == null || endValue == null) {
      return 0;
    }
    var duration = endValue - startValue;
    if (duration < 0) {
      duration += 24;
    }
    return duration;
  }

  String _formatNumericValue(double? value) {
    if (value == null) {
      return '0';
    }
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(2);
  }

  double _shiftStartValue(ReportDraft draft) {
    if (draft.quart == 'Night/Nuit') {
      return draft.projectDateDN ?? 0.0;
    }
    return draft.projectDateDJ ?? 0.0;
  }

  double _shiftEndValue(ReportDraft draft) {
    if (draft.quart == 'Night/Nuit') {
      final start = _shiftStartValue(draft);
      final rawEnd = draft.projectDateDJ ?? start;
      return rawEnd <= start ? rawEnd + 24.0 : rawEnd;
    }
    return draft.projectDateDN ?? _shiftStartValue(draft);
  }

  /// Ajoute automatiquement la ligne fuel de la foreuse selectionnee.
  /// Elle n'etait creee qu'a l'ouverture de l'ecran Equipement/Fuel : en
  /// passant directement par le recapitulatif, la feuille etait enregistree
  /// et synchronisee sans cet equipement.
  void _ensureForeuseFuelRow() {
    final draft = ref.read(reportDraftProvider);
    final foreuseId = draft.foreuseOdooId;
    if (foreuseId == null) {
      return;
    }
    if (draft.fuelLogs.any((row) => row.equipmentOdooId == foreuseId)) {
      return;
    }

    final foreuse = _findByOdooId<Equipment>(
      _equipments,
      foreuseId,
      (item) => item.odooId,
    );
    if (foreuse == null) {
      return;
    }

    final row = ReportFuelLogDraft(
      equipmentOdooId: foreuse.odooId,
      equipement: foreuse.name,
      hDebut: _formatShiftClockHour(_shiftStartValue(draft)),
      hFin: _formatShiftClockHour(_shiftEndValue(draft)),
    );
    ref.read(reportDraftProvider.notifier).setFuelLogs([
      row,
      ...draft.fuelLogs,
    ]);
  }

  Future<String?> _signatureToBase64(List<Offset?> points) async {
    final segments = points.where((point) => point != null).length;
    if (segments == 0) {
      return null;
    }

    const width = 900.0;
    const height = 320.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, width, height));

    final backgroundPaint = Paint()..color = Colors.white;
    canvas.drawRect(const Rect.fromLTWH(0, 0, width, height), backgroundPaint);

    final strokePaint = Paint()
      ..color = const Color(0xFF13233F)
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (var i = 0; i < points.length - 1; i++) {
      final current = points[i];
      final next = points[i + 1];
      if (current != null && next != null) {
        canvas.drawLine(current, next, strokePaint);
      }
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), height.toInt());
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      return null;
    }
    final bytes = byteData.buffer.asUint8List();
    return base64Encode(bytes);
  }

  bool _hasTimeRowData(ReportTimeLogDraft row) {
    return row.heureDebut.trim().isNotEmpty ||
        row.heureFin.trim().isNotEmpty ||
        row.codeTache.trim().isNotEmpty ||
        row.holeNo.trim().isNotEmpty ||
        row.fromDe.trim().isNotEmpty ||
        row.toA.trim().isNotEmpty ||
        row.total.trim().isNotEmpty ||
        row.commentaire.trim().isNotEmpty ||
        row.distance.trim().isNotEmpty ||
        row.duree.trim().isNotEmpty;
  }

  bool _hasStaffRowData(ReportStaffLogDraft row) {
    return row.employeNom.trim().isNotEmpty ||
        row.fonction.trim().isNotEmpty ||
        row.hDebut.trim().isNotEmpty ||
        row.hFin.trim().isNotEmpty ||
        row.total.trim().isNotEmpty ||
        row.obs.trim().isNotEmpty ||
        row.isAbsent;
  }

  bool _hasMaterielRowData(ReportMaterielDraft row) {
    return row.description.trim().isNotEmpty ||
        row.serie.trim().isNotEmpty ||
        row.quantite.trim().isNotEmpty ||
        row.observation.trim().isNotEmpty ||
        row.status.trim().isNotEmpty;
  }

  bool _hasFuelRowData(ReportFuelLogDraft row) {
    return row.equipement.trim().isNotEmpty ||
        row.qtyFuel.trim().isNotEmpty ||
        row.hDebut.trim().isNotEmpty ||
        row.hFin.trim().isNotEmpty ||
        row.hDebutRavi.trim().isNotEmpty ||
        row.hFinRavi.trim().isNotEmpty;
  }

  Future<int> _saveAllLocallyInternal() async {
    _persistMeterFields();
    _ensureForeuseFuelRow();
    final draft = ref.read(reportDraftProvider);
    final db = ref.read(appDatabaseProvider);

    final projectId = draft.projectOdooId;
    final quart = draft.quart?.trim() ?? '';
    final dateForage = draft.dateText?.trim() ?? '';

    if (projectId == null) {
      throw Exception('Projet non selectionne');
    }
    if (quart.isEmpty) {
      throw Exception('Quart non renseigne');
    }
    if (dateForage.isEmpty) {
      throw Exception('Date de forage non renseignee');
    }

    final filledTimeRows = draft.timeLogs
        .where(_hasTimeRowData)
        .toList(growable: false);
    final filledStaffRows = draft.staffLogs
        .where(_hasStaffRowData)
        .toList(growable: false);
    final filledMaterielRows = draft.materielLogs
        .where(_hasMaterielRowData)
        .toList(growable: false);
    final filledFuelRows = draft.fuelLogs
        .where(_hasFuelRowData)
        .toList(growable: false);

    for (final row in filledTimeRows) {
      if (row.codeTache.trim().isEmpty) {
        throw Exception('Chaque ligne de temps doit avoir un item');
      }
    }

    for (final row in filledStaffRows) {
      if (row.employeeOdooId == null) {
        throw Exception(
          'Chaque ligne personnel doit avoir un employe selectionne',
        );
      }
    }

    for (final row in filledMaterielRows) {
      if (row.description.trim().isEmpty) {
        throw Exception('Chaque ligne materiel doit avoir une description');
      }
      if (!isMaterialQuantityValid(row.quantite)) {
        throw Exception(
          'La quantite du materiel "${row.description.trim()}" '
          'doit etre superieure a 0',
        );
      }
    }

    for (final row in filledFuelRows) {
      if (row.equipmentOdooId == null) {
        throw Exception(
          'Chaque ligne equipement auxiliaire doit avoir un equipement selectionne',
        );
      }
    }

    final uuid = const Uuid();
    final forageSignature =
        (await _signatureToBase64(_companySignaturePoints)) ??
        _existingForageSignature;
    final clientSignature =
        (await _signatureToBase64(_clientSignaturePoints)) ??
        _existingClientSignature;

    late final int feuilleLocalId;
    await db.transaction(() async {
      final now = DateTime.now().toIso8601String();

      if (_currentFeuilleLocalId != null) {
        feuilleLocalId = _currentFeuilleLocalId!;
        final currentMobileUuid =
            ref.read(reportDraftProvider).currentMobileUuid ??
            _existingMobileUuid ??
            uuid.v4();
        await db.saveLocalFeuilleDraft(
          existingFeuilleLocalId: feuilleLocalId,
          existingOdooId: _existingOdooId,
          mobileUuid: currentMobileUuid,
          nomProjetOdooId: projectId,
          quart: quart,
          dateForage: dateForage,
          foreuseOdooId: draft.foreuseOdooId,
          locationOdooId: draft.locationOdooId,
          hourMeter: _tryParseDouble(draft.hourMeter),
          fuelMeter: draft.fuelMeter.trim().isEmpty
              ? null
              : draft.fuelMeter.trim(),
          forageSignature: forageSignature,
          clientSignature: clientSignature,
          remarks: null,
          syncStatus: 'pending',
        );

        await (db.update(
          db.feuilles,
        )..where((tbl) => tbl.localId.equals(feuilleLocalId))).write(
          FeuillesCompanion(
            mobileUuid: Value(currentMobileUuid),
            odooId: Value(_existingOdooId),
            nomProjetOdooId: Value(projectId),
            quart: Value(quart),
            dateForage: Value(dateForage),
            foreuseOdooId: Value(draft.foreuseOdooId),
            locationOdooId: Value(draft.locationOdooId),
            hourMeter: Value(_tryParseDouble(draft.hourMeter)),
            fuelMeter: Value(
              draft.fuelMeter.trim().isEmpty ? null : draft.fuelMeter.trim(),
            ),
            forageSignature: Value(forageSignature),
            clientSignature: Value(clientSignature),
            remarks: const Value(null),
            syncStatus: const Value('pending'),
            updatedAt: Value(now),
          ),
        );

        await (db.delete(
          db.feuilleLignes,
        )..where((tbl) => tbl.feuilleLocalId.equals(feuilleLocalId))).go();
        await (db.delete(
          db.feuilleFuels,
        )..where((tbl) => tbl.feuilleLocalId.equals(feuilleLocalId))).go();
        await (db.delete(
          db.feuilleEmployes,
        )..where((tbl) => tbl.feuilleLocalId.equals(feuilleLocalId))).go();
        await (db.delete(
          db.feuilleMateriels,
        )..where((tbl) => tbl.feuilleLocalId.equals(feuilleLocalId))).go();
      } else {
        final currentMobileUuid =
            ref.read(reportDraftProvider).currentMobileUuid ?? uuid.v4();
        feuilleLocalId = await db.saveLocalFeuilleDraft(
          mobileUuid: currentMobileUuid,
          nomProjetOdooId: projectId,
          quart: quart,
          dateForage: dateForage,
          foreuseOdooId: draft.foreuseOdooId,
          locationOdooId: draft.locationOdooId,
          hourMeter: _tryParseDouble(draft.hourMeter),
          fuelMeter: draft.fuelMeter.trim().isEmpty
              ? null
              : draft.fuelMeter.trim(),
          forageSignature: forageSignature,
          clientSignature: clientSignature,
          remarks: null,
          syncStatus: 'pending',
        );
        _currentFeuilleLocalId = feuilleLocalId;
        ref
            .read(reportDraftProvider.notifier)
            .setCurrentFeuille(
              feuilleLocalId: feuilleLocalId,
              mobileUuid: currentMobileUuid,
              syncStatus: 'pending',
            );
      }

      var sequence = 10;
      for (final row in filledTimeRows) {
        await db.saveLocalFeuilleLigne(
          feuilleLocalId: feuilleLocalId,
          mobileUuid: uuid.v4(),
          item: row.codeTache.trim(),
          tacheOdooId: row.selectedTaskOdooId,
          holeNo: row.holeNo.trim().isEmpty ? null : row.holeNo.trim(),
          note: row.commentaire.trim().isEmpty ? null : row.commentaire.trim(),
          dateD: _parseHour(row.heureDebut),
          dateF: _parseHour(row.heureFin),
          rr: _parseDurationToHours(row.duree),
          distance: _tryParseInt(row.distance),
          fromDim: _tryParseInt(row.fromDe),
          toDim: _tryParseInt(row.toA),
          totalDim: _tryParseInt(row.total),
          sequence: sequence,
        );
        sequence += 10;
      }

      for (final row in filledFuelRows) {
        await db.saveLocalFeuilleFuel(
          feuilleLocalId: feuilleLocalId,
          mobileUuid: uuid.v4(),
          compresseurOdooId: row.equipmentOdooId,
          qytFuel: _tryParseDouble(row.qtyFuel) ?? 0.0,
          dateDEqui: _parseHour(row.hDebut),
          dateFEqui: _parseHour(row.hFin),
          dateDRavi: _parseHour(row.hDebutRavi),
          dateFRavi: _parseHour(row.hFinRavi),
        );
      }

      for (final row in filledStaffRows) {
        await db.saveLocalFeuilleEmploye(
          feuilleLocalId: feuilleLocalId,
          mobileUuid: uuid.v4(),
          employeeOdooId: row.employeeOdooId!,
          fonction: row.fonction.trim().isEmpty ? null : row.fonction.trim(),
          observation: row.obs.trim().isEmpty ? null : row.obs.trim(),
          dateEmp: dateForage,
          dateDebut: row.hDebut.trim().isEmpty ? null : row.hDebut.trim(),
          dateFin: row.hFin.trim().isEmpty ? null : row.hFin.trim(),
          difference: _parseDurationToHours(row.total),
          absent: row.isAbsent,
        );
      }

      for (final row in filledMaterielRows) {
        await db.saveLocalFeuilleMateriel(
          feuilleLocalId: feuilleLocalId,
          mobileUuid: uuid.v4(),
          description: row.description.trim().isEmpty
              ? null
              : row.description.trim(),
          serialNumber: row.serie.trim().isEmpty ? null : row.serie.trim(),
          quantity: _tryParseDouble(row.quantite),
          observation: row.observation.trim().isEmpty
              ? null
              : row.observation.trim(),
          status: row.status.trim().isEmpty ? null : row.status.trim(),
        );
      }
    });

    ref
        .read(reportDraftProvider.notifier)
        .setCurrentFeuille(
          feuilleLocalId: feuilleLocalId,
          mobileUuid:
              ref.read(reportDraftProvider).currentMobileUuid ??
              _existingMobileUuid ??
              '',
          syncStatus: 'pending',
        );
    return feuilleLocalId;
  }

  Future<void> _showSuccessDialog(String message) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Succes',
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
  }

  Future<void> _showErrorDialog(String message) async {
    await showDialog<void>(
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
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  bool get _isQuarterDurationComplete => _totalHours == '12:00';

  Future<void> _saveAllLocally() async {
    setState(() {
      _saving = true;
    });

    try {
      if (!_isQuarterDurationComplete) {
        await _showErrorDialog('Duree de poste incomplete');
        return;
      }

      await _saveAllLocallyInternal();

      if (!mounted) {
        return;
      }

      await _showSuccessDialog(
        widget.openedFromList
            ? 'Feuille locale mise a jour'
            : 'Feuille enregistree localement',
      );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const PostLoginMenuScreen()),
        (route) => false,
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      final message = _cleanErrorMessage(e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  String _normalizeQuartForSync(String quart) {
    final normalized = quart.trim().toLowerCase();
    if (normalized == 'day/jour' ||
        normalized == 'day' ||
        normalized == 'jour') {
      return 'jour';
    }
    if (normalized == 'night/nuit' ||
        normalized == 'night' ||
        normalized == 'nuit') {
      return 'nuit';
    }
    return quart;
  }

  DateTime? _parseDateOnly(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return null;
    }

    final isoParts = trimmed.split('-');
    if (isoParts.length == 3) {
      final year = int.tryParse(isoParts[0]);
      final month = int.tryParse(isoParts[1]);
      final day = int.tryParse(isoParts[2]);
      if (year != null && month != null && day != null) {
        return DateTime(year, month, day);
      }
    }

    final frParts = trimmed.split('/');
    if (frParts.length == 3) {
      final day = int.tryParse(frParts[0]);
      final month = int.tryParse(frParts[1]);
      final year = int.tryParse(frParts[2]);
      if (year != null && month != null && day != null) {
        return DateTime(year, month, day);
      }
    }

    return null;
  }

  String? _combineDateAndTime(
    String dateValue,
    String? timeValue, {
    DateTime? startReference,
  }) {
    final baseDate = _parseDateOnly(dateValue);
    final time = (timeValue ?? '').trim();
    if (baseDate == null || time.isEmpty) {
      return null;
    }

    final parts = time.split(':');
    if (parts.length != 2) {
      return null;
    }

    final hours = int.tryParse(parts[0]);
    final minutes = int.tryParse(parts[1]);
    if (hours == null || minutes == null) {
      return null;
    }

    var dateTime = DateTime(
      baseDate.year,
      baseDate.month,
      baseDate.day,
      hours,
      minutes,
    );

    if (startReference != null && dateTime.isBefore(startReference)) {
      dateTime = dateTime.add(const Duration(days: 1));
    }

    final month = dateTime.month.toString().padLeft(2, '0');
    final day = dateTime.day.toString().padLeft(2, '0');
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');
    return '${dateTime.year}-$month-$day $hour:$minute:00';
  }

  int? _resolveMaterialOdooId(
    FeuilleMateriel row,
    List<MaterialReference> references,
  ) {
    final reference = (row.serialNumber ?? '').trim().toLowerCase();
    final description = (row.description ?? '').trim().toLowerCase();

    for (final item in references) {
      if (reference.isNotEmpty &&
          (item.reference ?? '').trim().toLowerCase() == reference) {
        return item.odooId;
      }
    }

    for (final item in references) {
      if (description.isNotEmpty &&
          item.description.trim().toLowerCase() == description) {
        return item.odooId;
      }
    }

    return null;
  }

  Future<void> _syncCurrentFeuille() async {
    if (_syncing) {
      return;
    }
    if (!_canSyncCurrentFeuille) {
      await _showErrorDialog('Impossible de synchroniser un brouillon');
      return;
    }

    final missingSignatures = _missingSignatures;
    if (missingSignatures.isNotEmpty) {
      await _showErrorDialog(
        'Synchronisation impossible. Signature(s) manquante(s) : '
        '${missingSignatures.join(', ')}.',
      );
      return;
    }

    setState(() {
      _syncing = true;
    });

    try {
      if (!_isQuarterDurationComplete) {
        await _showErrorDialog('Duree de poste incomplete');
        return;
      }

      final feuilleLocalId = await _saveAllLocallyInternal();
      final db = ref.read(appDatabaseProvider);
      final syncApi = ref.read(syncApiProvider);

      final feuille = await db.getFeuilleByLocalId(feuilleLocalId);
      if (feuille == null) {
        throw Exception('Feuille locale introuvable');
      }

      final lignes = await db.getLignesByFeuille(feuilleLocalId);
      final employes = await db.getEmployesByFeuille(feuilleLocalId);
      final fuels = await db.getFuelsByFeuille(feuilleLocalId);
      final materiels = await db.getMaterielsByFeuille(feuilleLocalId);
      final materialReferences = await db.getAllMaterialReferences();

      final result = await syncApi.syncFullFeuille(
        feuille: {
          'mobile_uuid': feuille.mobileUuid,
          'odoo_id': feuille.odooId,
          'nom_projet_odoo_id': feuille.nomProjetOdooId,
          'quart': _normalizeQuartForSync(feuille.quart),
          'date_forage': feuille.dateForage,
          'foreuse_odoo_id': feuille.foreuseOdooId,
          'location_odoo_id': feuille.locationOdooId,
          'hour_meter': feuille.hourMeter,
          'fuel_meter': feuille.fuelMeter,
          'forage_signature': feuille.forageSignature,
          'client_signature': feuille.clientSignature,
          'remarks': feuille.remarks,
        },
        lignes: lignes
            .map(
              (row) => <String, dynamic>{
                'mobile_uuid': row.mobileUuid,
                'item': row.item,
                'tache_odoo_id': row.tacheOdooId,
                'note': row.note,
                'distance': row.distance,
                'hole_no': row.holeNo,
                'from_dim': row.fromDim,
                'to_dim': row.toDim,
                'date_d': row.dateD,
                'date_f': row.dateF,
                'rr': row.rr,
                'sequence': row.sequence,
              },
            )
            .toList(growable: false),
        employes: employes
            .map((row) {
              final startDateTime = _combineDateAndTime(
                feuille.dateForage,
                row.dateDebut,
              );
              final startReference = startDateTime != null
                  ? DateTime.tryParse(startDateTime)
                  : null;
              final endDateTime = _combineDateAndTime(
                feuille.dateForage,
                row.dateFin,
                startReference: startReference,
              );
              return <String, dynamic>{
                'mobile_uuid': row.mobileUuid,
                'employee_odoo_id': row.employeeOdooId,
                'date_emp': feuille.dateForage,
                'date_debut': startDateTime,
                'date_fin': endDateTime,
                'observation': row.observation,
                'absent': row.absent,
              };
            })
            .toList(growable: false),
        fuels: fuels
            .map(
              (row) => <String, dynamic>{
                'mobile_uuid': row.mobileUuid,
                'compresseur_odoo_id': row.compresseurOdooId,
                'qyt_fuel': row.qytFuel,
                'date_d_equi': row.dateDEqui,
                'date_f_equi': row.dateFEqui,
                'date_d_ravi': row.dateDRavi,
                'date_f_ravi': row.dateFRavi,
              },
            )
            .toList(growable: false),
        materiels: materiels
            .map((row) {
              final materialOdooId = _resolveMaterialOdooId(
                row,
                materialReferences,
              );
              if (materialOdooId == null) {
                throw Exception(
                  'Impossible de retrouver le materiel pour la reference "${row.serialNumber ?? row.description ?? ''}"',
                );
              }
              return <String, dynamic>{
                'mobile_uuid': row.mobileUuid,
                'description_odoo_id': materialOdooId,
                'date_mat': feuille.dateForage,
                'quantite': row.quantity?.round(),
                'observation': row.observation,
                'status': row.status,
              };
            })
            .toList(growable: false),
      );

      final feuilleOdooId = (result['odoo_id'] as num?)?.toInt();
      if (feuilleOdooId == null) {
        throw Exception('La synchronisation n\'a pas retourne de feuille Odoo');
      }

      await db.markFeuilleSynced(
        feuilleLocalId: feuilleLocalId,
        feuilleOdooId: feuilleOdooId,
      );

      _existingOdooId = feuilleOdooId;

      if (!mounted) {
        return;
      }

      await _showSuccessDialog('Synchronisation reussie');
      if (!mounted) {
        return;
      }
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const PostLoginMenuScreen()),
        (route) => false,
      );
    } on DioException catch (e) {
      if (!mounted) {
        return;
      }
      await _showErrorDialog(_networkErrorMessage(e));
    } catch (e) {
      if (!mounted) {
        return;
      }
      final message = _cleanErrorMessage(e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _syncing = false;
        });
      }
    }
  }

  String _cleanErrorMessage(Object error) {
    return error.toString().replaceFirst('Exception: ', '').trim();
  }

  String _networkErrorMessage(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Pas de connexion internet.\n\n'
            'Verifiez que la tablette est connectee internet';
      case DioExceptionType.badResponse:
        final status = e.response?.statusCode;
        return 'Le serveur a repondu avec une erreur${status != null ? ' (code $status)' : ''}.\n\n'
            'Reessaie plus tard ou contacte l\'administrateur.';
      case DioExceptionType.cancel:
        return 'Synchronisation annulee.';
      case DioExceptionType.badCertificate:
        return 'Certificat serveur invalide. Contacte l\'administrateur.';
      case DioExceptionType.unknown:
        return 'Impossible de joindre le serveur.\n\n'
            'Verifie ta connexion internet et reessaie.';
    }
  }

  String _formatFuel(double value) {
    final hasDecimals = value != value.roundToDouble();
    return hasDecimals ? value.toStringAsFixed(2) : value.toStringAsFixed(0);
  }

  Task? _findTaskForTimeRow(ReportTimeLogDraft row) {
    if (row.selectedTaskOdooId != null) {
      final task = _findByOdooId<Task>(
        _tasks,
        row.selectedTaskOdooId,
        (item) => item.odooId,
      );
      if (task != null) {
        return task;
      }
    }

    final itemCode = row.codeTache.trim();
    if (itemCode.isEmpty) {
      return null;
    }

    for (final task in _tasks) {
      if ((task.numItem ?? '').trim() == itemCode) {
        return task;
      }
    }

    return null;
  }

  bool _isNohDrillingRow(ReportTimeLogDraft row) {
    final task = _findTaskForTimeRow(row);
    if (task == null) {
      return false;
    }
    return (task.categorie ?? '').trim() == '1' &&
        (task.categorieActivity ?? '').trim() == '3';
  }

  int _parseDurationMinutes(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return 0;
    }
    final parts = trimmed.split(':');
    if (parts.length != 2) {
      return 0;
    }
    final hours = int.tryParse(parts[0]) ?? 0;
    final minutes = int.tryParse(parts[1]) ?? 0;
    return (hours * 60) + minutes;
  }

  int get _totalMetersDrill {
    final draft = ref.read(reportDraftProvider);
    return draft.timeLogs.fold<int>(
      0,
      (sum, row) => sum + _parseInt(row.total),
    );
  }

  double get _totalFuel {
    final draft = ref.read(reportDraftProvider);
    return draft.fuelLogs.fold<double>(
      0,
      (sum, row) => sum + _parseDouble(row.qtyFuel),
    );
  }

  int get _drillingMinutesWithMeterage {
    final draft = ref.read(reportDraftProvider);
    var totalMinutes = 0;
    for (final row in draft.timeLogs) {
      if (!_isNohDrillingRow(row)) {
        continue;
      }
      if (_parseDouble(row.total) <= 0) {
        continue;
      }
      totalMinutes += _parseDurationMinutes(row.duree);
    }
    return totalMinutes;
  }

  double get _penetrationRate {
    final drillMinutes = _drillingMinutesWithMeterage;
    if (drillMinutes <= 0) {
      return 0.0;
    }
    return _totalMetersDrill / (drillMinutes / 60.0);
  }

  String get _penetrationRateText {
    if (_penetrationRate <= 0) {
      return "0";
    }
    return '${_penetrationRate.toStringAsFixed(2)} m/h';
  }

  String get _totalHours {
    final draft = ref.read(reportDraftProvider);
    var totalMinutes = 0;
    for (final row in draft.timeLogs) {
      final parts = row.duree.split(':');
      if (parts.length != 2) {
        continue;
      }
      final hours = int.tryParse(parts[0]) ?? 0;
      final minutes = int.tryParse(parts[1]) ?? 0;
      totalMinutes += (hours * 60) + minutes;
    }

    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}';
  }

  bool _isSupervisorRole(String fonction) {
    final normalized = fonction.trim().toLowerCase();
    return normalized.contains('superviseur') ||
        normalized.contains('supervisor');
  }

  String get _superviseurName {
    final draft = ref.read(reportDraftProvider);
    for (final row in draft.staffLogs) {
      if (_isSupervisorRole(row.fonction) && row.employeNom.trim().isNotEmpty) {
        return row.employeNom.trim();
      }
    }
    return '--';
  }

  String get _operateurNames {
    final draft = ref.read(reportDraftProvider);
    final names = <String>[];
    for (final row in draft.staffLogs) {
      final name = row.employeNom.trim();
      if (name.isEmpty) {
        continue;
      }
      if (_isSupervisorRole(row.fonction)) {
        continue;
      }
      names.add(name);
    }
    if (names.isEmpty) {
      return '--';
    }
    return names.join(', ');
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required Color accent,
    required Widget child,
    VoidCallback? onEdit,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F13233F),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: _textDark,
                    ),
                  ),
                ),
                if (onEdit != null)
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Modifier'),
                    style: TextButton.styleFrom(
                      foregroundColor: accent,
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderField(
    String label,
    String value, {
    bool emphasize = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(
              label,
              softWrap: true,
              style: TextStyle(
                fontSize: 13,
                fontWeight: emphasize ? FontWeight.w700 : FontWeight.w600,
                color: emphasize
                    ? const Color(0xFF18243E)
                    : const Color(0xFF69758C),
              ),
            ),
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: _fieldBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Text(
                value.isEmpty ? '--' : value,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _textDark,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryTile(
    String label,
    String value,
    Color color, {
    String? secondaryValue,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.16),
            color.withValues(alpha: 0.07),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Color(0xFF18243E),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF66738A),
            ),
          ),
          if (secondaryValue != null && secondaryValue.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              secondaryValue,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Color(0xFF44506A),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState(String label) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 14),
      decoration: BoxDecoration(
        color: _fieldBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Text(
        label,
        style: const TextStyle(color: _muted, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _buildInfoRow(String left, String right) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: Text(
              left,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: _textDark,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: Text(
              right,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF526077),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeLogsSection() {
    final draft = ref.watch(reportDraftProvider);
    if (draft.timeLogs.isEmpty) {
      return _buildEmptyState('Aucune ligne de temps ajoutee.');
    }

    return Column(
      children: List.generate(draft.timeLogs.length, (index) {
        final row = draft.timeLogs[index];
        final task = _findTaskForTimeRow(row);
        final taskLabel = task != null && task.libelle.trim().isNotEmpty
            ? task.libelle.trim()
            : '--';
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFD),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE5EBF4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCEBFF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${row.heureDebut} - ${row.heureFin.isEmpty ? '--:--' : row.heureFin}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF144A8A),
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Duree ${row.duree.isEmpty ? '--:--' : row.duree}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF536177),
                    ),
                  ),
                  IconButton(
                    onPressed: () => _openScreen(
                      ProductionScreen(
                        quart: draft.quart ?? 'Day/Jour',
                        dateText: draft.dateText ?? '',
                        projectOdooId: draft.projectOdooId ?? 0,
                        projectDateDJ: draft.projectDateDJ,
                        projectDateDN: draft.projectDateDN,
                        foreuseOdooId: draft.foreuseOdooId ?? 0,
                        locationOdooId: draft.locationOdooId ?? 0,
                        currentFeuilleLocalId:
                            draft.currentFeuilleLocalId ??
                            _currentFeuilleLocalId,
                        initialEditIndex: index,
                      ),
                    ),
                    icon: const Icon(
                      Icons.edit_outlined,
                      color: Color(0xFF2457C5),
                    ),
                    tooltip: 'Modifier cette ligne',
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildInfoRow('Tache', taskLabel),
              _buildInfoRow('Hole No.', row.holeNo.isEmpty ? '--' : row.holeNo),
              _buildInfoRow(
                'De / A',
                '${row.fromDe.isEmpty ? '0' : row.fromDe} -> ${row.toA.isEmpty ? '0' : row.toA}',
              ),
              _buildInfoRow(
                'Total metres',
                row.total.isEmpty ? '0' : row.total,
              ),
              _buildInfoRow(
                'Commentaire',
                row.commentaire.isEmpty ? '--' : row.commentaire,
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildStaffSection() {
    final draft = ref.watch(reportDraftProvider);
    if (draft.staffLogs.isEmpty) {
      return _buildEmptyState('Aucun employe ajoute.');
    }

    return Column(
      children: draft.staffLogs.map((row) {
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFD),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE5EBF4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      row.employeNom.isEmpty ? '--' : row.employeNom,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF18243E),
                        fontSize: 15,
                      ),
                    ),
                  ),
                  if (row.isAbsent)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFE2E2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Absent',
                        style: TextStyle(
                          color: Color(0xFFB3261E),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              _buildInfoRow(
                'Fonction',
                row.fonction.isEmpty ? '--' : row.fonction,
              ),
              _buildInfoRow(
                'Horaire',
                '${row.hDebut.isEmpty ? '--:--' : row.hDebut} -> ${row.hFin.isEmpty ? '--:--' : row.hFin}',
              ),
              _buildInfoRow('Total', row.total.isEmpty ? '--:--' : row.total),
              _buildInfoRow('Observation', row.obs.isEmpty ? '--' : row.obs),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMaterielSection() {
    final draft = ref.watch(reportDraftProvider);
    if (draft.materielLogs.isEmpty) {
      return _buildEmptyState('Aucun materiel ajoute.');
    }

    return Column(
      children: draft.materielLogs.map((row) {
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFD),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE5EBF4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                row.description.isEmpty ? '--' : row.description,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: Color(0xFF18243E),
                ),
              ),
              const SizedBox(height: 10),
              _buildInfoRow('Serie', row.serie.isEmpty ? '--' : row.serie),
              _buildInfoRow(
                'Quantite',
                row.quantite.isEmpty ? '0' : row.quantite,
              ),
              _buildInfoRow(
                'Observation',
                row.observation.isEmpty ? '--' : row.observation,
              ),
              _buildInfoRow(
                'Status',
                row.status.trim().isEmpty
                    ? '--'
                    : materialStatusLabel(row.status),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFuelSection() {
    final draft = ref.watch(reportDraftProvider);
    if (draft.fuelLogs.isEmpty) {
      return _buildEmptyState('Aucune ligne fuel ajoutee.');
    }

    return Column(
      children: draft.fuelLogs.map((row) {
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFD),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE5EBF4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                row.equipement.isEmpty ? '--' : row.equipement,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: Color(0xFF18243E),
                ),
              ),
              const SizedBox(height: 10),
              _buildInfoRow(
                'Qty Fuel',
                row.qtyFuel.isEmpty ? '0' : row.qtyFuel,
              ),
              _buildInfoRow(
                'Horaire equip.',
                '${row.hDebut.isEmpty ? '--:--' : row.hDebut} -> ${row.hFin.isEmpty ? '--:--' : row.hFin}',
              ),
              _buildInfoRow(
                'Horaire ravi.',
                '${row.hDebutRavi.isEmpty ? '--:--' : row.hDebutRavi} -> ${row.hFinRavi.isEmpty ? '--:--' : row.hFinRavi}',
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  /// Carte "Heures equipements auxiliaires" : somme des heures d'utilisation
  /// saisies dans la section Equipement / Fuel, en excluant la foreuse.
  Widget _buildAuxEquipmentHoursSection() {
    final draft = ref.watch(reportDraftProvider);
    final foreuseId = draft.foreuseOdooId;

    final totals = <String, double>{};
    for (final row in draft.fuelLogs) {
      if (foreuseId != null && row.equipmentOdooId == foreuseId) {
        continue;
      }
      final hours = _durationHours(row.hDebut, row.hFin);
      if (hours <= 0) {
        continue;
      }
      final name = row.equipement.trim().isEmpty
          ? 'Equipement non renseigne'
          : row.equipement.trim();
      totals.update(name, (value) => value + hours, ifAbsent: () => hours);
    }

    if (totals.isEmpty) {
      return _buildEmptyState(
        'Aucune heure d\'utilisation d\'equipement auxiliaire renseignee.',
      );
    }

    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...entries.map(
          (entry) => _buildInfoRow(
            entry.key,
            _formatDecimalHour(entry.value),
          ),
        ),
        
      ],
    );
  }

  void _addSignaturePoint(
    List<Offset?> points,
    Offset point,
    VoidCallback onChanged,
  ) {
    setState(() {
      points.add(point);
    });
    onChanged();
  }

  void _endSignatureStroke(List<Offset?> points, VoidCallback onChanged) {
    var didChange = false;
    setState(() {
      if (points.isNotEmpty && points.last != null) {
        points.add(null);
        didChange = true;
      }
    });
    if (didChange) {
      onChanged();
    }
  }

  void _clearSignature(List<Offset?> points, VoidCallback onChanged) {
    setState(() {
      points.clear();
    });
    onChanged();
  }

  bool _signatureHasContent(List<Offset?> points, String? base64Value) {
    if (points.any((point) => point != null)) {
      return true;
    }
    final value = base64Value?.trim() ?? '';
    return value.isNotEmpty;
  }

  Uint8List? _decodeSignatureImage(String? base64Value) {
    final value = base64Value?.trim() ?? '';
    if (value.isEmpty) {
      return null;
    }
    try {
      return base64Decode(value);
    } catch (_) {
      return null;
    }
  }

  Widget _buildSignaturePanel({
    required String title,
    // required String subtitle,
    required List<Offset?> points,
    String? existingSignatureBase64,
    required VoidCallback onClear,
    required VoidCallback onChanged,
    required bool isLocked,
    required VoidCallback onUnlock,
  }) {
    final hasSignature = points.any((point) => point != null);
    final existingSignatureBytes = !hasSignature
        ? _decodeSignatureImage(existingSignatureBase64)
        : null;
    final showExistingSignature = existingSignatureBytes != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFD),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5EBF4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF18243E),
                      ),
                    ),
                    const SizedBox(height: 4),
                    /* Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF6D7990),
                      ),
                    ), */
                  ],
                ),
              ),
              if (isLocked)
                TextButton.icon(
                  onPressed: onUnlock,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Modifier'),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF2457C5),
                  ),
                ),
              TextButton.icon(
                onPressed: onClear,
                icon: const Icon(Icons.restart_alt_outlined, size: 18),
                label: const Text('Effacer'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF2457C5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: 220,
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFD7E0ED)),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            const Color(0xFFFDFEFF),
                            const Color(0xFFF6F9FD),
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: showExistingSignature
                        ? Padding(
                            padding: const EdgeInsets.all(10),
                            child: Image.memory(
                              existingSignatureBytes,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  Positioned.fill(
                    child: CustomPaint(painter: _SignaturePainter(points)),
                  ),
                  if (!isLocked)
                    Positioned.fill(
                      // Listener capte le pointer AVANT le gesture arena :
                      // permet de bloquer le scroll du ListView parent des le
                      // premier contact du doigt, evitant que le scroll vole
                      // le geste de signature.
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (_) {
                          if (!_signatureInteractionActive) {
                            setState(() => _signatureInteractionActive = true);
                          }
                        },
                        onPointerUp: (_) {
                          if (_signatureInteractionActive) {
                            setState(() => _signatureInteractionActive = false);
                          }
                        },
                        onPointerCancel: (_) {
                          if (_signatureInteractionActive) {
                            setState(() => _signatureInteractionActive = false);
                          }
                        },
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: (details) => _addSignaturePoint(
                            points,
                            details.localPosition,
                            onChanged,
                          ),
                          onPanUpdate: (details) => _addSignaturePoint(
                            points,
                            details.localPosition,
                            onChanged,
                          ),
                          onPanEnd: (_) =>
                              _endSignatureStroke(points, onChanged),
                        ),
                      ),
                    ),
                  if (isLocked)
                    Positioned(
                      right: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF2457C5,
                          ).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0xFFD7E0ED)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.lock_outline,
                              size: 14,
                              color: Color(0xFF2457C5),
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Verrouille',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF2457C5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (!hasSignature)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Center(
                          child: showExistingSignature
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.92),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: const Color(0xFFD7E0ED),
                                    ),
                                  ),
                                  child: const Text(
                                    'Signature locale chargee',
                                    style: TextStyle(
                                      color: Color(0xFF51627D),
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                )
                              : const Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.draw_outlined,
                                      color: Color(0xFF8A97AD),
                                      size: 30,
                                    ),
                                    SizedBox(height: 8),
                                    Text(
                                      'Signer ici avec le doigt ou le stylet',
                                      style: TextStyle(
                                        color: Color(0xFF7A879D),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignatureSection() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 900;
        if (isNarrow) {
          return Column(
            children: [
              _buildSignaturePanel(
                title: 'Signature Superviseur Client',
                // subtitle: 'Le representant client signe directement sur la tablette.',
                points: _clientSignaturePoints,
                existingSignatureBase64: _existingClientSignature,
                onClear: () {
                  setState(() => _isClientSignatureLocked = false);
                  _existingClientSignature = null;
                  _clearSignature(_clientSignaturePoints, _saveClientSignature);
                },
                onChanged: _saveClientSignature,
                isLocked: _isClientSignatureLocked,
                onUnlock: () =>
                    setState(() => _isClientSignatureLocked = false),
              ),
              const SizedBox(height: 14),
              _buildSignaturePanel(
                title: 'Signature Superviseur Aurora',
                // subtitle: "Le representant de l'entreprise signe sur la meme feuille.",
                points: _companySignaturePoints,
                existingSignatureBase64: _existingForageSignature,
                onClear: () {
                  setState(() => _isCompanySignatureLocked = false);
                  _existingForageSignature = null;
                  _clearSignature(
                    _companySignaturePoints,
                    _saveCompanySignature,
                  );
                },
                onChanged: _saveCompanySignature,
                isLocked: _isCompanySignatureLocked,
                onUnlock: () =>
                    setState(() => _isCompanySignatureLocked = false),
              ),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _buildSignaturePanel(
                title: 'Signature Superviseur Client',
                // subtitle: 'Le representant client signe directement sur la tablette.',
                points: _clientSignaturePoints,
                existingSignatureBase64: _existingClientSignature,
                onClear: () {
                  setState(() => _isClientSignatureLocked = false);
                  _existingClientSignature = null;
                  _clearSignature(_clientSignaturePoints, _saveClientSignature);
                },
                onChanged: _saveClientSignature,
                isLocked: _isClientSignatureLocked,
                onUnlock: () =>
                    setState(() => _isClientSignatureLocked = false),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _buildSignaturePanel(
                title: 'Signature Superviseur Aurora',
                // subtitle: "Le representant de l'entreprise signe sur la meme feuille.",
                points: _companySignaturePoints,
                existingSignatureBase64: _existingForageSignature,
                onClear: () {
                  setState(() => _isCompanySignatureLocked = false);
                  _existingForageSignature = null;
                  _clearSignature(
                    _companySignaturePoints,
                    _saveCompanySignature,
                  );
                },
                onChanged: _saveCompanySignature,
                isLocked: _isCompanySignatureLocked,
                onUnlock: () =>
                    setState(() => _isCompanySignatureLocked = false),
              ),
            ),
          ],
        );
      },
    );
  }

  void _openScreen(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  Widget build(BuildContext context) {
    final draft = ref.watch(reportDraftProvider);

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
                'Récapitulatif final',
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
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _accentOrange))
          : Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFF4F7FB), Color(0xFFF4F7FB)],
                ),
              ),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                // Physics bloque le scroll quand l'utilisateur est en train
                // de signer (dessine avec le doigt / stylet). Reactif via
                // setState dans le Listener autour du GestureDetector signature.
                physics: _signatureInteractionActive
                    ? const NeverScrollableScrollPhysics()
                    : const ClampingScrollPhysics(),
                children: [
                  Container(
                    margin: const EdgeInsets.only(bottom: 18),
                    padding: const EdgeInsets.all(22),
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
                              'RAPPORT DE FORAGE',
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
                          'Résumé du rapport de forage',
                          style: TextStyle(
                            color: _designNavy,
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Vérification complète avant enregistrement local',
                          style: TextStyle(
                            color: _muted,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            _buildHeroChip(
                              Icons.approval_outlined,
                              draft.quart ?? '--',
                            ),
                            _buildHeroChip(
                              Icons.precision_manufacturing_outlined,
                              _foreuse?.name ?? '--',
                            ),
                            _buildHeroChip(
                              Icons.location_on_outlined,
                              _location?.name ?? '--',
                            ),
                            _buildHeroChip(
                              Icons.calendar_today_outlined,
                              draft.dateText ?? '--',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _buildSectionCard(
                    title: 'Entete feuille',
                    icon: Icons.description_outlined,
                    accent: const Color(0xFF2457C5),
                    onEdit: () => _openScreen(const RegistrationScreen()),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isNarrow = constraints.maxWidth < 760;
                        if (isNarrow) {
                          return Column(
                            children: [
                              _buildHeaderColumn(leftColumn: true),
                              const SizedBox(height: 8),
                              _buildHeaderColumn(leftColumn: false),
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _buildHeaderColumn(leftColumn: true),
                            ),
                            const SizedBox(width: 24),
                            Expanded(
                              child: _buildHeaderColumn(leftColumn: false),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  _buildSectionCard(
                    title: 'Resume global',
                    icon: Icons.insights_outlined,
                    accent: const Color(0xFF0F9D8A),
                    child: GridView.count(
                      crossAxisCount: MediaQuery.of(context).size.width > 700
                          ? 4
                          : 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 1.55,
                      children: [
                        _buildSummaryTile(
                          'Lignes temps',
                          '${draft.timeLogs.length}',
                          const Color(0xFF2457C5),
                        ),
                        _buildSummaryTile(
                          'Employes',
                          '${draft.staffLogs.length}',
                          const Color(0xFFE2802E),
                        ),
                        _buildSummaryTile(
                          'Materiels',
                          '${draft.materielLogs.length}',
                          const Color(0xFF0F9D8A),
                        ),
                        _buildSummaryTile(
                          'Equip Aux/Fuel',
                          '${draft.fuelLogs.length}',
                          const Color(0xFF8A3FFC),
                        ),
                        _buildSummaryTile(
                          'Metres drill',
                          '$_totalMetersDrill',
                          const Color(0xFFDB4437),
                          secondaryValue: _penetrationRateText == '0'
                              ? null
                              : 'Pen. Rate: $_penetrationRateText',
                        ),
                        _buildSummaryTile(
                          'Heures',
                          _totalHours,
                          const Color(0xFF1F7A8C),
                        ),
                        _buildSummaryTile(
                          'Fuel total',
                          _formatFuel(_totalFuel),
                          const Color(0xFF6C9A1F),
                        ),
                        _buildSummaryTile(
                          'Absents',
                          '${draft.staffLogs.where((row) => row.isAbsent).length}',
                          const Color(0xFFB3261E),
                        ),
                      ],
                    ),
                  ),
                  _buildSectionCard(
                    title: 'Heures equipements auxiliaires',
                    icon: Icons.timer_outlined,
                    accent: const Color(0xFF8A3FFC),
                    onEdit: () => _openScreen(const DrillingFuelForm()),
                    child: _buildAuxEquipmentHoursSection(),
                  ),
                  _buildSectionCard(
                    title: 'Ligne de temps',
                    icon: Icons.timeline_outlined,
                    accent: const Color(0xFF2457C5),
                    onEdit: () => _openScreen(
                      ProductionScreen(
                        quart: draft.quart ?? 'Day/Jour',
                        dateText: draft.dateText ?? '',
                        projectOdooId: draft.projectOdooId ?? 0,
                        projectDateDJ: draft.projectDateDJ,
                        projectDateDN: draft.projectDateDN,
                        foreuseOdooId: draft.foreuseOdooId ?? 0,
                        locationOdooId: draft.locationOdooId ?? 0,
                        currentFeuilleLocalId:
                            draft.currentFeuilleLocalId ??
                            _currentFeuilleLocalId,
                        initialEditIndex: draft.timeLogs.length == 1 ? 0 : null,
                      ),
                    ),
                    child: _buildTimeLogsSection(),
                  ),
                  _buildSectionCard(
                    title: 'Personnel',
                    icon: Icons.groups_2_outlined,
                    accent: const Color(0xFFE2802E),
                    onEdit: () => _openScreen(const DrillingStaffForm()),
                    child: _buildStaffSection(),
                  ),
                  _buildSectionCard(
                    title: 'Materiels',
                    icon: Icons.inventory_2_outlined,
                    accent: const Color(0xFF0F9D8A),
                    onEdit: () => _openScreen(const DrillingConsumableForm()),
                    child: _buildMaterielSection(),
                  ),
                  _buildSectionCard(
                    title: 'Equipement auxiliaire / Fuel',
                    icon: Icons.local_gas_station_outlined,
                    accent: const Color(0xFF8A3FFC),
                    onEdit: () => _openScreen(const DrillingFuelForm()),
                    child: _buildFuelSection(),
                  ),
                  _buildSectionCard(
                    title: 'Signatures',
                    icon: Icons.border_color_outlined,
                    accent: const Color(0xFF1F7A8C),
                    child: _buildSignatureSection(),
                  ),
                  const SizedBox(height: 6),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      // Sur ecran etroit (< 560px), on empile les boutons verticalement.
                      final isNarrow = constraints.maxWidth < 560;
                      final backButton = OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text(
                          'Precedent',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _designNavy,
                          side: const BorderSide(color: _border),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.w700,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                          backgroundColor: Colors.white,
                        ),
                      );
                      final syncButton = FilledButton.icon(
                        onPressed: (_saving || _syncing)
                            ? null
                            : _syncCurrentFeuille,
                        icon: _syncing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.sync_outlined),
                        label: Text(
                          _syncing ? 'Synchronisation...' : 'Synchroniser',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0F9D8A),
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: const Color(
                            0xFF0F9D8A,
                          ).withValues(alpha: 0.4),
                          disabledForegroundColor: Colors.white.withValues(
                            alpha: 0.7,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          textStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      );
                      final saveButton = FilledButton.icon(
                        onPressed: (_saving || _syncing)
                            ? null
                            : _saveAllLocally,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _designNavy,
                                ),
                              )
                            : const Icon(Icons.save_outlined),
                        label: Text(
                          _saving
                              ? 'Enregistrement...'
                              : widget.openedFromList
                              ? 'Mettre a jour localement'
                              : 'Enregistrer localement',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: _accentOrange,
                          foregroundColor: _designNavy,
                          disabledBackgroundColor: _accentOrange.withValues(
                            alpha: 0.4,
                          ),
                          disabledForegroundColor: _designNavy.withValues(
                            alpha: 0.6,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          textStyle: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      );

                      if (isNarrow) {
                        // Pile verticale : Enregistrer (principal) en haut, puis Sync, puis Precedent
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            saveButton,
                            if (_canSyncCurrentFeuille) ...[
                              const SizedBox(height: 12),
                              syncButton,
                            ],
                            const SizedBox(height: 12),
                            backButton,
                          ],
                        );
                      }

                      return Row(
                        children: [
                          Expanded(child: backButton),
                          if (_canSyncCurrentFeuille) ...[
                            const SizedBox(width: 12),
                            Expanded(child: syncButton),
                          ],
                          const SizedBox(width: 12),
                          Expanded(flex: 2, child: saveButton),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildHeroChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: _accentOrange, size: 16),
          const SizedBox(width: 8),
          Text(
            text,
            style: const TextStyle(
              color: _textDark,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderColumn({required bool leftColumn}) {
    final draft = ref.watch(reportDraftProvider);
    if (leftColumn) {
      return Column(
        children: [
          _buildHeaderField('Projet', _project?.name ?? '--', emphasize: true),
          _buildHeaderField('Client', _project?.partnerName ?? '--'),
          _buildHeaderField('Quart', draft.quart ?? '--', emphasize: true),
          _buildHeaderField(
            'Foreuse / Drill',
            _foreuse?.name ?? '--',
            emphasize: true,
          ),
          _buildHeaderField('Superviseur', _superviseurName),
          _buildHeaderField('Operateur', _operateurNames),
        ],
      );
    }

    return Column(
      children: [
        _buildHeaderField(
          'Date de forage',
          draft.dateText ?? '--',
          emphasize: true,
        ),
        _buildHeaderField('Location', _location?.name ?? '--', emphasize: true),
        _buildHeaderField('Total meters drill', '$_totalMetersDrill'),
        _buildHeaderField(
          'Hour meter / Compteur horaire',
          _hourMeterController.text.trim().isEmpty
              ? '--'
              : _hourMeterController.text.trim(),
          emphasize: true,
        ),
        _buildHeaderField(
          'Fuel meter / Compteur carburant',
          _fuelMeterController.text.trim().isEmpty
              ? '--'
              : _fuelMeterController.text.trim(),
          emphasize: true,
        ),
        // _buildHeaderField('Compteur d\'horaires de forage', _totalHours),
        _buildHeaderField(
          'Fuel supplied / Carburant approvisionne',
          _formatFuel(_totalFuel),
        ),
      ],
    );
  }
}

class _SignaturePainter extends CustomPainter {
  const _SignaturePainter(this.points);

  final List<Offset?> points;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF13233F)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (var i = 0; i < points.length - 1; i++) {
      final current = points[i];
      final next = points[i + 1];
      if (current != null && next != null) {
        canvas.drawLine(current, next, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) {
    return oldDelegate.points != points;
  }
}
