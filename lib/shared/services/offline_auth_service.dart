import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'offline_auth_store.dart';

/// Stocke localement les credentials de **chaque** compte ayant reussi une
/// connexion online, et permet une revalidation offline dans une fenetre
/// de temps limitee.
///
/// Chaque compte a son propre salt, son hash, sa date de derniere connexion
/// online et un instantane de son identite (societe, employe, projets) :
/// connecter un autre compte avec internet ne retire pas l'acces hors-ligne
/// des comptes deja enregistres, ne prolonge pas leur expiration, et le
/// login hors-ligne restaure bien l'identite du compte saisi.
///
/// Fichier stocke : `offline_auth.json` dans le documents directory.
/// Format v2 : voir [offline_auth_store.dart]. L'ancien format (un seul
/// compte a la racine) est migre automatiquement a la lecture.
class OfflineAuthService {
  static const _fileName = 'offline_auth.json';

  /// Duree de vie de la session offline sans reconnexion online, par compte.
  static const Duration offlineSessionMaxAge = Duration(days: 7);

  Future<Map<String, dynamic>> _readStore() async {
    final file = await _getFile();
    if (!await file.exists()) {
      return emptyOfflineAuthStore();
    }
    final raw = await file.readAsString();
    return readOfflineAuthStore(raw);
  }

  Future<void> _writeStore(Map<String, dynamic> store) async {
    final file = await _getFile();
    await file.writeAsString(jsonEncode(store), flush: true);
  }

  /// Enregistre (ou met a jour) uniquement le compte courant.
  Future<void> saveCredentials({
    required String db,
    required String login,
    required String password,
    required Map<String, dynamic> scope,
  }) async {
    final salt = _generateSalt();
    final hash = _hashPassword(password: password, salt: salt);
    final store = await _readStore();
    await _writeStore(
      upsertOfflineAuthAccount(
        store: store,
        db: db,
        login: login,
        salt: salt,
        passwordHash: hash,
        lastOnlineLoginAt: DateTime.now().toUtc().toIso8601String(),
        scope: scope,
      ),
    );
  }

  /// Identite a restaurer avant d'ouvrir le menu apres un login hors-ligne.
  Future<Map<String, dynamic>?> scopeFor({
    required String db,
    required String login,
  }) async {
    final store = await _readStore();
    return offlineAuthScopeFromAccount(
      findOfflineAuthAccount(store: store, db: db, login: login),
    );
  }

  /// Valide les credentials du compte demande, sans toucher aux autres comptes.
  Future<OfflineAuthResult> validateOffline({
    required String db,
    required String login,
    required String password,
  }) async {
    final store = await _readStore();
    final data = findOfflineAuthAccount(store: store, db: db, login: login);
    if (data == null) {
      return offlineAuthAccountCount(store) == 0
          ? OfflineAuthResult.noCredentialsStored
          : OfflineAuthResult.credentialsMismatch;
    }

    final storedDb = data['db']?.toString() ?? '';
    final storedLogin = data['login']?.toString() ?? '';
    if (storedDb != db || storedLogin != login) {
      return OfflineAuthResult.credentialsMismatch;
    }

    final salt = data['salt']?.toString() ?? '';
    final storedHash = data['password_hash']?.toString() ?? '';
    final computed = _hashPassword(password: password, salt: salt);
    if (computed != storedHash) {
      return OfflineAuthResult.wrongPassword;
    }

    final lastLoginRaw = data['last_online_login_at']?.toString();
    if (lastLoginRaw == null || lastLoginRaw.isEmpty) {
      return OfflineAuthResult.expired;
    }
    final lastLogin = DateTime.tryParse(lastLoginRaw);
    if (lastLogin == null) {
      return OfflineAuthResult.expired;
    }
    final age = DateTime.now().toUtc().difference(lastLogin.toUtc());
    if (age > offlineSessionMaxAge) {
      return OfflineAuthResult.expired;
    }

    if (offlineAuthScopeFromAccount(data) == null) {
      return OfflineAuthResult.missingScope;
    }

    return OfflineAuthResult.valid;
  }

  Future<bool> hasStoredCredentialsFor({
    required String db,
    required String login,
  }) async {
    final store = await _readStore();
    return findOfflineAuthAccount(store: store, db: db, login: login) != null;
  }

  /// Supprime tous les comptes. Utilise lors d'un changement de societe.
  Future<void> clear() async {
    final file = await _getFile();
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<File> _getFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, _fileName));
  }

  String _generateSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  String _hashPassword({required String password, required String salt}) {
    final bytes = utf8.encode(salt + password);
    return sha256.convert(bytes).toString();
  }
}

enum OfflineAuthResult {
  valid,
  noCredentialsStored,
  credentialsMismatch,
  wrongPassword,
  expired,
  /// Credentials corrects mais identite non enregistree : il faut une
  /// connexion online pour eviter d'afficher les informations d'un autre compte.
  missingScope,
}
