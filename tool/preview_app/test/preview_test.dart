import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thumbhash_fast/thumbhash_fast.dart';
import 'package:thumbhash_fast_flutter/thumbhash_fast_flutter.dart' as previews;

Future<void> _warmPreview(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  final context = tester.element(find.byType(SizedBox));
  await tester.runAsync(
    () => precacheImage(const previews.ThumbHashImageProvider(_portrait), context),
  );
}

// Synthetic 9 × 17 pattern encoded by the reference implementation.
const _portrait = 'YOiBCwIHw3g3AhSI99VoUFn2ZGNmR3Y=';

Future<ui.Image> _decode(String encoded) => _upload(_decodePixels(encoded));

Future<ui.Image> _upload(ThumbHashImage preview) {
  final result = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    preview.rgba,
    preview.width,
    preview.height,
    ui.PixelFormat.rgba8888,
    result.complete,
  );
  return result.future;
}

ThumbHashImage _decodePixels(String encoded) =>
    thumbHashToRGBA(base64Decode(encoded), premultiplyAlpha: true);

void main() {
  testWidgets('a background decode returns pixels usable on the UI isolate', (tester) async {
    final preview = await tester.runAsync(() => compute(_decodePixels, _portrait));
    if (preview == null) fail('No preview returned from compute');
    expect((preview.width, preview.height), (19, 32));
    final image = await tester.runAsync(() => _upload(preview));
    if (image == null) fail('Could not upload the worker pixels');
    addTearDown(image.dispose);
    final bytes = await tester.runAsync(image.toByteData);
    expect(bytes == null ? null : Uint8List.sublistView(bytes), preview.rgba);
  });

  testWidgets('CachedNetworkImage displays the preview until the first frame', (tester) async {
    await _warmPreview(tester);
    // Control the real provider's first frame without sending an HTTP request.
    const url = 'https://example.invalid/synthetic.png';
    const key = CachedNetworkImageProvider(url);
    final frame = Completer<ImageInfo>();
    imageCache.putIfAbsent(key, () => OneFrameImageStreamCompleter(frame.future));
    addTearDown(() => imageCache.evict(key));
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: CachedNetworkImage(
            imageUrl: url,
            width: 120,
            height: 160,
            placeholder: previews.ThumbHash.placeholder(_portrait),
          ),
        ),
      ),
    );
    final preview = find.descendant(
      of: find.byType(previews.ThumbHash),
      matching: find.byType(RawImage),
    );
    expect(tester.widget<RawImage>(preview).image?.width, 19);
    final finalImage = await tester.runAsync(() => _decode('X+gFFIJDZUMgRwdiZFi4b/xKhw=='));
    if (finalImage == null) fail('Could not decode the test image');
    frame.complete(ImageInfo(image: finalImage));
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<RawImage>(find.byType(RawImage)).map((raw) => raw.image?.width),
      contains(32),
    );
    expect(tester.takeException(), isNull);
  });

  for (final background in [0, 255]) {
    testWidgets('renders translucent pixels over a background of $background', (tester) async {
      await _warmPreview(tester);
      final key = GlobalKey();
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: key,
            child: ColoredBox(
              color: Color.fromARGB(255, background, background, background),
              child: const previews.ThumbHash(hash: _portrait),
            ),
          ),
        ),
      );
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      final bytes = await tester.runAsync(() async {
        final painted = await boundary.toImage();
        try {
          expect((painted.width, painted.height), (19, 32));
          return await painted.toByteData();
        } finally {
          painted.dispose();
        }
      });
      if (bytes == null) fail('Could not read the painted preview');

      // Source-over blending from straight alpha, independent of Flutter's
      // premultiplied input. Allow one byte of rounding by the renderer.
      final source = thumbHashToRGBA(base64Decode(_portrait)).rgba;
      for (var i = 0; i < source.length; i += 4) {
        final alpha = source[i + 3] / 255;
        expect(bytes.getUint8(i + 3), 255);
        for (var c = 0; c < 3; c++) {
          final expected = source[i + c] * alpha + background * (1 - alpha);
          expect(bytes.getUint8(i + c), closeTo(expected, 1), reason: 'byte ${i + c}');
        }
      }
    });
  }

  testWidgets('encodes, stores and displays an opaque landscape after invalid input', (
    tester,
  ) async {
    expect(() => _decode('AQID'), throwsFormatException);
    final pixels = Uint8List(13 * 8 * 4);
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 13; x++) {
        final offset = (y * 13 + x) * 4;
        pixels[offset] = x * 57 + y * 31;
        pixels[offset + 1] = x * 21 + y * 85;
        pixels[offset + 2] = x * 87 + y * 11;
        pixels[offset + 3] = 255;
      }
    }
    final encoded = base64Encode(rgbaToThumbHash(13, 8, pixels));
    expect(encoded, 'X+gFFIJDZUMgRwdiZFi4b/xKhw==');
    final image = await tester.runAsync(() => _decode(encoded));
    if (image == null) fail('Could not decode the landscape');
    addTearDown(image.dispose);
    await tester.pumpWidget(Center(child: RawImage(image: image)));
    expect(tester.getSize(find.byType(RawImage)), const Size(32, 18));
  });
}
