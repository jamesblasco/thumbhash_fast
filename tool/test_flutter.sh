#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
app=build/preview_app
platform=${1:-macos}

if [[ "$platform" == web || "$platform" == host ]]; then
  cd tool/preview_app
  flutter pub get
  flutter analyze --no-pub test integration_test
  if [[ "$platform" == web ]]; then
    flutter test --no-pub --platform chrome
  else
    flutter test --no-pub
  fi
  exit
fi

flutter create --empty --no-pub --platforms="$platform" --project-name=preview_app "$app"
cp -R tool/preview_app/{analysis_options.yaml,pubspec.yaml,test,integration_test} "$app/"
cd "$app"
flutter pub get
flutter analyze --no-pub test integration_test
flutter test --no-pub -d "${2:-$platform}" integration_test/preview_test.dart
