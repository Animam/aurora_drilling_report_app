import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Service du code PIN admin du mode kiosque.
///
/// Le code par defaut est [defaultAdminCode]. Il peut etre modifie depuis
/// l'option admin (une fois deboque) et est alors stocke hache (sha256) dans
/// un fichier JSON local, sur le meme principe que les autres services de
/// l'application (offline_auth.json, tablet_company_lock.json...).
///
/// Apres une desinstallation / reinstallation de l'application, le fichier
/// disparait avec les donnees de l'app : le code redevient le code par
/// defaut.
class AdminCodeService {
  static const _fileName = 'admin_code.json';

  /// Code admin par defaut (a communiquer aux responsables terrain).
  static const defaultAdminCode = '123456';

  Future<Map<String, dynamic>?> _read() async {
    final file = await _getFile();
    if (!await file.exists()) {
      return null;
    }
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) {
      return null;
    }
    return Map<String, dynamic>.from(jsonDecode(raw) as Map);
  }

  /// Verifie le code admin fourni.
  Future<bool> validate(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      return false;
    }

    final data = await _read();
    if (data == null) {
      // Pas de code personnalise enregistre -> code par defaut.
      return trimmed == defaultAdminCode;
    }

    final storedHash = data['code_hash']?.toString() ?? '';
    if (storedHash.isEmpty) {
      return trimmed == defaultAdminCode;
    }

    return _hash(trimmed) == storedHash;
  }

  /// Enregistre un nouveau code admin (hache).
  Future<void> changeCode(String newCode) async {
    final trimmed = newCode.trim();
    if (trimmed.isEmpty) {
      throw Exception('Le code ne peut pas etre vide');
    }

    final file = await _getFile();
    await file.writeAsString(
      jsonEncode({
        'code_hash': _hash(trimmed),
        'changed_at': DateTime.now().toUtc().toIso8601String(),
      }),
      flush: true,
    );
  }

  /// Remet le code par defaut (efface le code personnalise).
  Future<void> resetToDefault() async {
    final file = await _getFile();
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// Indique si un code personnalise est enregistre (pour l'affichage).
  Future<bool> hasCustomCode() async {
    final data = await _read();
    return data != null && (data['code_hash']?.toString() ?? '').isNotEmpty;
  }

  String _hash(String code) {
    return sha256.convert(utf8.encode('tenga-kibare:$code')).toString();
  }

  Future<File> _getFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, _fileName));
  }
}
