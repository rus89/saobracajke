// ABOUTME: Checks persistent introduction choices and screen-specific guidance.
// ABOUTME: Exercises the launch gate, replay, tip dismissal, and reset without database plugins.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/core/di/repository_providers.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/presentation/logic/onboarding_provider.dart';
import 'package:saobracajke/presentation/ui/screens/onboarding_screen.dart';
import 'package:saobracajke/presentation/ui/widgets/screen_guidance.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Roboto gives phone-width checks the same text metrics as Android.
    final fontLoader = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      final font = File.fromUri(
        Uri.file(
          Platform.resolvedExecutable,
        ).resolve('../../material_fonts/Roboto-$weight.ttf'),
      );
      fontLoader.addFont(font.readAsBytes().then(ByteData.sublistView));
    }
    await fontLoader.load();
  });
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({'selected_year': 2024});
    prefs = await SharedPreferences.getInstance();
  });

  Widget subject(Widget child) => ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: MaterialApp(theme: AppTheme.dark, home: child),
  );

  testWidgets('default 320dp phone keeps the footer on one row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(subject(const OnboardingScreen()));
    expect(tester.takeException(), isNull);
    expect(
      tester.getCenter(find.text('Preskoči')).dy,
      tester.getCenter(find.bySemanticsLabel('Korak 1 od 4')).dy,
    );
    expect(
      tester.getCenter(find.text('Dalje')).dy,
      tester.getCenter(find.bySemanticsLabel('Korak 1 od 4')).dy,
    );
    semantics.dispose();
  });

  testWidgets('intro uses centered cards and the shared footer controls', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(subject(const OnboardingScreen()));
    expect(find.byType(AppBar), findsNothing);
    final icon = find.byIcon(Icons.directions_car_outlined);
    final title = find.text('Dobrodošli');
    expect(tester.widget<Icon>(icon).size, 80);
    expect(tester.widget<Icon>(icon).color, AppTheme.primary);
    expect(tester.getTopLeft(title).dy - tester.getBottomLeft(icon).dy, 32);
    expect(tester.widget<Text>(title).style?.fontWeight, FontWeight.bold);
    expect(tester.widget<Text>(title).style?.fontSize, 28);
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor ??
          Theme.of(tester.element(title)).scaffoldBackgroundColor,
      AppTheme.scaffoldBg,
    );
    final button = find.byType(FilledButton);
    expect(
      tester
          .widget<Material>(
            find.descendant(of: button, matching: find.byType(Material)),
          )
          .shape,
      isA<StadiumBorder>(),
    );
    expect(
      DefaultTextStyle.of(tester.element(find.text('Dalje'))).style.fontSize,
      14,
    );
    final progress = find.bySemanticsLabel('Korak 1 od 4');
    expect(progress, findsOneWidget);
    expect(find.text('Korak 1 od 4'), findsNothing);
    expect(
      tester.getCenter(find.text('Preskoči')).dy,
      tester.getCenter(progress).dy,
    );
    expect(
      tester.getCenter(find.text('Dalje')).dy,
      tester.getCenter(progress).dy,
    );
    expect(
      tester.getCenter(progress).dx,
      greaterThan(tester.getCenter(find.text('Preskoči')).dx),
    );
    expect(
      tester.getCenter(progress).dx,
      lessThan(tester.getCenter(find.text('Dalje')).dx),
    );

    await tester.tap(find.text('Dalje'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Korak 2 od 4'), findsOneWidget);
    expect(find.text('Nazad'), findsNothing);
    await tester.drag(find.byType(PageView), const Offset(700, 0));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Korak 1 od 4'), findsOneWidget);
    expect(find.text('Dobrodošli'), findsOneWidget);
    semantics.dispose();
  });

  for (final skip in [true, false]) {
    testWidgets('${skip ? 'skip' : 'finish'} persists across launch gates', (
      tester,
    ) async {
      Widget gate() => subject(
        const OnboardingGate(child: Scaffold(body: Text('Application'))),
      );
      await tester.pumpWidget(gate());
      expect(find.text('Dobrodošli'), findsOneWidget);
      if (!skip) {
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.text('Dalje'));
          await tester.pumpAndSettle();
        }
      }
      await tester.tap(find.text(skip ? 'Preskoči' : 'Počni'));
      await tester.pumpAndSettle();
      expect(find.text('Application'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(gate());
      expect(find.text('Application'), findsOneWidget);
    });
  }

  testWidgets(
    'dismissal survives remount; info stays available; reset preserves filters',
    (tester) async {
      Widget guidance() => subject(
        const Scaffold(body: ScreenGuidance(topic: GuidanceTopic.overview)),
      );
      await tester.pumpWidget(guidance());
      expect(find.text('Godina i policijska uprava'), findsOneWidget);
      await tester.tap(find.byTooltip('Sakrij savet'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(guidance());
      expect(find.text('Godina i policijska uprava'), findsNothing);
      await tester.pumpWidget(
        subject(
          const Scaffold(body: GuidanceButton(topic: GuidanceTopic.overview)),
        ),
      );
      await tester.tap(find.byTooltip('Pomoć za pregled'));
      await tester.pumpAndSettle();
      expect(find.textContaining('prethodne godine'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(GuidanceButton)),
      );
      await container.read(onboardingProvider.notifier).resetTips();
      expect(prefs.getInt('selected_year'), 2024);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(guidance());
      expect(find.text('Godina i policijska uprava'), findsOneWidget);
    },
  );

  for (final topic in GuidanceTopic.values) {
    testWidgets(
      '${topic.name} help remains closable on a short enlarged viewport',
      (tester) async {
        tester.view.physicalSize = const Size(320, 230);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(body: GuidanceButton(topic: topic)),
          ),
        );
        await tester.tap(find.byTooltip(topic.helpLabel));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Zatvori').hitTestable(), findsOneWidget);
        await tester.tap(find.text('Zatvori'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
      },
    );
  }

  test('rapid dismissals preserve both topics', () async {
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(container.dispose);
    final notifier = container.read(onboardingProvider.notifier);
    await Future.wait([notifier.dismiss('overview'), notifier.dismiss('map')]);
    expect(
      container.read(onboardingProvider).dismissed,
      containsAll(['overview', 'map']),
    );
    expect(
      prefs.getStringList('dismissed_guidance'),
      containsAll(['overview', 'map']),
    );
  });

  for (final height in [568.0, 230.0]) {
    testWidgets('introduction fits narrow $height viewport and enlarged text', (
      tester,
    ) async {
      tester.view.physicalSize = Size(320, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        subject(
          MediaQuery(
            data: MediaQueryData(
              size: Size(320, height),
              textScaler: const TextScaler.linear(2),
            ),
            child: OnboardingScreen(onComplete: () {}),
          ),
        ),
      );
      for (var page = 0; page < 4; page++) {
        expect(tester.takeException(), isNull);
        expect(find.text('Preskoči').hitTestable(), findsOneWidget);
        expect(
          find.text(page == 3 ? 'Počni' : 'Dalje').hitTestable(),
          findsOneWidget,
        );
        if (page < 3) {
          await tester.tap(find.text('Dalje'));
          await tester.pumpAndSettle();
        }
      }
    });
  }
}
