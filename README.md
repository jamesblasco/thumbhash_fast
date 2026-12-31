# thumbhash_fast

Fast [ThumbHash](https://evanw.github.io/thumbhash/) previews for Dart and Flutter.
Choose the Flutter package for widgets or the Dart codec for raw pixels.

| Package | Use it for |
| --- | --- |
| [thumbhash_fast_flutter](packages/thumbhash_fast_flutter) | Cached previews, placeholders and transitions for any Flutter image provider |
| [thumbhash_fast](packages/thumbhash_fast) · [pub.dev](https://pub.dev/packages/thumbhash_fast) | Encoding, decoding, average colors and aspect ratios in pure Dart applications and Flutter |

## Flutter

```sh
flutter pub add thumbhash_fast_flutter
```

```dart
import 'package:thumbhash_fast_flutter/thumbhash_fast_flutter.dart';
```

If you use [cached_network_image](https://pub.dev/packages/cached_network_image),
add one line to its existing widget.

```dart
CachedNetworkImage(
  imageUrl: url,
  placeholder: ThumbHash.placeholder(hash),
)
```

Or let the companion manage a crossfade for any image provider.

```dart
ThumbHashImage(
  hash: hash,
  image: NetworkImage(url),
  width: 320,
  height: 200,
)
```

See the [Flutter guide](packages/thumbhash_fast_flutter/README.md) for sizing,
error handling and the [offline demo](packages/thumbhash_fast_flutter/example/lib/main.dart).

## Dart

```sh
dart pub add thumbhash_fast
```

```dart
import 'dart:convert';
import 'package:thumbhash_fast/thumbhash_fast.dart';

void main() {
  final preview = thumbHashToRGBA(base64Decode('YJYNHYh2iYd/iIiZaEd4aGV1gHYH'));
  print('${preview.width} × ${preview.height}');
}
```

The [codec](packages/thumbhash_fast/README.md) uses a native C renderer
through Dart FFI and a portable Dart renderer on the web.

## Development

The packages resolve independently, so Dart-only users can work without
installing Flutter. From the repository root, run either suite.

```sh
(cd packages/thumbhash_fast && dart pub get && dart test)
(cd packages/thumbhash_fast_flutter && flutter pub get && flutter test)
```

The companion tests use the published codec. The integration app uses both
packages directly from this checkout.

## Acknowledgements

- [ThumbHash](https://github.com/evanw/thumbhash) by Evan Wallace provides the
  original algorithm and reference implementation. See the [upstream license](packages/thumbhash_fast/NOTICES).
- [fast_blurhash](https://pub.dev/packages/fast_blurhash) inspired the use of
  native code through Dart FFI to speed up placeholder decoding.

## Flutter integration tests

From a Git checkout, run the same synthetic previews through the Flutter
engine, Chrome, or a compiled app. The test app depends on this checkout
by path. Flutter is only required for these checks.

```sh
tool/test_flutter.sh host
tool/test_flutter.sh web
tool/test_flutter.sh macos
```

The host and Chrome modes use Flutter widget tests. The macOS mode generates a
runner under `build/preview_app` and launches it with `integration_test`, so a
missing bundled C library fails the test. For a connected phone or simulator,
pass the platform and device ID, for example
`tool/test_flutter.sh android emulator-5554`.

The tests check CachedNetworkImage integration, pixel transfer from `compute`, alpha blending against both
black and white, and an opaque RGBA → Base64 → displayed image round trip
after a malformed hash. Native platforms run `compute` in a worker isolate.
