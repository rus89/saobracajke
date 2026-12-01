# Saobraćajke

Explore traffic accident records across Serbia in a Serbian-language Android app. Saobraćajke helps residents and anyone interested in road safety compare local patterns through charts and a map.

[Get the app on Google Play](https://play.google.com/store/apps/details?id=com.serbiaOpenData.saobracajke)

**Which months had the most recorded accidents in the Belgrade police department in 2025?** Select the year and department on the dashboard, then read the monthly chart.

## Explore the data

- Filter the dashboard by year and police department, and compare with the previous year.
- View monthly trends, accident severity, police-station rankings, seasons, time of day, and weekdays versus weekends.
- Explore clustered map markers and open a record for its date, location, participants, and available official description.

## Source and coverage

The app bundles traffic accident open data published by Serbia's Ministry of the Interior (MUP) on [data.gov.rs](https://data.gov.rs/sr/datasets/podatsi-o-saobratshajnim-nezgodama-po-politsijskim-upravama-i-opshtinama/). The database in this checkout was built on **30 November 2026** and covers **1 January 2015 to 31 October 2026**, with **378,795 records**. The Google Play release may contain an earlier bundle. Check the app's About screen for its coverage.

Records are stored locally in a read-only SQLite database. New data arrives through app updates rather than a live feed. Map tiles use OpenStreetMap and require a connection.

Keep these limits in mind when interpreting the charts and map.

- 2015 and 2026 have partial coverage. The dashboard defaults to the last complete year and compares a partial latest year with the same period of the previous year.
- Some accident IDs appear in multiple source rows. Totals count records, and severity counts describe accidents involving injuries or deaths, not numbers of people injured or killed.
- Missing or imprecise source coordinates limit what the map can show. Clusters summarize records at wider zoom levels, with individual pins available when zoomed in.

The [data refresh guide](docs/data-update.md) documents the source manifest, coordinate repairs, verification checks, and refresh procedure.

## Run from source

Use **Flutter 3.41.3**, the version pinned in [CI](.github/workflows/flutter.yml), with an Android device or emulator. The Dart SDK constraint is defined in [pubspec.yaml](pubspec.yaml).

```sh
git clone https://github.com/rus89/saobracajke.git
cd saobracajke
flutter pub get
flutter run
```

The bundled database is extracted on first launch. You do not need to fetch the source spreadsheets to run the app.

Flutter and Riverpod drive the UI, sqflite reads the bundled database, fl_chart renders charts, and flutter_map renders the map. Code is organized into shared infrastructure in `lib/core`, repositories in `lib/data`, models and interfaces in `lib/domain`, and UI and state management in `lib/presentation`.

## Checks and maintenance

```sh
flutter analyze
flutter test
```

The [tracked pre-commit hook](.githooks/pre-commit) runs analysis and tests. Follow [AGENTS.md](AGENTS.md#git-hooks) to enable it. SQLite-backed tests download a verified native SQLite binary on their first run. Device integration tests run separately with `flutter test integration_test/` on a device or emulator.

For Android signing and publishing, use the [Play Store release guide](docs/play_store.md). Shared presentation and maintenance rules live in [the companion project](https://github.com/rus89/serbia-open-data-website#keeping-the-apps-in-sync).

For questions or bug reports, [open an issue](https://github.com/rus89/saobracajke/issues) with your app version and steps to reproduce the problem.
