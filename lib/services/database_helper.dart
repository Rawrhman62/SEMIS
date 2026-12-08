import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_core/firebase_core.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/livestock.dart';
import '../models/records.dart';

/// Mengelola local SQLite database (mobile) dan Cloud Firestore (web).
class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static const String _dbName = 'semis_livestock.db';
  static const int _dbVersion = 2;

  static const String tableLivestock = 'livestock';
  static const String tableHealth = 'health_records';
  static const String tableGrowth = 'growth_records';
  static const String tablePens = 'pens';
  static const String tableBreeding = 'breeding_records';
  static const String tableUsers = 'users';
  static const String _tableCloudState = 'cloud_record_state';

  final ValueNotifier<int> changeRevision = ValueNotifier<int>(0);
  void _notifyChanged() => changeRevision.value++;

  Database? _db;

  Future<Database> get database async {
    _db ??= await _initDb();
    return _db!;
  }

  // ─── FIREBASE USER & UID GUARD ────────────────────────────────────────────

  String get _currentUid {
    final uid = firebase_auth.FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      throw StateError('User belum login. Tidak bisa mengakses database.');
    }
    return uid;
  }

  Future<void> _ensureFirebaseUser() async {
    if (Firebase.apps.isEmpty) {
      throw StateError('Firebase belum diinisialisasi. Periksa main.dart.');
    }
    if (firebase_auth.FirebaseAuth.instance.currentUser != null) return;

    try {
      await firebase_auth.FirebaseAuth.instance.signInAnonymously().timeout(
            const Duration(seconds: 12),
            onTimeout: () => throw TimeoutException(
              'Firebase Auth tidak merespons.',
            ),
          );
    } on firebase_auth.FirebaseAuthException catch (error) {
      throw StateError(
        'Autentikasi Firebase gagal (${error.code}). Login ulang.',
      );
    }
  }

  // ─── INIT SQLITE (MOBILE) ─────────────────────────────────────────────────

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);

    final db = await openDatabase(
      path,
      version: _dbVersion,
      onCreate: (db, version) async {
        await _createTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createTables(db);
          try {
            await db.execute('ALTER TABLE $tableLivestock ADD COLUMN sire_id TEXT');
          } catch (_) {}
          try {
            await db.execute('ALTER TABLE $tableLivestock ADD COLUMN dam_id TEXT');
          } catch (_) {}
          try {
            await db.execute('ALTER TABLE $tableLivestock ADD COLUMN weight REAL');
          } catch (_) {}
          try {
            await db.execute('ALTER TABLE $tableLivestock ADD COLUMN notes TEXT');
          } catch (_) {}
        }
      },
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_tableCloudState (
        table_name TEXT NOT NULL,
        row_id TEXT NOT NULL,
        modified_at TEXT NOT NULL,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (table_name, row_id)
      )
    ''');

    return db;
  }

  Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableLivestock (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        species TEXT NOT NULL,
        breed TEXT NOT NULL,
        sex TEXT NOT NULL,
        birth_date TEXT NOT NULL,
        health_status TEXT NOT NULL,
        pen TEXT NOT NULL,
        status_sync TEXT NOT NULL DEFAULT 'pending',
        updated_at TEXT NOT NULL,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        sire_id TEXT,
        dam_id TEXT,
        weight REAL,
        notes TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableHealth (
        id TEXT PRIMARY KEY,
        livestock_id TEXT NOT NULL,
        date TEXT NOT NULL,
        condition TEXT NOT NULL,
        diagnosis TEXT NOT NULL,
        treatment TEXT NOT NULL,
        notes TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableGrowth (
        id TEXT PRIMARY KEY,
        livestock_id TEXT NOT NULL,
        date TEXT NOT NULL,
        weight REAL NOT NULL,
        height REAL,
        notes TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tablePens (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        capacity INTEGER NOT NULL,
        location TEXT NOT NULL,
        notes TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableBreeding (
        id TEXT PRIMARY KEY,
        sire_id TEXT NOT NULL,
        dam_id TEXT NOT NULL,
        mating_date TEXT NOT NULL,
        expected_birth_date TEXT NOT NULL,
        actual_birth_date TEXT,
        status TEXT NOT NULL,
        offspring_count INTEGER NOT NULL DEFAULT 0,
        notes TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableUsers (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        email TEXT NOT NULL,
        role TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1
      )
    ''');
  }

  // ─── LIVESTOCK CRUD ────────────────────────────────────────────────────────

  Future<void> insertLivestock(Livestock livestock) async {
    final pens = await getAllPens();
    if (pens.isEmpty) {
      throw StateError('Tambahkan kandang terlebih dahulu sebelum menambahkan domba.');
    }
    if (!pens.any((pen) => pen.name == livestock.pen)) {
      throw StateError('Kandang yang dipilih tidak ditemukan.');
    }

    if (kIsWeb) {
      await _ensureFirebaseUser();
      await FirebaseFirestore.instance
          .collection('livestock')
          .doc(livestock.id)
          .set({
            ...livestock
                .copyWith(
                  statusSync: SyncStatus.synced,
                  updatedAt: DateTime.now(),
                )
                .toMap(),
            'owner_uid': _currentUid,
          })
          .timeout(const Duration(seconds: 12));
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.insert(
      tableLivestock,
      livestock
          .copyWith(
            statusSync: SyncStatus.pending,
            updatedAt: DateTime.now(),
          )
          .toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    await _markCloudChanged(tableLivestock, livestock.id);
    _notifyChanged();
  }

  Future<void> upsertLivestockFromCloud(Livestock livestock) async {
    if (kIsWeb) return;
    final db = await database;
    await db.insert(
      tableLivestock,
      livestock.copyWith(statusSync: SyncStatus.synced).toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await _markCloudChanged(tableLivestock, livestock.id);
    _notifyChanged();
  }

  Future<List<Livestock>> getAllLivestock() async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      final snapshot = await FirebaseFirestore.instance
          .collection('livestock')
          .where('owner_uid', isEqualTo: _currentUid)
          .get();
      return snapshot.docs
          .map((doc) => Livestock.fromMap({...doc.data(), 'id': doc.id}))
          .where((animal) => !animal.isDeleted)
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    final db = await database;
    final rows = await db.query(
      tableLivestock,
      where: 'is_deleted = ?',
      whereArgs: [0],
      orderBy: 'updated_at DESC',
    );
    return rows.map(Livestock.fromMap).toList();
  }

  Future<Livestock?> getLivestockById(String id) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      final doc = await FirebaseFirestore.instance
          .collection('livestock')
          .doc(id)
          .get();
      final data = doc.data();
      if (data == null) return null;
      if (data['owner_uid'] != _currentUid) return null;
      
      final animal = Livestock.fromMap({...data, 'id': doc.id});
      if (animal.isDeleted) return null;
      return animal;
    }
    final db = await database;
    final rows = await db.query(
      tableLivestock,
      where: 'id = ? AND is_deleted = 0',
      whereArgs: [id],
    );
    if (rows.isEmpty) return null;
    return Livestock.fromMap(rows.first);
  }

  Future<List<Livestock>> getPendingSync() async {
    if (kIsWeb) return const [];
    final db = await database;
    final rows = await db.query(
      tableLivestock,
      where: 'status_sync = ?',
      whereArgs: ['pending'],
      orderBy: 'updated_at ASC',
    );
    return rows.map(Livestock.fromMap).toList();
  }

  Future<void> updateLivestock(Livestock livestock) async {
    final pens = await getAllPens();
    if (pens.isEmpty || !pens.any((pen) => pen.name == livestock.pen)) {
      throw StateError('Pilih kandang yang masih terdaftar.');
    }

    if (kIsWeb) {
      await _ensureFirebaseUser();
      await FirebaseFirestore.instance
          .collection('livestock')
          .doc(livestock.id)
          .set({
            ...livestock
                .copyWith(statusSync: SyncStatus.synced, updatedAt: DateTime.now())
                .toMap(),
            'owner_uid': _currentUid,
          });
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.update(
      tableLivestock,
      livestock
          .copyWith(
            statusSync: SyncStatus.pending,
            updatedAt: DateTime.now(),
          )
          .toMap(),
      where: 'id = ?',
      whereArgs: [livestock.id],
    );
    await _markCloudChanged(tableLivestock, livestock.id);
    _notifyChanged();
  }

  Future<void> markAsSynced(String id) async {
    if (kIsWeb) return;
    final db = await database;
    await db.update(
      tableLivestock,
      {'status_sync': 'synced'},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> softDeleteLivestock(String id) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      final doc = await FirebaseFirestore.instance.collection('livestock').doc(id).get();
      if (doc.exists && doc.data()?['owner_uid'] == _currentUid) {
        await FirebaseFirestore.instance.collection('livestock').doc(id).update({
          'is_deleted': 1,
          'updated_at': DateTime.now().toIso8601String(),
        });
      }
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.update(
      tableLivestock,
      {
        'is_deleted': 1,
        'status_sync': 'pending',
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    await _markCloudChanged(tableLivestock, id, deleted: true);
    _notifyChanged();
  }

  // ─── HEALTH RECORDS ────────────────────────────────────────────────────────

  Future<List<HealthRecord>> getHealthRecords(String livestockId) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      final snapshot = await FirebaseFirestore.instance
          .collection('health_records')
          .where('owner_uid', isEqualTo: _currentUid)
          .where('livestock_id', isEqualTo: livestockId)
          .get();
      return snapshot.docs
          .map((doc) => HealthRecord.fromMap({...doc.data(), 'id': doc.id}))
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));
    }
    final db = await database;
    final rows = await db.query(
      tableHealth,
      where: 'livestock_id = ?',
      whereArgs: [livestockId],
      orderBy: 'date DESC',
    );
    return rows.map(HealthRecord.fromMap).toList();
  }

  Future<void> insertHealthRecord(HealthRecord record) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      await FirebaseFirestore.instance.collection('health_records').doc(record.id).set({
        ...record.toMap(),
        'owner_uid': _currentUid,
      });
      await FirebaseFirestore.instance.collection('livestock').doc(record.livestockId).update({
        'health_status': record.condition,
        'updated_at': DateTime.now().toIso8601String(),
      });
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.insert(tableHealth, record.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await db.update(
      tableLivestock,
      {
        'health_status': record.condition,
        'updated_at': DateTime.now().toIso8601String(),
        'status_sync': 'pending',
      },
      where: 'id = ?',
      whereArgs: [record.livestockId],
    );
    await _markCloudChanged(tableHealth, record.id);
    await _markCloudChanged(tableLivestock, record.livestockId);
    _notifyChanged();
  }

  Future<void> deleteHealthRecord(String id) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      await FirebaseFirestore.instance.collection('health_records').doc(id).delete();
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.delete(tableHealth, where: 'id = ?', whereArgs: [id]);
    await _markCloudChanged(tableHealth, id, deleted: true);
    _notifyChanged();
  }

  // ─── GROWTH RECORDS ────────────────────────────────────────────────────────

  Future<List<GrowthRecord>> getGrowthRecords(String livestockId) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      final snapshot = await FirebaseFirestore.instance
          .collection('growth_records')
          .where('owner_uid', isEqualTo: _currentUid)
          .where('livestock_id', isEqualTo: livestockId)
          .get();
      return snapshot.docs
          .map((doc) => GrowthRecord.fromMap({...doc.data(), 'id': doc.id}))
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));
    }
    final db = await database;
    final rows = await db.query(
      tableGrowth,
      where: 'livestock_id = ?',
      whereArgs: [livestockId],
      orderBy: 'date DESC',
    );
    return rows.map(GrowthRecord.fromMap).toList();
  }

  Future<void> insertGrowthRecord(GrowthRecord record) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      await FirebaseFirestore.instance.collection('growth_records').doc(record.id).set({
        ...record.toMap(),
        'owner_uid': _currentUid,
      });
      await FirebaseFirestore.instance.collection('livestock').doc(record.livestockId).update({
        'weight': record.weight,
        'updated_at': DateTime.now().toIso8601String(),
      });
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.insert(tableGrowth, record.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await db.update(
      tableLivestock,
      {
        'weight': record.weight,
        'updated_at': DateTime.now().toIso8601String(),
        'status_sync': 'pending',
      },
      where: 'id = ?',
      whereArgs: [record.livestockId],
    );
    await _markCloudChanged(tableGrowth, record.id);
    await _markCloudChanged(tableLivestock, record.livestockId);
    _notifyChanged();
  }

  // ─── PENS CRUD ─────────────────────────────────────────────────────────────

  Future<List<Pen>> getAllPens() async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      final snapshot = await FirebaseFirestore.instance
          .collection('pens')
          .where('owner_uid', isEqualTo: _currentUid)
          .get();
      return snapshot.docs
          .map((doc) => Pen.fromMap({...doc.data(), 'id': doc.id}))
          .toList();
    }
    final db = await database;
    final rows = await db.query(tablePens, orderBy: 'name ASC');
    return rows.map(Pen.fromMap).toList();
  }

  Future<void> insertPen(Pen pen) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      await FirebaseFirestore.instance.collection('pens').doc(pen.id).set({
        ...pen.toMap(),
        'owner_uid': _currentUid,
      });
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.insert(tablePens, pen.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await _markCloudChanged(tablePens, pen.id);
    _notifyChanged();
  }

  Future<void> updatePen(Pen pen) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      await FirebaseFirestore.instance.collection('pens').doc(pen.id).set({
        ...pen.toMap(),
        'owner_uid': _currentUid,
      });
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.update(tablePens, pen.toMap(), where: 'id = ?', whereArgs: [pen.id]);
    await _markCloudChanged(tablePens, pen.id);
    _notifyChanged();
  }

  Future<void> deletePen(String id) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      final doc = await FirebaseFirestore.instance.collection('pens').doc(id).get();
      if (doc.exists && doc.data()?['owner_uid'] == _currentUid) {
        await FirebaseFirestore.instance.collection('pens').doc(id).delete();
      }
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.delete(tablePens, where: 'id = ?', whereArgs: [id]);
    await _markCloudChanged(tablePens, id, deleted: true);
    _notifyChanged();
  }

  Future<int> getLivestockCountInPen(String penName) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      final snapshot = await FirebaseFirestore.instance
          .collection('livestock')
          .where('owner_uid', isEqualTo: _currentUid)
          .where('pen', isEqualTo: penName)
          .where('is_deleted', isEqualTo: 0)
          .get();
      return snapshot.docs.length;
    }
    final db = await database;
    final count = Sqflite.firstIntValue(
      await db.rawQuery(
        'SELECT COUNT(*) FROM $tableLivestock WHERE pen = ? AND is_deleted = 0',
        [penName],
      ),
    );
    return count ?? 0;
  }

  // ─── BREEDING RECORDS ──────────────────────────────────────────────────────

  Future<List<BreedingRecord>> getAllBreedingRecords() async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      final snapshot = await FirebaseFirestore.instance
          .collection('breeding_records')
          .where('owner_uid', isEqualTo: _currentUid)
          .get();
      return snapshot.docs
          .map((doc) => BreedingRecord.fromMap({...doc.data(), 'id': doc.id}))
          .toList()
        ..sort((a, b) => b.matingDate.compareTo(a.matingDate));
    }
    final db = await database;
    final rows = await db.query(tableBreeding, orderBy: 'mating_date DESC');
    return rows.map(BreedingRecord.fromMap).toList();
  }

  Future<void> insertBreedingRecord(BreedingRecord record) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      await FirebaseFirestore.instance.collection('breeding_records').doc(record.id).set({
        ...record.toMap(),
        'owner_uid': _currentUid,
      });
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.insert(tableBreeding, record.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await _markCloudChanged(tableBreeding, record.id);
    _notifyChanged();
  }

  Future<void> updateBreedingRecord(BreedingRecord record) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      await FirebaseFirestore.instance.collection('breeding_records').doc(record.id).set({
        ...record.toMap(),
        'owner_uid': _currentUid,
      });
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.update(tableBreeding, record.toMap(), where: 'id = ?', whereArgs: [record.id]);
    await _markCloudChanged(tableBreeding, record.id);
    _notifyChanged();
  }

  Future<void> deleteBreedingRecord(String id) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      final doc = await FirebaseFirestore.instance.collection('breeding_records').doc(id).get();
      if (doc.exists && doc.data()?['owner_uid'] == _currentUid) {
        await FirebaseFirestore.instance.collection('breeding_records').doc(id).delete();
      }
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.delete(tableBreeding, where: 'id = ?', whereArgs: [id]);
    await _markCloudChanged(tableBreeding, id, deleted: true);
    _notifyChanged();
  }

  // ─── USER MANAGEMENT ───────────────────────────────────────────────────────

  Future<List<UserAccount>> getAllUsers() async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .where('owner_uid', isEqualTo: _currentUid)
          .get();
      return snapshot.docs
          .map((doc) => UserAccount.fromMap({...doc.data(), 'id': doc.id}))
          .toList();
    }
    final db = await database;
    final rows = await db.query(tableUsers, orderBy: 'role ASC, name ASC');
    return rows.map(UserAccount.fromMap).toList();
  }

  Future<void> insertUser(UserAccount user) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      await FirebaseFirestore.instance.collection('users').doc(user.id).set({
        ...user.toMap(),
        'owner_uid': _currentUid,
      });
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.insert(tableUsers, user.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    await _markCloudChanged(tableUsers, user.id);
    _notifyChanged();
  }

  Future<void> updateUser(UserAccount user) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      await FirebaseFirestore.instance.collection('users').doc(user.id).set({
        ...user.toMap(),
        'owner_uid': _currentUid,
      });
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.update(tableUsers, user.toMap(), where: 'id = ?', whereArgs: [user.id]);
    await _markCloudChanged(tableUsers, user.id);
    _notifyChanged();
  }

  Future<void> deleteUser(String id) async {
    if (kIsWeb) {
      await _ensureFirebaseUser();
      final doc = await FirebaseFirestore.instance.collection('users').doc(id).get();
      if (doc.exists && doc.data()?['owner_uid'] == _currentUid) {
        await FirebaseFirestore.instance.collection('users').doc(id).delete();
      }
      _notifyChanged();
      return;
    }
    final db = await database;
    await db.delete(tableUsers, where: 'id = ?', whereArgs: [id]);
    await _markCloudChanged(tableUsers, id, deleted: true);
    _notifyChanged();
  }

  // ─── INBREEDING & USIA KAWIN (FITUR BARU) ────────────────────────────────

  Future<Set<String>> _getAncestors(String animalId, int depth) async {
    if (depth <= 0 || animalId.isEmpty) return {};

    final animal = await getLivestockById(animalId);
    if (animal == null) return {};

    final ancestors = <String>{};
    if (animal.sireId != null && animal.sireId!.isNotEmpty) {
      ancestors.add(animal.sireId!);
      ancestors.addAll(await _getAncestors(animal.sireId!, depth - 1));
    }
    if (animal.damId != null && animal.damId!.isNotEmpty) {
      ancestors.add(animal.damId!);
      ancestors.addAll(await _getAncestors(animal.damId!, depth - 1));
    }
    return ancestors;
  }

  Future<bool> isInbreeding(String sireId, String damId) async {
    if (sireId == damId) return true;
    final sireAncestors = await _getAncestors(sireId, 3);
    final damAncestors = await _getAncestors(damId, 3);

    if (damAncestors.contains(sireId) || sireAncestors.contains(damId)) return true;

    final sharedAncestors = sireAncestors.intersection(damAncestors);
    return sharedAncestors.isNotEmpty;
  }

  bool isMatureEnough(Livestock animal) {
    final ageInDays = DateTime.now().difference(animal.birthDate).inDays;
    if (animal.sex == 'Jantan') {
      return ageInDays >= 300; 
    } else {
      return ageInDays >= 240; 
    }
  }

  Future<List<Livestock>> getReadyToBreedLivestock() async {
    final allLivestock = await getAllLivestock();
    final breedingRecords = await getAllBreedingRecords();

    final pregnantDamIds = breedingRecords
        .where((b) => b.status == 'Bunting' || b.status == 'Kawin')
        .map((b) => b.damId)
        .toSet();

    return allLivestock.where((animal) {
      if (animal.sex != 'Betina') return false;
      if (!isMatureEnough(animal)) return false;
      if (pregnantDamIds.contains(animal.id)) return false;
      return true;
    }).toList();
  }

  // ─── CLOUD SNAPSHOT (Drive - Mobile Only) ──────────────────────────────────

  static const List<String> _cloudTables = [
    tableLivestock, tableHealth, tableGrowth, tablePens, tableBreeding, tableUsers,
  ];

  Future<void> _markCloudChanged(String table, String id, {bool deleted = false}) async {
    if (kIsWeb) return;
    final db = await database;
    await db.insert(
        _tableCloudState,
        {
          'table_name': table,
          'row_id': id,
          'modified_at': DateTime.now().toUtc().toIso8601String(),
          'is_deleted': deleted ? 1 : 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, dynamic>> exportCloudSnapshot() async {
    if (kIsWeb) return {'schemaVersion': 1, 'tables': {}, 'recordState': []};
    final db = await database;
    final tables = <String, List<Map<String, Object?>>>{};
    for (final table in _cloudTables) {
      tables[table] = await db.query(table);
    }
    return {
      'schemaVersion': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'tables': tables,
      'recordState': await db.query(_tableCloudState),
    };
  }

  Future<void> mergeCloudSnapshot(Map<String, dynamic> snapshot) async {
    if (kIsWeb) return;
    final tables = snapshot['tables'];
    final states = snapshot['recordState'];
    if (snapshot['schemaVersion'] != 1 || tables is! Map || states is! List) {
      throw const FormatException('Format cloud SEMIS tidak dikenal.');
    }
    final db = await database;
    await db.transaction((txn) async {
      for (final rawState in states) {
        if (rawState is! Map) continue;
        final table = rawState['table_name'] as String?;
        final id = rawState['row_id'] as String?;
        final remoteTime = rawState['modified_at'] as String?;
        if (table == null || id == null || remoteTime == null || !_cloudTables.contains(table)) continue;
        
        final localStates = await txn.query(_tableCloudState, where: 'table_name = ? AND row_id = ?', whereArgs: [table, id], limit: 1);
        final localTime = localStates.isEmpty ? null : localStates.first['modified_at'] as String?;
        
        if (localTime != null && !DateTime.parse(remoteTime).isAfter(DateTime.parse(localTime))) {
          continue;
        }
        if ((rawState['is_deleted'] as num? ?? 0) != 0) {
          await txn.delete(table, where: 'id = ?', whereArgs: [id]);
        } else {
          final rows = tables[table];
          if (rows is List) {
            final match = rows.whereType<Map>().where((row) => row['id'] == id).firstOrNull;
            if (match != null) {
              final row = Map<String, Object?>.from(match);
              if (table == tableLivestock) row['status_sync'] = 'synced';
              await txn.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);
            }
          }
        }
        await txn.insert(_tableCloudState, Map<String, Object?>.from(rawState), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final table in _cloudTables) {
        final rows = tables[table];
        if (rows is! List) continue;
        for (final rawRow in rows.whereType<Map>()) {
          final row = Map<String, Object?>.from(rawRow);
          final id = row['id'];
          if (id == null) continue;
          final state = await txn.query(_tableCloudState, where: 'table_name = ? AND row_id = ?', whereArgs: [table, id], limit: 1);
          if (state.isEmpty) {
            await txn.insert(table, row, conflictAlgorithm: ConflictAlgorithm.ignore);
          }
        }
      }
    });
  }

  Future<void> close() async {
    final db = _db;
    if (db != null) await db.close();
    _db = null;
  }
}