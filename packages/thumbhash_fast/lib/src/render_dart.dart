import 'dart:typed_data';

import 'package:thumbhash_fast/src/format.dart';

/// Portable two-pass inverse cosine transform for JavaScript and WebAssembly.
Uint8List render(ThumbHashData data, {required bool premultiplyAlpha}) {
  final width = data.width;
  final height = data.height;
  final output = Uint8List(width * height * 4);
  final weights = data.coefficients;
  final horizontal = data.horizontal;
  final vertical = data.vertical;
  final row = Float64List(weights.length);

  // Only the upper-left triangle of each plane can have nonzero weights.
  void collapse(int offset, int bands, int y) {
    for (var u = 0; u < bands; u++) {
      var sum = weights.at(offset + u);
      for (var v = 1; v < bands - u; v++) {
        sum += weights.at(offset + v * bands + u) * vertical.at(v * height + y);
      }
      row[offset + u] = sum;
    }
  }

  for (var y = 0, i = 0; y < height; y++) {
    collapse(0, kLumaBands, y);
    collapse(kPOffset, kChromaBands, y);
    collapse(kQOffset, kChromaBands, y);
    if (data.hasAlpha) collapse(kAlphaOffset, kAlphaBands, y);

    for (var x = 0; x < width; x++, i += 4) {
      // Reuse the same six cosines across all four channels. The fixed
      // 3/5/7-term sums avoid a separate inner loop for every channel.
      final c1 = horizontal.at(width + x);
      final c2 = horizontal.at(2 * width + x);
      final c3 = horizontal.at(3 * width + x);
      final c4 = horizontal.at(4 * width + x);

      double three(int offset) =>
          row.at(offset) + row.at(offset + 1) * c1 + row.at(offset + 2) * c2;
      double five(int offset) => three(offset) + row.at(offset + 3) * c3 + row.at(offset + 4) * c4;

      final l =
          five(0) +
          row.at(5) * horizontal.at(5 * width + x) +
          row.at(6) * horizontal.at(6 * width + x);
      final p = three(kPOffset);
      final q = three(kQOffset);
      final alpha = data.hasAlpha ? _byte(five(kAlphaOffset)) : 255;
      final blue = l - 2 / 3 * p;
      final red = (3 * l - blue + q) / 2;
      if (premultiplyAlpha && alpha < 255) {
        output[i] = _multiply(_byte(red), alpha);
        output[i + 1] = _multiply(_byte(red - q), alpha);
        output[i + 2] = _multiply(_byte(blue), alpha);
      } else {
        output[i] = _byte(red);
        output[i + 1] = _byte(red - q);
        output[i + 2] = _byte(blue);
      }
      output[i + 3] = alpha;
    }
  }
  return output;
}

// Match the reference JS decoder's conversion to unsigned bytes.
int _byte(double value) {
  if (value <= 0) return 0;
  if (value >= 1) return 255;
  return (value * 255).toInt();
}

int _multiply(int channel, int alpha) => (channel * alpha + 127) ~/ 255;
