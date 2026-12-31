# thumbhash_fast_flutter

Show a small, blurred [ThumbHash](https://evanw.github.io/thumbhash/) preview while a
Flutter image loads. The [Dart codec](https://pub.dev/packages/thumbhash_fast)
renders native previews in C and uses Dart on the web.

```sh
flutter pub add thumbhash_fast_flutter
```

```dart
import 'package:thumbhash_fast_flutter/thumbhash_fast_flutter.dart';
```

Use a Base64 ThumbHash supplied alongside the image URL. A ThumbHash is a lossy
preview, so keep the original image as the final source.

## With cached_network_image

If you already use [cached_network_image](https://pub.dev/packages/cached_network_image),
add a placeholder to your existing widget. The loader still handles downloads,
disk caching and transitions. It is an optional dependency of your app.

```dart
CachedNetworkImage(
  imageUrl: url,
  width: 320,
  height: 200,
  fit: BoxFit.cover,
  placeholder: ThumbHash.placeholder(hash),
)
```

For custom placeholder styling, use
`placeholder: (_, _) => ThumbHash(hash: hash, fit: BoxFit.contain)`.

## With any ImageProvider

```dart
ThumbHashImage(
  hash: hash,
  image: NetworkImage(url),
  width: 320,
  height: 200,
  fadeInDuration: const Duration(milliseconds: 200),
  errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
)
```

You can also pass a `CachedNetworkImageProvider`, `AssetImage`, or `MemoryImage`.
A synchronous cache hit skips the preview. Otherwise the first frame triggers
a crossfade, then the widget removes the preview. Reduced motion and
`Duration.zero` disable the fade. If the final image fails, the preview stays
visible unless you supply an `errorBuilder`.

## Preview only

```dart
const ThumbHash(
  hash: 'YJYNHYh2iYd/iIiZaEd4aGV1gHYH',
  width: 320,
  useHashAspectRatio: true,
  fallback: ColoredBox(color: Color(0xffe6edf2)),
)
```

Both widgets accept `fit`, `alignment`, `semanticLabel` and `fallback`.
Decorative previews omit image semantics by default. An invalid hash shows
the fallback (empty by default) and leaves the final image free to load.

If the original dimensions are known, set width and height. Otherwise
`useHashAspectRatio: true` reserves space based on the approximate ratio
stored in the hash. It needs at least one bounded axis and keeps the same
layout after the final frame arrives.

## Use the provider directly

```dart
final preview = ThumbHashImageProvider(hash);
await precacheImage(preview, context);
```

Pass the provider to `Image`, `FadeInImage.placeholder`, `DecorationImage`,
or `CircleAvatar.backgroundImage`. Flutter shares decoded previews through
its in-memory image cache, keyed by the exact string. Standard and URL-safe
Base64 are accepted, with or without padding. A malformed hash reports a
`FormatException` on the provider's image stream.

If you also import the Dart codec, prefix that import with `as codec` to
distinguish its `codec.ThumbHashImage` pixel record from the Flutter widget.

## Run the example

From this package directory, run the offline mountain scene in Chrome.

```sh
cd example
flutter pub get
flutter run -d chrome
```

To try your own image through CachedNetworkImage, add
`--dart-define=IMAGE_URL=...` and `--dart-define=THUMBHASH=...` to the run command.

## Acknowledgements

- [ThumbHash](https://github.com/evanw/thumbhash) by Evan Wallace provides the original algorithm.
- [fast_blurhash](https://pub.dev/packages/fast_blurhash) inspired the native decoding approach.
