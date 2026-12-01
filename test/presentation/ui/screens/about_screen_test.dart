// ABOUTME: Widget tests for the About screen content and layout.
// ABOUTME: Verifies all required text sections render correctly.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/domain/models/dataset_info.dart';
import 'package:saobracajke/presentation/ui/screens/about_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Declared before the mocked-PackageInfo group so PackageInfo.fromPlatform
  // hasn't been populated yet — feedback should remain available during loading.
  group('AboutScreen cold start', () {
    testWidgets(
      'feedback tile falls back to a copyable email when no mail app opens',
      (WidgetTester tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1200, 2400);

        await tester.pumpWidget(const MaterialApp(home: AboutScreen()));
        // Deliberately skip pumpAndSettle so _loadVersion has not yet resolved
        // and _packageInfo is still null — the cold-start race the fix targets.

        const channel = MethodChannel('plugins.flutter.io/url_launcher');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (_) async => false);
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        final feedbackTile = find.text('Pošalji povratnu informaciju');
        await tester.tap(feedbackTile);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.text('serbiaopendataapps@gmail.com'),
          ),
          findsOneWidget,
        );
      },
    );
  });

  group('AboutScreen', () {
    setUp(() {
      PackageInfo.setMockInitialValues(
        appName: 'saobracajke',
        packageName: 'com.serbiaOpenData.saobracajke',
        version: '1.1.1',
        buildNumber: '4',
        buildSignature: '',
        installerStore: null,
      );
    });

    Widget buildSubject() {
      return const MaterialApp(home: AboutScreen());
    }

    testWidgets('centers the app logo and identity above information cards', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.dark, home: const AboutScreen()),
      );
      await tester.pumpAndSettle();
      final logo = find.byType(Image);
      expect(logo, findsOneWidget);
      expect(
        tester.widget<Image>(logo).image,
        isA<AssetImage>().having(
          (image) => image.assetName,
          'asset',
          'assets/icon/icon.png',
        ),
      );
      expect(tester.getSize(logo), const Size(80, 80));
      for (final label in [
        'Saobracajke',
        'Serbia Open Data',
        'Saobraćajne nezgode u Srbiji',
        'Verzija 1.1.1+4',
      ]) {
        expect(
          tester.getCenter(find.text(label)).dx,
          closeTo(tester.getCenter(logo).dx, 1),
        );
      }
      expect(find.text('Napomena o nezavisnosti'), findsOneWidget);
      expect(find.byIcon(Icons.info_outline), findsOneWidget);
      expect(find.byIcon(Icons.gavel), findsOneWidget);
      expect(tester.widget<Icon>(find.byIcon(Icons.gavel)).size, 28);
    });

    testWidgets('identity uses a full-width subtle emerald surface gradient', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.dark, home: const AboutScreen()),
      );
      await tester.pumpAndSettle();
      final hero = find.ancestor(
        of: find.text('Saobracajke'),
        matching: find.byWidgetPredicate((widget) {
          if (widget is! Container) return false;
          return widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).gradient != null;
        }),
      );
      expect(hero, findsOneWidget);
      final container = tester.widget<Container>(hero);
      final decoration = container.decoration! as BoxDecoration;
      final gradient = decoration.gradient! as LinearGradient;
      expect(container.padding, const EdgeInsets.all(16));
      expect(decoration.borderRadius, BorderRadius.circular(12));
      expect(gradient.begin, Alignment.topLeft);
      expect(gradient.end, Alignment.bottomRight);
      expect(gradient.colors, [
        Color.alphaBlend(
          AppTheme.primary.withValues(alpha: 0.12),
          AppTheme.surface,
        ),
        AppTheme.surface,
      ]);
      expect(tester.getRect(hero).left, 16);
      expect(
        tester.getSize(hero).width,
        MediaQuery.sizeOf(tester.element(hero)).width - 32,
      );
    });

    for (final width in [320.0, 1024.0]) {
      testWidgets(
        'keeps About content readable at width $width and double text',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 900);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.dark,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(2)),
                child: child!,
              ),
              home: AboutScreen(onReplayGuide: () {}),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final about = find.text('O aplikaciji').first;
          final independence = find.text('Napomena o nezavisnosti');
          if (width >= 1024) {
            expect(
              tester.getTopLeft(about).dy,
              tester.getTopLeft(independence).dy,
            );
            expect(
              tester.getTopLeft(about).dx,
              lessThan(tester.getTopLeft(independence).dx),
            );
          } else {
            expect(
              tester.getTopLeft(about).dy,
              lessThan(tester.getTopLeft(independence).dy),
            );
          }
          await tester.ensureVisible(find.text('Ponovi uvod'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('orders common cards before the guide replay', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: AboutScreen(onReplayGuide: () {})),
      );
      await tester.pumpAndSettle();
      final labels = [
        'O aplikaciji',
        'Napomena o nezavisnosti',
        'Izvor podataka',
        'Sve aplikacije',
        'Oceni aplikaciju',
        'Pošalji povratnu informaciju',
        'Politika privatnosti',
        'Ponovi uvod',
      ];
      final positions = labels
          .map((label) => tester.getTopLeft(find.text(label).first).dy)
          .toList();
      for (var i = 1; i < positions.length; i++) {
        expect(positions[i], greaterThan(positions[i - 1]));
      }
    });

    testWidgets('replay is the final full-width action card below privacy', (
      tester,
    ) async {
      var replayed = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: AboutScreen(onReplayGuide: () => replayed = true),
        ),
      );
      await tester.pumpAndSettle();
      final replay = find.text('Ponovi uvod');
      await tester.ensureVisible(replay);
      await tester.pumpAndSettle();
      final replayCard = find
          .ancestor(of: replay, matching: find.byType(InkWell))
          .first;
      final privacyCard = find
          .ancestor(
            of: find.text('Politika privatnosti'),
            matching: find.byType(InkWell),
          )
          .first;
      expect(find.text('Kratak vodič kroz aplikaciju'), findsOneWidget);
      expect(
        find.descendant(of: replayCard, matching: find.byIcon(Icons.replay)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: replayCard,
          matching: find.byIcon(Icons.chevron_right),
        ),
        findsOneWidget,
      );
      final replayRect = tester.getRect(replayCard);
      final privacyRect = tester.getRect(privacyCard);
      expect(replayRect.left, privacyRect.left);
      expect(replayRect.width, privacyRect.width);
      expect(replayRect.top - privacyRect.bottom, 12);
      final content =
          tester
                  .widget<SingleChildScrollView>(
                    find.byType(SingleChildScrollView),
                  )
                  .child!
              as Column;
      expect(tester.getRect(find.byWidget(content.children.last)), replayRect);
      await tester.tapAt(replayRect.bottomRight - const Offset(8, 8));
      await tester.pump();
      expect(replayed, isTrue);
    });

    testWidgets('portfolio exposes an actionable screen reader button', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Sve aplikacije'));
      await tester.pumpAndSettle();
      final node = tester.getSemantics(
        find.bySemanticsLabel(
          'Otvori sve aplikacije izdavača Serbia Open Data',
        ),
      );
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      semantics.dispose();
    });

    testWidgets('displays app name', (WidgetTester tester) async {
      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      expect(find.text('Saobracajke'), findsOneWidget);
    });

    testWidgets('shows the shared brand and portfolio action', (tester) async {
      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();
      expect(find.text('Serbia Open Data'), findsOneWidget);
      expect(find.text('Sve aplikacije'), findsOneWidget);
    });

    testWidgets(
      'portfolio action uses the copyable fallback when launch fails',
      (tester) async {
        const channel = MethodChannel('plugins.flutter.io/url_launcher');
        String? openedUrl;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              openedUrl = (call.arguments as Map)['url'] as String?;
              return false;
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null),
        );
        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sve aplikacije'));
        await tester.tap(find.text('Sve aplikacije'));
        await tester.pumpAndSettle();
        expect(openedUrl, 'https://rus89.github.io/serbia-open-data-website/');
        expect(find.text(portfolioUrl), findsOneWidget);
        expect(find.text('Kopiraj'), findsOneWidget);
      },
    );

    testWidgets('displays app version', (WidgetTester tester) async {
      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      expect(find.text('Verzija 1.1.1+4'), findsOneWidget);
    });

    testWidgets('displays data source information with clickable link', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      expect(
        find.textContaining('otvorenih podataka Republike Srbije'),
        findsOneWidget,
      );
      expect(find.text('Otvori izvor'), findsOneWidget);
    });

    testWidgets('displays disclaimer with educational purpose', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      expect(find.textContaining('obrazovne svrhe'), findsOneWidget);
      expect(
        find.textContaining('nije povezana ni sa jednim državnim organom'),
        findsOneWidget,
      );
      expect(find.textContaining('nisu za zvaničnu upotrebu'), findsOneWidget);
    });

    testWidgets('displays app bar title', (WidgetTester tester) async {
      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('O aplikaciji'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('renders all three action tiles on non-web', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildSubject());
      await tester.pumpAndSettle();

      expect(find.text('Oceni aplikaciju'), findsOneWidget);
      expect(find.text('Pošalji povratnu informaciju'), findsOneWidget);
      expect(find.text('Politika privatnosti'), findsOneWidget);
    });

    testWidgets(
      'rate action tile exposes Semantics button with expected label',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();

        final semanticsFinder = find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.button == true &&
              widget.properties.label ==
                  'Oceni aplikaciju u Google Play prodavnici',
        );
        expect(semanticsFinder, findsOneWidget);
      },
    );

    testWidgets(
      'feedback action tile exposes Semantics button with expected label',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();

        final semanticsFinder = find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.button == true &&
              widget.properties.label == 'Pošalji povratnu informaciju autoru',
        );
        expect(semanticsFinder, findsOneWidget);
      },
    );

    testWidgets(
      'privacy policy action tile exposes Semantics button with expected label',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildSubject());
        await tester.pumpAndSettle();

        final semanticsFinder = find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.button == true &&
              widget.properties.label ==
                  'Otvori politiku privatnosti u pretraživaču',
        );
        expect(semanticsFinder, findsOneWidget);
      },
    );
  });

  group('buildCopyableSnackBar', () {
    test('builds SnackBar with Kopiraj action and 8 second duration', () {
      const target = 'https://example.com/path';
      final snackBar = buildCopyableSnackBar(target);

      expect(snackBar.duration, const Duration(seconds: 8));
      expect(snackBar.action, isNotNull);
      expect(snackBar.action!.label, 'Kopiraj');
      expect(snackBar.content, isA<Text>());
      expect((snackBar.content as Text).data, target);
    });
  });

  group('shouldShowRateTile', () {
    test('returns false when running on web', () {
      expect(shouldShowRateTile(isWeb: true), isFalse);
    });

    test('returns true when not running on web', () {
      expect(shouldShowRateTile(isWeb: false), isTrue);
    });
  });

  group('playStoreUrl', () {
    test('points at Google Play with the app package id', () {
      final uri = Uri.parse(playStoreUrl);

      expect(uri.host, 'play.google.com');
      expect(uri.queryParameters['id'], 'com.serbiaOpenData.saobracajke');
    });
  });

  group('privacyPolicyUrl', () {
    test('points directly to the canonical privacy policy over HTTPS', () {
      expect(
        privacyPolicyUrl,
        'https://rus89.github.io/serbia-open-data-website/privacy.html',
      );
    });
  });

  group('buildFeedbackUri', () {
    test(
      'builds mailto URI with recipient, subject, and version-stamped body',
      () {
        final info = PackageInfo(
          appName: 'saobracajke',
          packageName: 'com.serbiaOpenData.saobracajke',
          version: '1.1.1',
          buildNumber: '4',
          buildSignature: '',
          installerStore: null,
        );

        final uri = buildFeedbackUri(info);

        expect(uri.scheme, 'mailto');
        expect(uri.path, 'serbiaopendataapps@gmail.com');
        expect(
          uri.queryParameters['subject'],
          'Saobracajke — povratna informacija',
        );
        expect(
          uri.queryParameters['body'],
          startsWith('Verzija aplikacije: v1.1.1+4'),
        );
      },
    );

    test('encodes spaces as %20 (mailto RFC 6068), not + (form-style)', () {
      final info = PackageInfo(
        appName: 'saobracajke',
        packageName: 'com.serbiaOpenData.saobracajke',
        version: '1.1.1',
        buildNumber: '4',
        buildSignature: '',
        installerStore: null,
      );

      final raw = buildFeedbackUri(info).toString();

      expect(raw, contains('Saobracajke%20'));
      expect(raw, isNot(contains('Saobracajke+')));
    });
  });

  group('isExternalHttpUrl', () {
    test('accepts https URLs', () {
      expect(isExternalHttpUrl('https://example.com'), isTrue);
      expect(isExternalHttpUrl(privacyPolicyUrl), isTrue);
    });

    test('accepts http URLs', () {
      expect(isExternalHttpUrl('http://example.com'), isTrue);
    });

    test('rejects non-http schemes', () {
      expect(isExternalHttpUrl('javascript:alert(1)'), isFalse);
      expect(isExternalHttpUrl('file:///etc/passwd'), isFalse);
      expect(isExternalHttpUrl('mailto:user@example.com'), isFalse);
      expect(
        isExternalHttpUrl('intent://scan/#Intent;scheme=zxing;end'),
        isFalse,
      );
      expect(
        isExternalHttpUrl('data:text/html,<script>alert(1)</script>'),
        isFalse,
      );
    });

    test('rejects empty and malformed input', () {
      expect(isExternalHttpUrl(''), isFalse);
      expect(isExternalHttpUrl('   '), isFalse);
      expect(isExternalHttpUrl('not-a-url'), isFalse);
    });
  });

  group('dataset coverage', () {
    testWidgets('shows dataset coverage when dataset info is provided', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AboutScreen(
            datasetInfo: DatasetInfo(
              version: '2026-11',
              firstDate: DateTime(2015, 1, 1),
              latestDate: DateTime(2026, 10, 31),
              rowCount: 378795,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.textContaining('Podaci od 2015. do 31.10.2026.'),
        findsOneWidget,
      );
    });

    testWidgets('omits dataset coverage when no dataset info is provided', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: AboutScreen()));
      await tester.pump();

      expect(find.textContaining('Podaci od'), findsNothing);
    });
  });
}
