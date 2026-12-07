import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/livestock.dart';
import 'database_helper.dart';

/// Mengelola komunikasi dengan Google Drive API untuk sinkronisasi data ternak.
class DriveService {
  DriveService._internal();
  static final DriveService instance = DriveService._internal();

  static const String _driveApiBase = 'https://www.googleapis.com/drive/v3';
  static const String _uploadApiBase =
      'https://www.googleapis.com/upload/drive/v3';
  static const String _masterFileName = 'semis_livestock_master.json';
  static const String _databaseFileName = 'semis_private_database_v1.json';

  // ─── DATABASE SNAPSHOT (appDataFolder) ─────────────────────────────────────

  Future<String?> _getDatabaseFileId(String accessToken) async {
    final uri = Uri.parse('$_driveApiBase/files?spaces=appDataFolder'
        '&q=name%3D%27$_databaseFileName%27&fields=files(id)&pageSize=1');
    final response = await http
        .get(uri, headers: _authHeaders(accessToken))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception(
          'Google Drive gagal mencari database (${response.statusCode}).');
    }
    final files =
        (jsonDecode(response.body) as Map<String, dynamic>)['files']
                as List<dynamic>? ??
            [];
    return files.isEmpty ? null : files.first['id'] as String?;
  }

  /// Sinkronisasi snapshot database lokal ↔ Drive appDataFolder.
  /// Di web: skip (Firestore realtime sudah sumber utama).
  Future<void> syncPrivateDatabase(String accessToken) async {
    if (kIsWeb) {
      debugPrint('[Drive] Web: skip syncPrivateDatabase.');
      return;
    }

    final fileId = await _getDatabaseFileId(accessToken);
    if (fileId != null) {
      final response = await http.get(
        Uri.parse('$_driveApiBase/files/$fileId?alt=media'),
        headers: _authHeaders(accessToken),
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw Exception(
            'Google Drive gagal mengunduh database (${response.statusCode}).');
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Cadangan database cloud tidak valid.');
      }
      await DatabaseHelper.instance.mergeCloudSnapshot(decoded);
    }

    final bytes = utf8.encode(
        jsonEncode(await DatabaseHelper.instance.exportCloudSnapshot()));
    if (fileId == null) {
      final metadata = jsonEncode({
        'name': _databaseFileName,
        'parents': ['appDataFolder'],
        'mimeType': 'application/json',
      });
      final boundary =
          'semis_db_${DateTime.now().millisecondsSinceEpoch}';
      final multipart = '--$boundary\r\n'
          'Content-Type: application/json; charset=UTF-8\r\n\r\n$metadata\r\n'
          '--$boundary\r\nContent-Type: application/json\r\n\r\n'
          '${utf8.decode(bytes)}\r\n--$boundary--';
      final response = await http
          .post(
            Uri.parse(
                '$_uploadApiBase/files?uploadType=multipart&fields=id'),
            headers: {
              ..._authHeaders(accessToken),
              'Content-Type': 'multipart/related; boundary=$boundary',
            },
            body: utf8.encode(multipart),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception(
            'Google Drive gagal menyimpan database (${response.statusCode}).');
      }
    } else {
      final response = await http.patch(
        Uri.parse('$_uploadApiBase/files/$fileId?uploadType=media'),
        headers: {
          ..._authHeaders(accessToken),
          'Content-Type': 'application/json',
        },
        body: bytes,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw Exception(
            'Google Drive gagal memperbarui database (${response.statusCode}).');
      }
    }
    debugPrint('[Drive] Database akun pribadi berhasil disinkronkan.');
  }

  // ─── MASTER JSON (list ternak) ────────────────────────────────────────────

  Future<String?> _getMasterFileId(String accessToken) async {
    final uri = Uri.parse(
      '$_driveApiBase/files'
      '?spaces=appDataFolder'
      '&q=name%3D%27$_masterFileName%27'
      '&fields=files(id)',
    );
    final response = await http.get(uri, headers: _authHeaders(accessToken));
    if (response.statusCode == 200) {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final files = body['files'] as List<dynamic>;
      if (files.isNotEmpty) return files.first['id'] as String?;
    } else {
      debugPrint(
          '[Drive] Get file list error: ${response.statusCode} ${response.body}');
    }
    return null;
  }

  Future<List<Livestock>> downloadMaster(String accessToken) async {
    final fileId = await _getMasterFileId(accessToken);
    if (fileId == null) return [];

    final uri = Uri.parse('$_driveApiBase/files/$fileId?alt=media');
    final response = await http.get(uri, headers: _authHeaders(accessToken));
    if (response.statusCode == 200) {
      try {
        final list = jsonDecode(response.body) as List<dynamic>;
        return list
            .map((e) => Livestock.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (e) {
        debugPrint('[Drive] Parse master JSON error: $e');
        return [];
      }
    }
    debugPrint('[Drive] Download error: ${response.statusCode}');
    return [];
  }

  Future<bool> uploadMaster({
    required String accessToken,
    required List<Livestock> pendingRecords,
  }) async {
    if (kIsWeb) return true; // web: Firestore realtime

    final existing = await downloadMaster(accessToken);
    final Map<String, Livestock> merged = {
      for (final e in existing) e.id: e,
    };
    for (final record in pendingRecords) {
      merged[record.id] = record.copyWith(statusSync: SyncStatus.synced);
    }

    final jsonBody = jsonEncode(merged.values.map((e) => e.toJson()).toList());
    final bodyBytes = utf8.encode(jsonBody);
    final fileId = await _getMasterFileId(accessToken);

    if (fileId == null) {
      return await _createFile(accessToken, bodyBytes);
    }
    return await _updateFile(accessToken, fileId, bodyBytes);
  }

  Future<bool> _createFile(String accessToken, List<int> body) async {
    final metadata = jsonEncode({
      'name': _masterFileName,
      'parents': ['appDataFolder'],
      'mimeType': 'application/json',
    });

    final boundary =
        'semis_boundary_${DateTime.now().millisecondsSinceEpoch}';
    final multipart = '--$boundary\r\n'
        'Content-Type: application/json; charset=UTF-8\r\n\r\n'
        '$metadata\r\n'
        '--$boundary\r\n'
        'Content-Type: application/json\r\n\r\n'
        '${utf8.decode(body)}\r\n'
        '--$boundary--';

    final uri =
        Uri.parse('$_uploadApiBase/files?uploadType=multipart&fields=id');
    final response = await http.post(
      uri,
      headers: {
        ..._authHeaders(accessToken),
        'Content-Type': 'multipart/related; boundary=$boundary',
      },
      body: utf8.encode(multipart),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      debugPrint('[Drive] File master dibuat.');
      return true;
    }
    debugPrint(
        '[Drive] Create error: ${response.statusCode} ${response.body}');
    return false;
  }

  Future<bool> _updateFile(
      String accessToken, String fileId, List<int> body) async {
    final uri =
        Uri.parse('$_uploadApiBase/files/$fileId?uploadType=media');
    final response = await http.patch(
      uri,
      headers: {
        ..._authHeaders(accessToken),
        'Content-Type': 'application/json',
      },
      body: body,
    );
    if (response.statusCode == 200) {
      debugPrint('[Drive] File master diperbarui.');
      return true;
    }
    debugPrint(
        '[Drive] Update error: ${response.statusCode} ${response.body}');
    return false;
  }

  /// Background refresh: unduh master dari Drive, upsert ke DB lokal.
  /// Record lokal 'pending' TIDAK ditimpa (local priority).
  Future<bool> fetchAndRefreshLocalCache(String accessToken) async {
    if (kIsWeb) return false;

    debugPrint('[Drive] Background refresh dari Drive...');
    final driveRecords = await downloadMaster(accessToken);
    if (driveRecords.isEmpty) {
      debugPrint('[Drive] Tidak ada data di Drive atau gagal mengunduh.');
      return false;
    }

    for (final remote in driveRecords) {
      if (remote.isDeleted) continue;

      final local =
          await DatabaseHelper.instance.getLivestockById(remote.id);

      if (local == null) {
        await DatabaseHelper.instance.upsertLivestockFromCloud(remote);
      } else if (local.statusSync == SyncStatus.synced &&
          remote.updatedAt.isAfter(local.updatedAt)) {
        await DatabaseHelper.instance.upsertLivestockFromCloud(remote);
      }
    }
    debugPrint(
        '[Drive] Refresh selesai: ${driveRecords.length} record diproses.');
    return true;
  }

  Map<String, String> _authHeaders(String accessToken) => {
        'Authorization': 'Bearer $accessToken',
      };
}