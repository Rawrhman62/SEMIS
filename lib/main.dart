import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell.dart';
import 'services/auth_service.dart';
import 'services/database_helper.dart';
import 'services/sync_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  var firebaseReady = false;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    firebaseReady = true;
    debugPrint('[Firebase] Inisialisasi berhasil.');
  } catch (error, stackTrace) {
    debugPrint('[Firebase] Inisialisasi gagal: $error\n$stackTrace');
  }

  if (!kIsWeb) {
    try {
      await DatabaseHelper.instance.database;
      debugPrint('[DB] SQLite lokal siap.');
    } catch (error, stackTrace) {
      debugPrint('[DB] Gagal membuka SQLite: $error\n$stackTrace');
    }
  }

  // Inisialisasi AuthService (memuat sesi tersimpan)
  if (firebaseReady) {
    try {
      await AuthService.instance.initialize();
      debugPrint('[Auth] AuthService siap.');
    } catch (error, stackTrace) {
      debugPrint('[Auth] Gagal inisialisasi: $error\n$stackTrace');
    }
  }

  try {
    SyncService.instance.initialize();
    debugPrint('[Sync] SyncService siap.');
  } catch (error, stackTrace) {
    debugPrint('[Sync] Gagal inisialisasi: $error\n$stackTrace');
  }

  runApp(SemisApp(firebaseReady: firebaseReady));
}

class SemisApp extends StatefulWidget {
  final bool firebaseReady;

  const SemisApp({
    super.key,
    required this.firebaseReady,
  });

  @override
  State<SemisApp> createState() => _SemisAppState();
}

class _SemisAppState extends State<SemisApp> {
  bool _listenerAttached = false;

  @override
  void initState() {
    super.initState();
    // Pasang listener global untuk memantau status login user
    if (widget.firebaseReady) {
      try {
        AuthService.instance.currentUserNotifier.addListener(_onUserChanged);
        _listenerAttached = true;
      } catch (e) {
        debugPrint('[SemisApp] Gagal pasang listener: $e');
      }
    }
  }

  void _onUserChanged() {
    // Jika user berubah (login/logout), paksa rebuild aplikasi
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    if (_listenerAttached) {
      try {
        AuthService.instance.currentUserNotifier.removeListener(_onUserChanged);
      } catch (_) {}
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const forest = Color(0xFF0B5A47);
    const mint = Color(0xFF38A3A5);
    const blue = Color(0xFF2563EB);
    const darkText = Color(0xFF1A2E26);
    const background = Color(0xFFF3F7F5);

    // Pantau status login dari AuthService secara real-time
    final user = AuthService.instance.currentUserNotifier.value;
    final isLoggedIn = user != null;

    return MaterialApp(
      title: 'SEMIS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Roboto',
        colorScheme: ColorScheme.fromSeed(
          seedColor: forest,
          primary: forest,
          secondary: mint,
          surface: Colors.white,
          error: const Color(0xFFDC2626),
        ),
        scaffoldBackgroundColor: background,
        appBarTheme: const AppBarTheme(
          backgroundColor: forest,
          foregroundColor: Colors.white,
          elevation: 0,
          titleTextStyle: TextStyle(
            fontFamily: 'Roboto',
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        textTheme: const TextTheme(
          headlineSmall: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: darkText,
          ),
          titleLarge: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: darkText,
          ),
          bodyLarge: TextStyle(fontSize: 16, color: darkText),
          bodyMedium: TextStyle(fontSize: 14, color: darkText),
          labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF3F7F5),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: forest,
            foregroundColor: Colors.white,
            minimumSize: const Size.fromHeight(48),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: blue,
          foregroundColor: Colors.white,
        ),
      ),
      home: !widget.firebaseReady
          ? const _FirebaseErrorScreen()
          : (isLoggedIn
              ? const MainShell()
              : LoginScreen(
                  onLogin: () {
                    // Hanya untuk memicu rebuild, listener di atas juga akan jalan
                    if (mounted) setState(() {});
                  },
                )),
    );
  }
}

class _FirebaseErrorScreen extends StatelessWidget {
  const _FirebaseErrorScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 64,
                  color: Color(0xFFB91C1C),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Firebase Gagal Diinisialisasi',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Aplikasi tidak dapat terhubung ke cloud. '
                  'Periksa file firebase_options.dart dan '
                  'koneksi internet, lalu restart aplikasi.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}