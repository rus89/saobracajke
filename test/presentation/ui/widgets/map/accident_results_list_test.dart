// ABOUTME: Exercises offline accident results, pagination, and Serbian accessibility.
// ABOUTME: Verifies loading failures, filter races, and readable accident details.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/core/di/repository_providers.dart';
import 'package:saobracajke/domain/models/accident_model.dart';
import 'package:saobracajke/domain/repositories/traffic_repository.dart';
import 'package:saobracajke/presentation/ui/widgets/map/accident_results_list.dart';

const _filters = (
  year: 2025,
  department: null,
  station: null,
  month: null,
  severity: null,
);

AccidentModel _accident(int i) => AccidentModel(
  id: 'duplicate',
  department: 'PU Beograd',
  station: 'PS Vračar $i',
  type: 'Sa povredjenim',
  date: DateTime(2025, 5, 17, 9, 5),
  lat: 0,
  lng: 0,
  participants: 'Automobil',
);

class _Repo implements TrafficRepository {
  int total = 21;
  bool fail = false;
  final offsets = <int>[];
  Completer<List<AccidentModel>>? pending;

  @override
  Future<int> getAccidentResultCount(AccidentFilters filters) async => total;

  @override
  Future<List<AccidentModel>> getAccidentResults(
    AccidentFilters filters, {
    required int offset,
    required int limit,
  }) async {
    offsets.add(offset);
    if (fail) throw StateError('database error');
    if (pending != null && filters.year == 2025) return pending!.future;
    return List.generate(
      (total - offset).clamp(0, limit),
      (i) => _accident(offset + i),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(
  _Repo repo, {
  AccidentFilters filters = _filters,
  double scale = 1,
}) => ProviderScope(
  overrides: [repositoryProvider.overrideWithValue(repo)],
  child: MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Scaffold(body: AccidentResultsList(filters: filters)),
    ),
  ),
);

void main() {
  testWidgets(
    'pages all records including duplicate IDs and opens Serbian details',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final repo = _Repo();
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();
      expect(find.text('Ukupno nezgoda: 21'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Sa povređenim.*PS Vračar 0')),
        findsOneWidget,
      );
      final rowSemantics = tester.getSemantics(
        find.bySemanticsLabel(RegExp('Sa povređenim.*PS Vračar 0')),
      );
      expect(rowSemantics.getSemanticsData().hint, 'Otvori detalje nezgode');
      expect(rowSemantics.getSemanticsData().locale, const Locale('sr', 'RS'));
      await tester.tap(find.text('Sa povređenim').first);
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp('Detalji nezgode.*')),
        findsOneWidget,
      );
      expect(find.text('UČESNICI'), findsOneWidget);
      Navigator.of(tester.element(find.text('UČESNICI'))).pop();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Učitaj još'), 500);
      await tester.tap(find.text('Učitaj još'));
      await tester.pumpAndSettle();
      expect(repo.offsets, [0, 20]);
      await tester.scrollUntilVisible(find.textContaining('PS Vračar 20'), 500);
      expect(find.textContaining('PS Vračar 20'), findsOneWidget);
      expect(find.text('Učitaj još'), findsNothing);
      semantics.dispose();
    },
  );

  testWidgets('formats result totals, dates and times in Serbian', (
    tester,
  ) async {
    final repo = _Repo()..total = 1234;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    expect(find.text('Ukupno nezgoda: 1.234'), findsOneWidget);
    expect(find.text('17.5.2025. u 09:05'), findsWidgets);
  });

  testWidgets('retries errors and shows empty results', (tester) async {
    final repo = _Repo()..fail = true;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    expect(find.text('Nezgode nije moguće učitati.'), findsOneWidget);
    repo
      ..fail = false
      ..total = 0;
    await tester.tap(find.text('Pokušaj ponovo'));
    await tester.pumpAndSettle();
    expect(find.text('Nema nezgoda za izabrane filtere.'), findsOneWidget);
  });

  testWidgets(
    'keeps loaded records when another page fails and retries that page',
    (tester) async {
      final repo = _Repo();
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Učitaj još'), 500);
      repo.fail = true;
      await tester.tap(find.text('Učitaj još'));
      await tester.pumpAndSettle();
      expect(find.text('Nezgode nije moguće učitati.'), findsOneWidget);
      repo.fail = false;
      await tester.tap(find.text('Pokušaj ponovo'));
      await tester.pumpAndSettle();
      expect(repo.offsets, [0, 20, 20]);
      await tester.scrollUntilVisible(find.textContaining('PS Vračar 20'), 200);
      expect(find.textContaining('PS Vračar 20'), findsOneWidget);
    },
  );

  testWidgets('ignores stale responses when filters change', (tester) async {
    final repo = _Repo()
      ..pending = Completer<List<AccidentModel>>()
      ..total = 1;
    await tester.pumpWidget(_app(repo));
    await tester.pump();
    expect(find.text('Učitavanje nezgoda…'), findsOneWidget);
    await tester.pumpWidget(
      _app(
        repo,
        filters: (
          year: 2024,
          department: null,
          station: null,
          month: null,
          severity: null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    repo.pending!.complete([_accident(99)]);
    await tester.pumpAndSettle();
    expect(find.textContaining('PS Vračar 99'), findsNothing);
    expect(find.textContaining('PS Vračar 0'), findsOneWidget);
  });

  testWidgets('supports narrow screens and large text in rows and details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _Repo()..total = 1;
    await tester.pumpWidget(_app(repo, scale: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sa povređenim'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.drag(
      find.byType(SingleChildScrollView).last,
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();
    expect(find.text('Automobil'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
