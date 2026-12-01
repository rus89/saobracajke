// ABOUTME: Checks that support information remains accessible after bootstrap failure.
// ABOUTME: Exercises the real splash error path and returning from About.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:saobracajke/main.dart';

void main() {
  testWidgets('opens About and returns to retry when database setup fails', (
    tester,
  ) async {
    PackageInfo.setMockInitialValues(
      appName: 'saobracajke',
      packageName: 'com.serbiaOpenData.saobracajke',
      version: '1.3.0',
      buildNumber: '7',
      buildSignature: '',
    );
    const channel = MethodChannel('com.tekartik.sqflite');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => throw PlatformException(code: 'unavailable'),
        );
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Greška pri pripremi baze podataka'), findsOneWidget);
    await tester.tap(find.text('O aplikaciji'));
    await tester.pumpAndSettle();
    expect(find.text('Saobracajke'), findsOneWidget);
    expect(find.text('Serbia Open Data'), findsOneWidget);
    expect(find.text('Sve aplikacije'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Pokušaj ponovo'), findsOneWidget);
  });
}
