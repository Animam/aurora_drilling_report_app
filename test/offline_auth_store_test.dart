import 'dart:convert';

import 'package:aurora_drilling_report/shared/services/offline_auth_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const db = 'aurora_db';
  const loginX = 'x@example.com';
  const loginY = 'y@example.com';

  Map<String, dynamic> saved(String login, String hash, String date) {
    return upsertOfflineAuthAccount(
      store: emptyOfflineAuthStore(),
      db: db,
      login: login,
      salt: 'salt-$login',
      passwordHash: hash,
      lastOnlineLoginAt: date,
    );
  }

  test('ancien format v1 est migre sans perdre le compte', () {
    final legacy = jsonEncode({
      'db': db,
      'login': loginX,
      'salt': 'salt-x',
      'password_hash': 'hash-x',
      'last_online_login_at': '2026-01-01T00:00:00.000Z',
    });

    final store = readOfflineAuthStore(legacy);

    expect(store['version'], kOfflineAuthStoreVersion);
    expect(offlineAuthAccountCount(store), 1);
    expect(
      findOfflineAuthAccount(store: store, db: db, login: loginX),
      isNotNull,
    );
    expect(
      findOfflineAuthAccount(store: store, db: db, login: loginX)?['password_hash'],
      'hash-x',
    );
  });

  test('deux comptes peuvent coexister', () {
    final store = upsertOfflineAuthAccount(
      store: saved(loginX, 'hash-x', '2026-01-01T00:00:00.000Z'),
      db: db,
      login: loginY,
      salt: 'salt-y',
      passwordHash: 'hash-y',
      lastOnlineLoginAt: '2026-02-01T00:00:00.000Z',
    );

    expect(offlineAuthAccountCount(store), 2);
    expect(
      findOfflineAuthAccount(store: store, db: db, login: loginX)?['password_hash'],
      'hash-x',
    );
    expect(
      findOfflineAuthAccount(store: store, db: db, login: loginY)?['password_hash'],
      'hash-y',
    );
  });

  test('une reconnexion ne met a jour que le compte courant', () {
    var store = upsertOfflineAuthAccount(
      store: saved(loginX, 'hash-x', '2026-01-01T00:00:00.000Z'),
      db: db,
      login: loginY,
      salt: 'salt-y',
      passwordHash: 'hash-y',
      lastOnlineLoginAt: '2026-02-01T00:00:00.000Z',
    );

    store = upsertOfflineAuthAccount(
      store: store,
      db: db,
      login: loginY,
      salt: 'salt-y-2',
      passwordHash: 'hash-y-2',
      lastOnlineLoginAt: '2026-03-01T00:00:00.000Z',
    );

    expect(offlineAuthAccountCount(store), 2);
    expect(
      findOfflineAuthAccount(store: store, db: db, login: loginX)?['password_hash'],
      'hash-x',
    );
    expect(
      findOfflineAuthAccount(store: store, db: db, login: loginX)?['last_online_login_at'],
      '2026-01-01T00:00:00.000Z',
    );
    expect(
      findOfflineAuthAccount(store: store, db: db, login: loginY)?['password_hash'],
      'hash-y-2',
    );
  });

  test('la recherche est stricte sur db et login', () {
    final store = saved(loginX, 'hash-x', '2026-01-01T00:00:00.000Z');

    expect(findOfflineAuthAccount(store: store, db: db, login: loginX), isNotNull);
    expect(findOfflineAuthAccount(store: store, db: 'autre_db', login: loginX), isNull);
    expect(findOfflineAuthAccount(store: store, db: db, login: loginY), isNull);
  });

  test('l identite est enregistree par compte et preservee', () {
    Map<String, dynamic> withScope(String login) {
      return upsertOfflineAuthAccount(
        store: emptyOfflineAuthStore(),
        db: db,
        login: login,
        salt: 'salt-$login',
        passwordHash: 'hash-$login',
        lastOnlineLoginAt: '2026-01-01T00:00:00.000Z',
        scope: <String, dynamic>{
          'company_id': 1,
          'company_name': 'TENGA',
          'employee_id': login == loginX ? 10 : 20,
          'employee_name': login,
          'assigned_project_ids': <int>[7],
        },
      );
    }

    final store = upsertOfflineAuthAccount(
      store: withScope(loginX),
      db: db,
      login: loginY,
      salt: 'salt-y',
      passwordHash: 'hash-y',
      lastOnlineLoginAt: '2026-02-01T00:00:00.000Z',
      scope: <String, dynamic>{
        'company_id': 1,
        'company_name': 'TENGA',
        'employee_id': 20,
        'employee_name': loginY,
        'assigned_project_ids': <int>[7],
      },
    );

    final scopeX = offlineAuthScopeFromAccount(
      findOfflineAuthAccount(store: store, db: db, login: loginX),
    );
    final scopeY = offlineAuthScopeFromAccount(
      findOfflineAuthAccount(store: store, db: db, login: loginY),
    );
    expect(scopeX?['employee_name'], loginX);
    expect(scopeX?['employee_id'], 10);
    expect(scopeY?['employee_name'], loginY);
    expect(scopeY?['employee_id'], 20);

    final legacy = saved('legacy@example.com', 'hash-legacy', '2026-01-01T00:00:00.000Z');
    expect(
      offlineAuthScopeFromAccount(
        findOfflineAuthAccount(store: legacy, db: db, login: 'legacy@example.com'),
      ),
      isNull,
    );
  });

  test('format v2 est relu tel quel et une entree vide est acceptee', () {
    final store = saved(loginX, 'hash-x', '2026-01-01T00:00:00.000Z');
    final raw = jsonEncode(store);

    expect(offlineAuthAccountCount(readOfflineAuthStore(raw)), 1);
    expect(offlineAuthAccountCount(readOfflineAuthStore('')), 0);
    expect(offlineAuthAccountCount(readOfflineAuthStore('[]')), 0);
  });
}
