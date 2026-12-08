import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:semis_flutter/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('App smoke test - render error screen saat Firebase gagal',
      (WidgetTester tester) async {
    // Atur ukuran layar agar widget dirender dengan benar
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // firebaseReady: false → aplikasi akan merender _FirebaseErrorScreen.
    // Karena firebaseReady == false, _SemisAppState TIDAK akan memasang 
    // listener ke AuthService, sehingga tidak akan crash di test environment.
    await tester.pumpWidget(
      const SemisApp(
        firebaseReady: false,
      ),
    );
    
    // Biarkan frame dirender
    await tester.pump();

    // Verifikasi UI error muncul
    expect(find.text('Firebase Gagal Diinisialisasi'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
  });
}