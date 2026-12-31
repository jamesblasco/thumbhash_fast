/// Encode and decode [ThumbHash](https://evanw.github.io/thumbhash/) image placeholders.
library;

import 'dart:typed_data';

import 'package:thumbhash_fast/src/format.dart';
import 'package:thumbhash_fast/src/render_dart.dart'
    if (dart.library.ffi) 'package:thumbhash_fast/src/render_native.dart'
    as backend;

export 'package:thumbhash_fast/src/encode.dart' show rgbaToThumbHash;

/// Row-major RGBA8 pixels, with a 32-pixel long edge.
typedef ThumbHashImage = ({int width, int height, Uint8List rgba});

/// Reconstructs a preview from the binary [hash]. For Base64 strings, use
/// `thumbHashToRGBA(base64Decode(value))`.
///
/// The default is straight alpha, as in the reference implementation. Set
/// [premultiplyAlpha] for Flutter's `PixelFormat.rgba8888`.
/// Throws [FormatException] for invalid dimensions or an incorrect byte count.
ThumbHashImage thumbHashToRGBA(Uint8List hash, {bool premultiplyAlpha = false}) {
  final data = ThumbHashData(hash);
  final rgba = backend.render(data, premultiplyAlpha: premultiplyAlpha);
  return (width: data.width, height: data.height, rgba: rgba);
}

/// The original width divided by height, quantized to the hash's frequency grid.
double thumbHashToApproximateAspectRatio(Uint8List hash) => Header.read(hash).aspectRatio;

/// The average straight color in [0, 1], without rendering the image.
({double r, double g, double b, double a}) thumbHashToAverageRGBA(Uint8List hash) {
  final header = Header.read(hash);
  final blue = header.l - 2 / 3 * header.p;
  final red = (3 * header.l - blue + header.q) / 2;
  return (r: red.clamp(0, 1), g: (red - header.q).clamp(0, 1), b: blue.clamp(0, 1), a: header.a);
}
