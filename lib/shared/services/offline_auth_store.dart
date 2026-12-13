import 'dart:convert';

/// Logique du registre local des comptes autorises en hors-ligne.
///
/// Fonctions pures (sans filesystem) pour pouvoir tester la coexistence de
/// plusieurs comptes et la migration de l'ancien fichier.
///
/// Ancien format (v1) : une seule entree a la racine du JSON.
/// Nouveau format (v2) :
/// {
///   "version": 2,
///   "accounts": {
///     "[\"db\",\"login\"]": {
///       "db": "...", "login": "...", "salt": "...",
///       "password_hash": "...", "last_online_login_at": "...",
///       "scope": { "company_id", "company_name", "employee_id",
///                  "employee_name", "assigned_project_ids" }
///     }
///   }
/// }
const int kOfflineAuthStoreVersion = 2;

Map<String, dynamic> emptyOfflineAuthStore() => <String, dynamic>{
      'version': kOfflineAuthStoreVersion,
      'accounts': <String, dynamic>{},
    };

/// Cles encodees en JSON pour eviter les collisions avec un separateur simple.
String offlineAuthAccountKey(String db, String login) =>
    jsonEncode(<String>[db, login]);

/// Lit un fichier/N-JSON, en migrant l'ancien format v1 sans perdre le compte.
Map<String, dynamic> readOfflineAuthStore(String raw) {
  if (raw.trim().isEmpty) {
    return emptyOfflineAuthStore();
  }

  final decoded = jsonDecode(raw);
  if (decoded is! Map) {
    return emptyOfflineAuthStore();
  }
  final map = Map<String, dynamic>.from(decoded);

  final accounts = map['accounts'];
  if (accounts is Map) {
    return <String, dynamic>{
      'version': kOfflineAuthStoreVersion,
      'accounts': Map<String, dynamic>.from(accounts),
    };
  }

  if (map['login'] != null && map['password_hash'] != null) {
    final account = Map<String, dynamic>.from(map);
    return <String, dynamic>{
      'version': kOfflineAuthStoreVersion,
      'accounts': <String, dynamic>{
        offlineAuthAccountKey(
          account['db']?.toString() ?? '',
          account['login']?.toString() ?? '',
        ): account,
      },
    };
  }

  return emptyOfflineAuthStore();
}

/// Ajoute ou remplace uniquement le compte courant ; les autres sont conserves.
Map<String, dynamic> upsertOfflineAuthAccount({
  required Map<String, dynamic> store,
  required String db,
  required String login,
  required String salt,
  required String passwordHash,
  required String lastOnlineLoginAt,
  Map<String, dynamic>? scope,
}) {
  final accounts = Map<String, dynamic>.from(
    (store['accounts'] as Map?) ?? const <String, dynamic>{},
  );
  final key = offlineAuthAccountKey(db, login);
  final previous = accounts[key];

  final entry = <String, dynamic>{
    'db': db,
    'login': login,
    'salt': salt,
    'password_hash': passwordHash,
    'last_online_login_at': lastOnlineLoginAt,
  };
  if (scope != null) {
    entry['scope'] = scope;
  } else if (previous is Map && previous['scope'] != null) {
    entry['scope'] = previous['scope'];
  }
  accounts[key] = entry;

  return <String, dynamic>{
    'version': kOfflineAuthStoreVersion,
    'accounts': accounts,
  };
}

Map<String, dynamic>? findOfflineAuthAccount({
  required Map<String, dynamic> store,
  required String db,
  required String login,
}) {
  final accounts = (store['accounts'] as Map?) ?? const <String, dynamic>{};
  final value = accounts[offlineAuthAccountKey(db, login)];
  if (value == null) {
    return null;
  }
  return Map<String, dynamic>.from(value as Map);
}

int offlineAuthAccountCount(Map<String, dynamic> store) =>
    ((store['accounts'] as Map?) ?? const <String, dynamic>{}).length;

/// Identite (societe + employe) enregistree pour un compte lors de sa
/// derniere connexion online. Sans elle, le hors-ligne ne peut pas savoir
/// quelles informations afficher.
Map<String, dynamic>? offlineAuthScopeFromAccount(
  Map<String, dynamic>? account,
) {
  final scope = account?['scope'];
  if (scope is! Map) {
    return null;
  }
  final map = Map<String, dynamic>.from(scope);
  if (map['employee_id'] == null || map['company_id'] == null) {
    return null;
  }
  return map;
}
