# smart_car_old (archived reference)

Flutter mobile app for vehicle telemetry, trip analysis, fuel tracking, and Android Auto integration.

## Tech Baseline

- Flutter: stable channel
- Dart SDK: >=3.10.0 <4.0.0
- Android minSdk: 23
- iOS deployment target: 13.0

## Project Setup

1. Install Flutter SDK (stable) and verify with `flutter doctor`.
2. Install dependencies:

```bash
flutter pub get
```

3. Generate/update code-generated files:

```bash
./scripts/build_files.sh
```

## Local Quality Checks

Run these before opening a PR:

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Validate generated files are up to date:

```bash
dart run build_runner build --delete-conflicting-outputs
git diff --exit-code
```

Optional strict lint preview (matches CI preview step):

```bash
cp analysis_options.yaml analysis_options.local.backup.yaml
cp analysis_options_strict.yaml analysis_options.yaml
dart analyze --fatal-infos
mv analysis_options.local.backup.yaml analysis_options.yaml
```

## Running The App

Android:

```bash
flutter run -d android
```

iOS:

```bash
flutter run -d ios
```

Web (development preview):

```bash
flutter run -d chrome
```

## CI

The CI workflow runs:

- formatting check
- static analysis
- unit/widget tests
- build_runner consistency check

If build_runner produces changes in CI, regenerate locally with:

```bash
./scripts/build_files.sh
```

## Notes

- Do not commit local secrets or signing keys.
- Keep generated files in sync with model/annotation changes.
