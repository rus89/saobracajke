// ABOUTME: Exercises About support actions when optional package metadata fails.
// ABOUTME: Checks mail composition, copyable fallback, and handled platform errors.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/presentation/ui/screens/about_screen.dart';

void main() {
  testWidgets(
    'composes feedback without metadata and falls back on launch failure',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const packageChannel = MethodChannel(
        'dev.fluttercommunity.plus/package_info',
      );
      const launchChannel = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        packageChannel,
        (_) async => throw PlatformException(code: 'unavailable'),
      );
      var canOpenMail = true;
      Uri? launched;
      messenger.setMockMethodCallHandler(launchChannel, (call) async {
        launched = Uri.parse((call.arguments as Map)['url'] as String);
        return canOpenMail;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(packageChannel, null);
        messenger.setMockMethodCallHandler(launchChannel, null);
      });
      await tester.pumpWidget(const MaterialApp(home: AboutScreen()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Pošalji povratnu informaciju'));
      await tester.pumpAndSettle();
      expect(launched?.scheme, 'mailto');
      expect(launched?.path, 'serbiaopendataapps@gmail.com');
      expect(
        launched?.queryParameters['subject'],
        'Saobracajke — povratna informacija',
      );
      expect(launched?.queryParameters['body'] ?? '', isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      canOpenMail = false;
      await tester.tap(find.text('Pošalji povratnu informaciju'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.text('serbiaopendataapps@gmail.com'),
        ),
        findsOneWidget,
      );
      expect(find.text('Kopiraj'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
