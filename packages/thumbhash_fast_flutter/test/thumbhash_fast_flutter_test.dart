import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thumbhash_fast_flutter/thumbhash_fast_flutter.dart';

const _portrait = 'GZuDAwA4fYeIePdveviWh3B3d4iIiIg=';
const _wide = 'X+gFFIJDZUMgRwdiZFi4b/xKhw==';

class _DelayedImage extends ImageProvider<_DelayedImage> {
  final frame = Completer<ImageInfo>();

  @override
  Future<_DelayedImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_DelayedImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(frame.future);

  void finish() {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xff336699), ui.BlendMode.src);
    final picture = recorder.endRecording();
    frame.complete(ImageInfo(image: picture.toImageSync(40, 30)));
    picture.dispose();
  }
}

Future<void> _warm(WidgetTester tester, String hash) async {
  final provider = ThumbHashImageProvider(hash);
  await tester.pumpWidget(const SizedBox());
  final context = tester.element(find.byType(SizedBox));
  await tester.runAsync(() => precacheImage(provider, context));
  expect(imageCache.containsKey(provider), isTrue);
}

void main() {
  setUp(() {
    imageCache.clear();
    imageCache.clearLiveImages();
  });
  testWidgets('a precached preview is shared across widgets and preserves transparency', (
    tester,
  ) async {
    await _warm(tester, _portrait);
    await tester.pumpWidget(
      const Row(
        textDirection: TextDirection.ltr,
        children: [
          ThumbHash(hash: _portrait),
          Image(image: ThumbHashImageProvider(_portrait)),
        ],
      ),
    );
    final raw = tester.widgetList<RawImage>(find.byType(RawImage)).toList();
    final a = raw.first.image!;
    expect(a.isCloneOf(raw.last.image!), isTrue);
    expect((a.width, a.height), (19, 32));
    final bytes = await tester.runAsync(a.toByteData);
    final alphas = [for (var i = 3; i < bytes!.lengthInBytes; i += 4) bytes.getUint8(i)];
    expect(alphas, contains(lessThan(128)));
    expect(alphas, contains(greaterThan(128)));
  });

  testWidgets('handles unpadded URL-safe input and updates the aspect ratio', (tester) async {
    const urlSafe = 'X-gFFIJDZUMgRwdiZFi4b_xKhw';
    await _warm(tester, urlSafe);
    Widget subject(String hash) => Center(
      child: ThumbHash(
        hash: hash,
        width: 140,
        fit: BoxFit.contain,
        alignment: Alignment.topLeft,
        useHashAspectRatio: true,
      ),
    );
    await tester.pumpWidget(subject(urlSafe));
    expect(tester.getSize(find.byType(ThumbHash)), const Size(140, 80));
    final raw = tester.widget<RawImage>(find.byType(RawImage));
    expect(raw.image?.width, 32);
    expect(raw.fit, BoxFit.contain);
    expect(raw.alignment, Alignment.topLeft);
    await tester.pumpWidget(subject('AQID'));
    await tester.pumpAndSettle();
    expect(find.byType(RawImage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('invalid hashes fall back and do not leave pending cache entries', (tester) async {
    for (final hash in ['!', 'AQID', '']) {
      await tester.pumpWidget(
        ThumbHash(
          hash: hash,
          useHashAspectRatio: true,
          fallback: const SizedBox(key: ValueKey('invalid')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('invalid')), findsOneWidget);
      expect(imageCache.containsKey(ThumbHashImageProvider(hash)), isFalse);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a synchronous final frame bypasses the placeholder', (tester) async {
    await _warm(tester, _wide);
    await tester.pumpWidget(
      const ThumbHashImage(hash: _portrait, image: ThumbHashImageProvider(_wide)),
    );
    expect(find.byType(ThumbHash), findsNothing);
    expect(imageCache.containsKey(const ThumbHashImageProvider(_portrait)), isFalse);
    expect(tester.widget<RawImage>(find.byType(RawImage)).image?.width, 32);
  });

  testWidgets('crossfades once, releases the preview and resets for a new source', (tester) async {
    await _warm(tester, _portrait);
    final first = _DelayedImage();
    final second = _DelayedImage();
    Widget subject(ImageProvider provider) => Center(
      child: ThumbHashImage(
        hash: _portrait,
        image: provider,
        width: 190,
        useHashAspectRatio: true,
        fadeInDuration: const Duration(milliseconds: 200),
      ),
    );
    await tester.pumpWidget(subject(first));
    expect(tester.getSize(find.byType(ThumbHashImage)), const Size(190, 190 / 0.6));
    expect(find.byType(ThumbHash), findsOneWidget);
    first.finish();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widgetList<Opacity>(find.byType(Opacity)).map((w) => w.opacity), [0.5, 0.5]);
    await tester.pumpAndSettle();
    expect(find.byType(ThumbHash), findsNothing);
    expect(tester.widget<RawImage>(find.byType(RawImage)).image?.width, 40);
    expect(tester.getSize(find.byType(ThumbHashImage)), const Size(190, 190 / 0.6));
    await tester.pumpWidget(subject(second));
    expect(find.byType(ThumbHash), findsOneWidget);
    second.finish();
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion swaps the image without fading', (tester) async {
    await _warm(tester, _portrait);
    final provider = _DelayedImage();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: ThumbHashImage(hash: _portrait, image: provider),
      ),
    );
    expect(find.byType(ThumbHash), findsOneWidget);
    provider.finish();
    await tester.pump();
    await tester.pump();
    expect(find.byType(ThumbHash), findsNothing);
    expect(find.byType(Opacity), findsNothing);
  });

  testWidgets('an invalid preview never prevents the real image from loading', (tester) async {
    final provider = _DelayedImage();
    await tester.pumpWidget(
      ThumbHashImage(hash: 'bad!', image: provider, fadeInDuration: Duration.zero),
    );
    await tester.pumpAndSettle();
    provider.finish();
    await tester.pumpAndSettle();
    expect(tester.widget<RawImage>(find.byType(RawImage)).image?.width, 40);
    expect(tester.takeException(), isNull);
  });

  testWidgets('retains the preview on error or uses the supplied error builder', (tester) async {
    await _warm(tester, _portrait);
    for (final custom in [false, true]) {
      final provider = _DelayedImage();
      await tester.pumpWidget(
        ThumbHashImage(
          hash: _portrait,
          image: provider,
          errorBuilder: custom ? (_, _, _) => const SizedBox(key: ValueKey('error')) : null,
        ),
      );
      provider.frame.completeError(StateError('unavailable'));
      await tester.pumpAndSettle();
      expect(find.byType(ThumbHash), custom ? findsNothing : findsOneWidget);
      expect(find.byKey(const ValueKey('error')), custom ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
    }
  });
}
