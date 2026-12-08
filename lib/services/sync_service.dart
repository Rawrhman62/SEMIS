import 'dart:async';

import 'package:flutter/foundation.dart';

import 'auth_service.dart';
import 'database_helper.dart';
import 'drive_service.dart';

/// Mengelola background sync: unggah data pending ke Google Drive saat online.
class SyncService {
  SyncService._internal();
  static final SyncService instance = SyncService._internal();

  final ValueNotifier<bool> isSyncing = ValueNotifier(false);
  final ValueNotifier<DateTime?> lastSyncedAt = ValueNotifier(null);
  final ValueNotifier<String?> syncError = ValueNotifier(null);
  final ValueNotifier<bool> isRefreshing = ValueNotifier(false);

  StreamSubscription<bool>? _connectivitySub;
  Timer? _databaseSyncDebounce;
  bool _isInitialized = false;

  /// Mulai listening perubahan koneksi. Panggil sekali dari main.dart.
  void initialize() {
    if (_isInitialized) return;

    AuthService.instance.isOnlineNotifier.addListener(_onConnectivityChanged);
    AuthService.instance.currentUserNotifier.addListener(_onUserChanged);
    DatabaseHelper.instance.changeRevision
        .addListener(_onLocalDatabaseChanged);
    _isInitialized = true;
    debugPrint('[Sync] SyncService initialized.');

    if (AuthService.instance.isOnlineNotifier.value) {
      Future.delayed(const Duration(seconds: 2), () async {
        if (_isInitialized) {
          await triggerBackgroundRefresh();
          await _triggerSync();
        }
      });
    }
  }

  void _onConnectivityChanged() {
    final isOnline = AuthService.instance.isOnlineNotifier.value;
    if (isOnline) {
      debugPrint('[Sync] Koneksi tersedia, memulai background sync...');
      unawaited(() async {
        await triggerBackgroundRefresh();
        await _triggerSync();
      }());
    }
  }

  void _onUserChanged() {
    final user = AuthService.instance.currentUserNotifier.value;
    if (user?.accessToken == null ||
        !AuthService.instance.isOnlineNotifier.value) {
      return;
    }
    unawaited(() async {
      await triggerBackgroundRefresh();
      await _triggerSync();
    }());
  }

  void _onLocalDatabaseChanged() {
    if (!_isInitialized) return;
    _databaseSyncDebounce?.cancel();
    _databaseSyncDebounce = Timer(const Duration(seconds: 2), () {
      if (AuthService.instance.isOnlineNotifier.value) {
        unawaited(_triggerSync());
      }
    });
  }

  /// Trigger sync manual (bisa dipanggil dari UI).
  Future<void> triggerManualSync() => _triggerSync();

  /// Background refresh: tarik data terbaru dari Drive ke local DB.
  Future<void> triggerBackgroundRefresh() async {
    if (kIsWeb) return; // web: Firestore realtime
    if (isRefreshing.value) return;
    if (isSyncing.value) {
      while (isSyncing.value && _isInitialized) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      if (_isInitialized) await triggerBackgroundRefresh();
      return;
    }
    final user = AuthService.instance.currentUserNotifier.value;
    if (user == null || user.accessToken == null) return;

    isRefreshing.value = true;
    debugPrint('[Sync] Background refresh dimulai...');
    try {
      await DriveService.instance.syncPrivateDatabase(user.accessToken!);
      await DriveService.instance.fetchAndRefreshLocalCache(user.accessToken!);
    } catch (e) {
      debugPrint('[Sync] Background refresh error: $e');
    } finally {
      isRefreshing.value = false;
    }
  }

  Future<void> _triggerSync() async {
    if (kIsWeb) {
      debugPrint('[Sync] Web: Firestore realtime aktif, skip Drive sync.');
      return;
    }

    if (isSyncing.value) return;
    if (isRefreshing.value) {
      while (isRefreshing.value && _isInitialized) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      if (_isInitialized) await _triggerSync();
      return;
    }

    final user = AuthService.instance.currentUserNotifier.value;
    if (user == null || user.accessToken == null) {
      debugPrint('[Sync] Tidak ada sesi aktif, skip sync.');
      return;
    }

    isSyncing.value = true;
    syncError.value = null;
    try {
      final pendingItems = await DatabaseHelper.instance.getPendingSync();
      if (pendingItems.isNotEmpty) {
        debugPrint(
            '[Sync] Mengunggah ${pendingItems.length} record ke Google Drive...');
        final success = await DriveService.instance.uploadMaster(
          accessToken: user.accessToken!,
          pendingRecords: pendingItems,
        );
        if (!success) {
          syncError.value =
              'Gagal mengunggah data ternak ke Google Drive.';
          return;
        }
        for (final item in pendingItems) {
          await DatabaseHelper.instance.markAsSynced(item.id);
        }
      }

      await DriveService.instance.syncPrivateDatabase(user.accessToken!);
      await DriveService.instance
          .fetchAndRefreshLocalCache(user.accessToken!);

      lastSyncedAt.value = DateTime.now();
      debugPrint('[Sync] Database akun pribadi berhasil disinkronkan.');
    } catch (e) {
      syncError.value = 'Error sinkronisasi: $e';
      debugPrint('[Sync] Error: $e');
    } finally {
      isSyncing.value = false;
    }
  }

  void dispose() {
    _connectivitySub?.cancel();
    _databaseSyncDebounce?.cancel();
    AuthService.instance.isOnlineNotifier
        .removeListener(_onConnectivityChanged);
    AuthService.instance.currentUserNotifier.removeListener(_onUserChanged);
    DatabaseHelper.instance.changeRevision
        .removeListener(_onLocalDatabaseChanged);
    isSyncing.dispose();
    lastSyncedAt.dispose();
    syncError.dispose();
    isRefreshing.dispose();
    _isInitialized = false;
  }
}