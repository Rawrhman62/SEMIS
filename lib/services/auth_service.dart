import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../models/auth_user.dart';

class AuthService {
  AuthService._internal();

  static final AuthService instance = AuthService._internal();

  static const List<String> driveScopes = [
    'https://www.googleapis.com/auth/drive.file',
    'https://www.googleapis.com/auth/drive.appdata',
  ];

  static const String _storageKeySession = 'semis_user_session';
  static const String _storageKeyToken = 'semis_access_token';
  static const String _storageKeyDriveGranted = 'semis_drive_granted';

  // ─── LAZY FIREBASE AUTH ──────────────────────────────────────────────────
  FirebaseAuth? _firebaseAuthCache;
  FirebaseAuth get _firebaseAuth {
    _firebaseAuthCache ??= FirebaseAuth.instance;
    return _firebaseAuthCache!;
  }

  bool get isFirebaseAvailable {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  // ─── SECURE STORAGE (WEB PERSISTENCE FIX) ────────────────────────────────
  // Tambahkan WebOptions agar menggunakan localStorage. Tanpa ini,
  // flutter_secure_storage di web hanya menyimpan di memori (hilang saat refresh).
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    webOptions: WebOptions(
      dbName: 'SemisSecureStorage',
      publicKey: 'SemisPublicKey',
    ),
  );

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  final ValueNotifier<bool> isOnlineNotifier = ValueNotifier<bool>(true);
  final ValueNotifier<AuthUser?> currentUserNotifier = ValueNotifier<AuthUser?>(null);

  bool _isInitialized = false;
  bool _googleInitialized = false;
  bool _skipNetworkProbe = false;

  // ─── TEST HOOKS ────────────────────────────────────────────────────────────
  @visibleForTesting
  void enableTestMode() {
    _skipNetworkProbe = true;
    _isInitialized = false;
    _googleInitialized = false;
  }

  @visibleForTesting
  void resetForTesting() {
    _isInitialized = false;
    _googleInitialized = false;
    _firebaseAuthCache = null;
    currentUserNotifier.value = null;
  }

  // ─── INITIALIZE ────────────────────────────────────────────────────────────
  Future<void> initialize() async {
    if (_isInitialized) return;

    if (_skipNetworkProbe) {
      isOnlineNotifier.value = true;
    } else {
      isOnlineNotifier.value = await checkInternetConnection(quick: true);
    }

    try {
      _connectivitySubscription =
          _connectivity.onConnectivityChanged.listen((results) async {
        final connected = results.any((r) => r != ConnectivityResult.none);
        if (!connected) {
          isOnlineNotifier.value = false;
        } else {
          isOnlineNotifier.value =
              _skipNetworkProbe ? true : await checkInternetConnection();
        }
      });
    } catch (e) {
      debugPrint('[AuthService] Connectivity listener: $e');
    }

    // ─── LOAD SESSION DARI STORAGE LOKAL DULU ─────────────────────────────
    // Ini yang membuat login tersimpan walau aplikasi di-refresh.
    final savedSession = await getSavedSession();
    if (savedSession != null) {
      currentUserNotifier.value = savedSession;
    }

    if (!isFirebaseAvailable) {
      debugPrint('[AuthService] Firebase belum siap — mode offline.');
      _isInitialized = true;
      return;
    }

    try {
      final firebaseUser = _firebaseAuth.currentUser;

      if (firebaseUser != null) {
        // Sinkronkan data sesi dengan Firebase Auth (jika ada)
        final saved = await getSavedSession();
        if (saved != null && saved.id == firebaseUser.uid) {
          final user = _fromFirebaseUser(
            firebaseUser,
            accessToken: saved.accessToken,
            hasDriveScope: saved.hasDriveScope,
          );
          currentUserNotifier.value = user;
          await saveSession(user);
        } else {
          final user = _fromFirebaseUser(firebaseUser);
          currentUserNotifier.value = user;
          await saveSession(user);
        }
      }
    } catch (e) {
      debugPrint('[AuthService] Firebase session sync error: $e');
    }

    if (!kIsWeb) {
      try {
        await GoogleSignIn.instance.initialize();
        _googleInitialized = true;
      } catch (e) {
        debugPrint('[AuthService] Google initialization: $e');
      }
    }

    _isInitialized = true;
  }

  Future<bool> checkInternetConnection({bool quick = false}) async {
    if (_skipNetworkProbe) return true;

    try {
      final results = await _connectivity.checkConnectivity();
      if (results.isEmpty || results.every((r) => r == ConnectivityResult.none)) {
        return false;
      }
    } catch (e) {
      debugPrint('[AuthService] Connectivity check: $e');
    }

    if (quick || kIsWeb) return true;

    try {
      final result = await InternetAddress.lookup('google.com')
          .timeout(const Duration(seconds: 3));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  AuthUser _fromFirebaseUser(
    User firebaseUser, {
    String? accessToken,
    bool hasDriveScope = false,
  }) {
    return AuthUser(
      id: firebaseUser.uid,
      name: firebaseUser.displayName?.trim().isNotEmpty == true
          ? firebaseUser.displayName!
          : (firebaseUser.email?.split('@').first ?? 'Peternak'),
      email: firebaseUser.email ?? '',
      photoUrl: firebaseUser.photoURL,
      accessToken: accessToken,
      idToken: null,
      loggedInAt: DateTime.now(),
      isOffline: false,
      hasDriveScope: hasDriveScope,
    );
  }

  // ─── SESSION PERSISTENCE ───────────────────────────────────────────────────
  Future<AuthUser?> getSavedSession() async {
    try {
      final raw = await _secureStorage.read(key: _storageKeySession);
      if (raw == null || raw.isEmpty) return null;

      final user = AuthUser.fromJson(raw);
      if (user.id.isEmpty) {
        await clearSession();
        return null;
      }

      final age = DateTime.now().difference(user.loggedInAt);
      if (age.isNegative || age.inDays > 60) {
        await clearSession();
        return null;
      }

      return user;
    } catch (e) {
      debugPrint('[AuthService] Read session: $e');
      return null;
    }
  }

  Future<void> saveSession(AuthUser user) async {
    try {
      await _secureStorage.write(
        key: _storageKeySession,
        value: user.toJson(),
      );

      if (user.accessToken != null) {
        await _secureStorage.write(
          key: _storageKeyToken,
          value: user.accessToken!,
        );
      } else {
        await _secureStorage.delete(key: _storageKeyToken);
      }

      await _secureStorage.write(
        key: _storageKeyDriveGranted,
        value: user.hasDriveScope ? 'true' : 'false',
      );
    } catch (e) {
      debugPrint('[AuthService] Save session: $e');
    }
  }

  Future<void> clearSession() async {
    try {
      await _secureStorage.delete(key: _storageKeySession);
      await _secureStorage.delete(key: _storageKeyToken);
      await _secureStorage.delete(key: _storageKeyDriveGranted);
    } catch (e) {
      debugPrint('[AuthService] Clear session: $e');
    }
    currentUserNotifier.value = null;
  }

  // ─── EMAIL AUTH ────────────────────────────────────────────────────────────
  Future<AuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (!isFirebaseAvailable) {
      return const AuthResult(
        status: AuthStatus.error,
        message: 'Firebase belum siap. Restart aplikasi.',
      );
    }

    try {
      final credential = await _firebaseAuth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final firebaseUser = credential.user;
      if (firebaseUser == null) {
        return const AuthResult(
          status: AuthStatus.error,
          message: 'Firebase tidak mengembalikan data pengguna.',
        );
      }

      final previous = await getSavedSession();
      final keepToken = previous != null && previous.id == firebaseUser.uid;

      final user = _fromFirebaseUser(
        firebaseUser,
        accessToken: keepToken ? previous.accessToken : null,
        hasDriveScope: keepToken ? previous.hasDriveScope : false,
      );
      await saveSession(user);
      currentUserNotifier.value = user;

      return AuthResult(
        status: AuthStatus.success,
        message: 'Login berhasil. Selamat datang, ${user.name}.',
        user: user,
      );
    } on FirebaseAuthException catch (e) {
      return AuthResult(
        status: AuthStatus.error,
        message: _firebaseErrorMessage(e),
      );
    } catch (e) {
      debugPrint('[AuthService] Email login: $e');
      return const AuthResult(
        status: AuthStatus.error,
        message: 'Terjadi kesalahan saat login. Coba lagi.',
      );
    }
  }

  Future<AuthResult> registerWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    if (!isFirebaseAvailable) {
      return const AuthResult(
        status: AuthStatus.error,
        message: 'Firebase belum siap. Restart aplikasi.',
      );
    }

    try {
      final credential = await _firebaseAuth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final firebaseUser = credential.user;
      if (firebaseUser == null) {
        return const AuthResult(
          status: AuthStatus.error,
          message: 'Pendaftaran gagal membuat akun pengguna.',
        );
      }

      await firebaseUser.updateDisplayName(name.trim());
      await firebaseUser.reload();

      final updatedUser = _firebaseAuth.currentUser;
      if (updatedUser == null) {
        return const AuthResult(
          status: AuthStatus.error,
          message: 'Akun dibuat, tetapi sesi belum dapat dimuat.',
        );
      }

      final user = _fromFirebaseUser(updatedUser);
      await saveSession(user);
      currentUserNotifier.value = user;

      return AuthResult(
        status: AuthStatus.success,
        message: 'Pendaftaran berhasil. Selamat datang, ${user.name}.',
        user: user,
      );
    } on FirebaseAuthException catch (e) {
      return AuthResult(
        status: AuthStatus.error,
        message: _firebaseErrorMessage(e),
      );
    } catch (e) {
      debugPrint('[AuthService] Email registration: $e');
      return const AuthResult(
        status: AuthStatus.error,
        message: 'Terjadi kesalahan saat mendaftar. Coba lagi.',
      );
    }
  }

  // ─── GOOGLE AUTH ───────────────────────────────────────────────────────────
  Future<AuthResult> signInWithGoogle() async {
    if (!isFirebaseAvailable) {
      return const AuthResult(
        status: AuthStatus.error,
        message: 'Firebase belum siap. Restart aplikasi.',
      );
    }

    try {
      final online = _skipNetworkProbe ? true : await checkInternetConnection();
      isOnlineNotifier.value = online;

      if (!online) return signInOffline();

      UserCredential credential;
      String? driveAccessToken;
      bool driveGranted = false;

      if (kIsWeb) {
        final provider = GoogleAuthProvider()
          ..addScope('email')
          ..addScope('https://www.googleapis.com/auth/drive.file')
          ..addScope('https://www.googleapis.com/auth/drive.appdata');

        final userCred = await _firebaseAuth.signInWithPopup(provider);
        credential = userCred;

        final oauthCred = userCred.credential;
        if (oauthCred is OAuthCredential) {
          driveAccessToken = oauthCred.accessToken;
          driveGranted = driveAccessToken != null && driveAccessToken!.isNotEmpty;
        }
      } else {
        if (!_googleInitialized) {
          await GoogleSignIn.instance.initialize();
          _googleInitialized = true;
        }

        if (!GoogleSignIn.instance.supportsAuthenticate()) {
          return const AuthResult(
            status: AuthStatus.error,
            message: 'Google Sign-In tidak didukung pada platform ini.',
          );
        }

        final account = await GoogleSignIn.instance.authenticate();
        final googleAuthentication = account.authentication;

        if (googleAuthentication.idToken == null) {
          return const AuthResult(
            status: AuthStatus.error,
            message: 'Google tidak memberikan ID token.',
          );
        }

        final googleCredential = GoogleAuthProvider.credential(
          idToken: googleAuthentication.idToken,
        );

        credential = await _firebaseAuth.signInWithCredential(googleCredential);

        try {
          final authorization =
              await account.authorizationClient.authorizeScopes(driveScopes);
          driveAccessToken = authorization.accessToken;
          driveGranted = driveAccessToken.isNotEmpty;
        } catch (e) {
          debugPrint('[AuthService] Izin Google Drive belum diberikan: $e');
        }
      }

      final firebaseUser = credential.user;
      if (firebaseUser == null) {
        return const AuthResult(
          status: AuthStatus.error,
          message: 'Firebase tidak mengembalikan data pengguna.',
        );
      }

      final user = _fromFirebaseUser(
        firebaseUser,
        accessToken: driveAccessToken,
        hasDriveScope: driveGranted,
      );

      await saveSession(user);
      currentUserNotifier.value = user;

      return AuthResult(
        status: AuthStatus.success,
        message: driveGranted
            ? 'Login Google berhasil dan izin Google Drive tersedia.'
            : 'Login Google berhasil.',
        user: user,
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return const AuthResult(
          status: AuthStatus.cancelled,
          message: 'Login Google dibatalkan.',
        );
      }
      debugPrint('[AuthService] Google Sign-In: $e');
      return AuthResult(
        status: AuthStatus.error,
        message: 'Login Google gagal: ${e.description ?? e.code.name}',
      );
    } on FirebaseAuthException catch (e) {
      return AuthResult(
        status: AuthStatus.error,
        message: _firebaseErrorMessage(e),
      );
    } catch (e) {
      debugPrint('[AuthService] Google login error: $e');
      return const AuthResult(
        status: AuthStatus.error,
        message: 'Login Google gagal. Periksa konfigurasi Firebase.',
      );
    }
  }

  // ─── OFFLINE AUTH ──────────────────────────────────────────────────────────
  Future<AuthResult> signInOffline() async {
    final cached = await getSavedSession();

    if (cached == null) {
      return const AuthResult(
        status: AuthStatus.offlineNoSession,
        message: 'Belum ada sesi login tersimpan.',
      );
    }

    final user = cached.copyWith(isOffline: true);
    currentUserNotifier.value = user;

    return AuthResult(
      status: AuthStatus.offlineSuccess,
      message: 'Berhasil masuk dalam mode offline.',
      user: user,
    );
  }

  // ─── SIGN OUT ──────────────────────────────────────────────────────────────
  Future<void> signOut() async {
    if (isFirebaseAvailable) {
      try {
        await _firebaseAuth.signOut();
      } catch (e) {
        debugPrint('[AuthService] Firebase sign out: $e');
      }
    }

    if (!kIsWeb && _googleInitialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (e) {
        debugPrint('[AuthService] Google sign out: $e');
      }
    }

    await clearSession();
  }

  String _firebaseErrorMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'Format email tidak valid.';
      case 'user-not-found':
      case 'invalid-credential':
        return 'Email atau password salah.';
      case 'wrong-password':
        return 'Password yang dimasukkan salah.';
      case 'email-already-in-use':
        return 'Email sudah terdaftar. Silakan login.';
      case 'weak-password':
        return 'Password terlalu lemah. Gunakan minimal 6 karakter.';
      case 'user-disabled':
        return 'Akun ini telah dinonaktifkan.';
      case 'network-request-failed':
        return 'Koneksi internet bermasalah.';
      case 'too-many-requests':
        return 'Terlalu banyak percobaan. Coba lagi nanti.';
      case 'operation-not-allowed':
        return 'Metode login belum diaktifkan di Firebase Console.';
      case 'popup-closed-by-user':
        return 'Jendela login Google ditutup sebelum selesai.';
      case 'popup-blocked':
        return 'Popup login diblokir browser. Izinkan popup untuk situs ini.';
      case 'unauthorized-domain':
        return 'Domain ini belum diizinkan di Firebase Console.';
      case 'account-exists-with-different-credential':
        return 'Email ini sudah terdaftar dengan metode login lain.';
      default:
        return e.message ?? 'Autentikasi gagal (${e.code}).';
    }
  }

  void dispose() {
    _connectivitySubscription?.cancel();
    isOnlineNotifier.dispose();
    currentUserNotifier.dispose();
  }
}