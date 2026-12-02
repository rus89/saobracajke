// ABOUTME: Reaches About through the real navigation and verifies government disclosure.
// ABOUTME: Pins the official source and exercises its external launch action.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saobracajke/core/di/repository_providers.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/domain/models/accident_map_cluster.dart';
import 'package:saobracajke/domain/models/accident_model.dart';
import 'package:saobracajke/domain/models/dataset_info.dart';
import 'package:saobracajke/domain/repositories/traffic_repository.dart';
import 'package:saobracajke/presentation/ui/main_scaffold.dart';
import 'package:shared_preferences/shared_preferences.dart';

late SharedPreferences _prefs;

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  group('MainScaffold', () {
    Widget buildSubject() {
      return ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(_SlowRepo()),
          sharedPreferencesProvider.overrideWithValue(_prefs),
        ],
        child: MaterialApp(theme: AppTheme.dark, home: const MainScaffold()),
      );
    }

    testWidgets(
      'About navigation shows bundled disclosure and opens official source',
      (tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const expectedDisclaimer =
            'Ova aplikacija ne predstavlja nijedan državni organ.';
        const expectedUrl =
            'https://data.gov.rs/sr/datasets/podatsi-o-saobratshajnim-nezgodama-po-politsijskim-upravama-i-opshtinama/';
        const expectedLabel =
            'Ministarstvo unutrašnjih poslova (MUP) — saobraćajne nezgode po policijskim upravama i opštinama';
        final calls = <MethodCall>[];
        const channel = MethodChannel('plugins.flutter.io/url_launcher');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return true;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        await tester.pumpWidget(buildSubject());
        await tester.pump();
        await tester.tap(find.text('O aplikaciji'));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        final disclaimer = find.textContaining(expectedDisclaimer);
        expect(disclaimer.hitTestable(), findsOneWidget);
        expect(tester.getBottomLeft(disclaimer).dy, lessThan(700));
        final label = find.textContaining(expectedLabel);
        await tester.ensureVisible(label);
        expect(label, findsOneWidget);
        await tester.ensureVisible(find.text('Otvori izvor'));
        await tester.tap(find.text('Otvori izvor'));
        await tester.pump(const Duration(milliseconds: 400));
        expect(
          calls.any(
            (call) =>
                (call.arguments as Map<dynamic, dynamic>)['url'] == expectedUrl,
          ),
          isTrue,
        );
      },
    );
  });
}

/// Repo that never completes — keeps the notifier in loading state.
class _SlowRepo implements TrafficRepository {
  @override
  Future<List<String>> getAccidentStations(
    int year, {
    String? department,
  }) async => [];

  @override
  Future<int> getAccidentResultCount(AccidentFilters filters) async => 0;

  @override
  Future<List<AccidentModel>> getAccidentResults(
    AccidentFilters filters, {
    required int offset,
    required int limit,
  }) async => [];

  @override
  Future<List<AccidentMapCluster>> getAccidentMapClusters(
    int year, {
    String? department,
    String? station,
    int? month,
    String? severity,
    required double cellSize,
    AccidentMapBounds? bounds,
  }) => throw UnimplementedError();

  @override
  Future<List<AccidentModel>> getAccidentMapPins(
    int year, {
    String? department,
    String? station,
    int? month,
    String? severity,
    required AccidentMapBounds bounds,
  }) => throw UnimplementedError();

  @override
  Future<DatasetInfo?> getDatasetInfo() async => null;

  @override
  Future<List<String>> getDepartments() => Completer<List<String>>().future;

  @override
  Future<List<int>> getAvailableYears() => Completer<List<int>>().future;

  @override
  Future<int> getTotalAccidentsForYear(int year, {String? department}) =>
      Completer<int>().future;

  @override
  Future<Map<String, int>> getAccidentTypeCountsForYear(
    int year, {
    String? department,
  }) => Completer<Map<String, int>>().future;

  @override
  Future<Map<String, int>> getTopCitiesForYear(
    int year, {
    String? department,
  }) => Completer<Map<String, int>>().future;

  @override
  Future<Map<String, int>> getAccidentsBySeasonForYear(
    int year, {
    String? department,
  }) => Completer<Map<String, int>>().future;

  @override
  Future<Map<String, int>> getAccidentsByTimeOfDayForYear(
    int year, {
    String? department,
  }) => Completer<Map<String, int>>().future;

  @override
  Future<Map<String, int>> getAccidentsByWeekendForYear(
    int year, {
    String? department,
  }) => Completer<Map<String, int>>().future;

  @override
  Future<Map<int, int>> getAccidentsByMonthForYear(
    int year, {
    String? department,
  }) => Completer<Map<int, int>>().future;

  @override
  Future<Map<String, Map<int, int>>> getAccidentTypesByMonthForYear(
    int year, {
    String? department,
  }) => Completer<Map<String, Map<int, int>>>().future;

  @override
  Future<Map<String, int>> getAccidentsByStationForDepartment(
    int year,
    String department,
  ) => Completer<Map<String, int>>().future;

  @override
  Future<List<AccidentModel>> getAccidents({
    DateTime? startDate,
    DateTime? endDate,
    String? department,
    String? station,
    String? keyword,
  }) => Completer<List<AccidentModel>>().future;
}
