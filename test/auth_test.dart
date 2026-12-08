import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:semis_flutter/models/auth_user.dart';
import 'package:semis_flutter/screens/login_screen.dart';
import 'package:semis_flutter/services/auth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // Mock connectivity_plus (check channel)
    const connectivityChannel =
        MethodChannel('dev.fluttercommunity.plus/connectivity');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(connectivityChannel, (call) async {
      if (call.method == 'check') {
        return <int>[ConnectivityResult.wifi.index];
      }
      return null;
    });

    // Mock connectivity status stream channel
    const connectivityStatusChannel =
        MethodChannel('dev.fluttercommunity.plus/connectivity_status');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(connectivityStatusChannel, (call) async {
      return null;
    });

    // JANGAN panggil Firebase.initializeApp — tidak akan berhasil di test VM
    // (channel native tidak tersedia). AuthService dirancang untuk tetap
    // berfungsi tanpa Firebase (mode offline-only).

    // Aktifkan test mode (skip network probe).
    AuthService.instance.enableTestMode();
  });

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    AuthService.instance.resetForTesting();
  });

  tearDown(() async {
    await AuthService.instance.clearSession();
  });

  // ─────────────────────────────────────────────────────────────────────────
  group('US-01: AuthUser Model Tests', () {
    test('AuthUser serialization and deserialization works correctly', () {
      final user = AuthUser(
        id: 'user-123',
        name: 'Pak Budi Peternak',
        email: 'budi@gmail.com',
        photoUrl: 'https://example.com/photo.jpg',
        accessToken: 'access-token-xyz',
        idToken: 'id-token-xyz',
        loggedInAt: DateTime(2026, 10, 20, 10, 0),
        isOffline: false,
        hasDriveScope: true,
      );

      final jsonStr = user.toJson();
      final fromJson = AuthUser.fromJson(jsonStr);

      expect(fromJson.id, 'user-123');
      expect(fromJson.name, 'Pak Budi Peternak');
      expect(fromJson.email, 'budi@gmail.com');
      expect(fromJson.photoUrl, 'https://example.com/photo.jpg');
      expect(fromJson.accessToken, 'access-token-xyz');
      expect(fromJson.idToken, 'id-token-xyz');
      expect(fromJson.hasDriveScope, true);
      expect(fromJson.isOffline, false);
    });

    test('AuthUser copyWith preserves and updates values correctly', () {
      final user = AuthUser(
        id: 'user-1',
        name: 'Peternak',
        email: 'peternak@gmail.com',
        loggedInAt: DateTime.now(),
        isOffline: false,
        hasDriveScope: true,
      );

      final offlineUser = user.copyWith(isOffline: true);

      expect(offlineUser.isOffline, true);
      expect(offlineUser.email, 'peternak@gmail.com');
      expect(offlineUser.hasDriveScope, true);
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  group('US-01: AuthService Logic Tests', () {
    test('AC 2: Offline Authentication without session returns offlineNoSession',
        () async {
      await AuthService.instance.clearSession();

      final result = await AuthService.instance.signInOffline();

      expect(result.status, AuthStatus.offlineNoSession);
      expect(result.isSuccess, false);
      expect(result.user, isNull);
    });

    test('AC 2: Offline Authentication with valid session succeeds', () async {
      final user = AuthUser(
        id: 'user-offline-1',
        name: 'Pak Ahmad',
        email: 'ahmad@peternakan.id',
        loggedInAt: DateTime.now(),
        isOffline: false,
        hasDriveScope: true,
      );

      await AuthService.instance.saveSession(user);

      final result = await AuthService.instance.signInOffline();

      expect(result.status, AuthStatus.offlineSuccess);
      expect(result.isSuccess, true);
      expect(result.user?.isOffline, true);
      expect(result.user?.name, 'Pak Ahmad');
      expect(result.user?.email, 'ahmad@peternakan.id');
    });

    test('AC: AuthUser session can be cleared', () async {
      final user = AuthUser(
        id: 'user-clear-1',
        name: 'Pak Budi',
        email: 'budi@gmail.com',
        loggedInAt: DateTime.now(),
      );

      await AuthService.instance.saveSession(user);
      await AuthService.instance.clearSession();

      final savedUser = await AuthService.instance.getSavedSession();

      expect(savedUser, isNull);
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  group('US-01: LoginScreen Widget Tests', () {
    testWidgets('Login screen displays SEMIS branding and login options',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(home: LoginScreen(onLogin: () {})),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('SEMIS'), findsOneWidget);
      expect(
        find.text('Sistem Informasi Silsilah & Pemuliaan Domba'),
        findsOneWidget,
      );
      expect(find.text('Masuk dengan Google'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Masuk'), findsOneWidget);
      expect(find.byType(OutlinedButton), findsWidgets);
    });

    testWidgets('Login screen can switch to registration mode',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(home: LoginScreen(onLogin: () {})),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.text('Belum punya akun? Daftar sekarang'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Buat Akun SEMIS'), findsOneWidget);
      expect(find.text('Nama lengkap'), findsOneWidget);

      // Cari tombol daftar secara fleksibel (hindari masalah kapitalisasi).
      final daftarButtons = find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            (widget.data?.toLowerCase().contains('daftar') ?? false),
      );
      expect(daftarButtons, findsWidgets);
    });
  });
}