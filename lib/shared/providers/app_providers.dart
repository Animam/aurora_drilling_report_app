import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/db/app_database.dart';
import '../services/admin_code_service.dart';
import '../services/kiosk_service.dart';
import '../services/project_drilling_task_store.dart';
import '../services/project_hole_progress_store.dart';
import '../services/project_drilling_type_store.dart';
import '../services/material_tag_store.dart';
import '../services/mobile_scope_cache_service.dart';
import '../services/offline_auth_service.dart';
import '../services/tablet_company_lock_service.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final kioskServiceProvider = Provider<KioskService>((ref) {
  return KioskService();
});

final adminCodeServiceProvider = Provider<AdminCodeService>((ref) {
  return AdminCodeService();
});

final tabletCompanyLockProvider = Provider<TabletCompanyLockService>((ref) {
  return TabletCompanyLockService();
});

final projectDrillingTaskStoreProvider = Provider<ProjectDrillingTaskStore>((ref) {
  return ProjectDrillingTaskStore();
});

final projectHoleProgressStoreProvider = Provider<ProjectHoleProgressStore>((ref) {
  return ProjectHoleProgressStore();
});

final mobileScopeCacheProvider = Provider<MobileScopeCacheService>((ref) {
  return MobileScopeCacheService();
});

final projectDrillingTypeStoreProvider = Provider<ProjectDrillingTypeStore>((ref) {
  return ProjectDrillingTypeStore();
});

final materialTagStoreProvider = Provider<MaterialTagStore>((ref) {
  return MaterialTagStore();
});

final offlineAuthServiceProvider = Provider<OfflineAuthService>((ref) {
  return OfflineAuthService();
});
