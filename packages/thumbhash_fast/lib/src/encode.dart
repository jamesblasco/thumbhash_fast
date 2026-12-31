import 'dart:math' as math;
import 'dart:typed_data';

import 'package:thumbhash_fast/src/format.dart';

/// The reference encoder accepts thumbnails of at most 100 × 100 pixels.
const _kInputLimit = 100;

/// Encodes row-major, straight-alpha RGBA8 pixels as a binary ThumbHash.
///
/// Scale the image to fit inside 100 × 100 first, preserving its aspect ratio.
/// The format automatically assigns more frequency bands to the longer side.
/// See the [ThumbHash specification](https://evanw.github.io/thumbhash/#details).
Uint8List rgbaToThumbHash(int width, int height, Uint8List rgba) {
  RangeError.checkValueInInterval(width, 1, _kInputLimit, 'width');
  RangeError.checkValueInInterval(height, 1, _kInputLimit, 'height');
  final size = width * height;
  if (rgba.length != size * 4) {
    throw ArgumentError.value(rgba.length, 'rgba.length', 'Expected ${size * 4} RGBA bytes');
  }
  final pixels = ByteData.sublistView(rgba);

  // Composite onto the alpha-weighted mean so hidden RGB values cannot bleed
  // through the smooth edges of the reconstructed image.
  var red = 0.0;
  var green = 0.0;
  var blue = 0.0;
  var opacity = 0.0;
  for (var i = 0; i < rgba.length; i += 4) {
    final alpha = pixels.getUint8(i + 3) / 255;
    opacity += alpha;
    red += alpha / 255 * pixels.getUint8(i);
    green += alpha / 255 * pixels.getUint8(i + 1);
    blue += alpha / 255 * pixels.getUint8(i + 2);
  }
  if (opacity > 0) {
    red /= opacity;
    green /= opacity;
    blue /= opacity;
  }

  final hasAlpha = opacity < size;
  final luma = Float64List(size);
  final yellowBlue = Float64List(size);
  final redGreen = Float64List(size);
  final alpha = hasAlpha ? Float64List(size) : null;
  for (var pixel = 0, i = 0; pixel < size; pixel++, i += 4) {
    final a = pixels.getUint8(i + 3) / 255;
    final r = red * (1 - a) + a / 255 * pixels.getUint8(i);
    final g = green * (1 - a) + a / 255 * pixels.getUint8(i + 1);
    final b = blue * (1 - a) + a / 255 * pixels.getUint8(i + 2);
    luma[pixel] = (r + g + b) / 3;
    yellowBlue[pixel] = (r + g) / 2 - b;
    redGreen[pixel] = r - g;
    if (alpha != null) alpha[pixel] = a;
  }

  final limit = hasAlpha ? kAlphaBands : kLumaBands;
  final landscape = width > height;
  final short = math.max(1, (limit * math.min(width, height) / math.max(width, height)).round());
  final nx = landscape ? limit : math.max(short, kMinLumaBands);
  final ny = landscape ? math.max(short, kMinLumaBands) : limit;
  final transform = _Transform(width, height, limit);
  final l = transform.project(luma, nx, ny);
  final p = transform.project(yellowBlue, kChromaBands, kChromaBands);
  final q = transform.project(redGreen, kChromaBands, kChromaBands);
  final a = alpha == null ? null : transform.project(alpha, kAlphaBands, kAlphaBands);

  // Bit widths, least significant first: L/P/Q means (6/6/6), L scale (5),
  // alpha flag (1), short side (3), P/Q scales (6/6), landscape flag (1).
  final low =
      (l.dc * kSixBitMax).round() |
      (kChromaCenter + kChromaCenter * p.dc).round() << 6 |
      (kChromaCenter + kChromaCenter * q.dc).round() << 12 |
      (l.scale * kLumaScaleMax).round() << 18 |
      (hasAlpha ? kAlphaFlag : 0);
  final high =
      short |
      (p.scale * kSixBitMax).round() << 3 |
      (q.scale * kSixBitMax).round() << 9 |
      (landscape ? kLandscapeFlag : 0);
  final hash = Uint8List(byteCount(nx, ny, hasAlpha: hasAlpha));
  hash[0] = low;
  hash[1] = low >> 8;
  hash[2] = low >> 16;
  hash[3] = high;
  hash[4] = high >> 8;
  if (a != null) hash[5] = (a.dc * kNibbleMax).round() | (a.scale * kNibbleMax).round() << 4;

  var nibble = headerSize(hasAlpha: hasAlpha) * 2;
  for (final plane in [l, p, q, ?a]) {
    for (final term in plane.ac) {
      final normalized = plane.scale == 0 ? 0.0 : 0.5 + 0.5 / plane.scale * term;
      hash[nibble ~/ 2] |= (kNibbleMax * normalized).round() << (4 * (nibble & 1));
      nibble++;
    }
  }
  return hash;
}

/// Forward transform. Reuse the two cosine tables across all planes.
final class _Transform {
  _Transform(this.width, this.height, int bands)
    : horizontal = cosineTable(width, bands, encoding: true),
      vertical = cosineTable(height, bands, encoding: true);

  final int width;
  final int height;
  final Float64List horizontal;
  final Float64List vertical;

  ({double dc, double scale, List<double> ac}) project(Float64List plane, int nx, int ny) {
    var dc = 0.0;
    var scale = 0.0;
    final ac = <double>[];
    for (var v = 0; v < ny; v++) {
      final count = rowLength(nx, ny, v);
      for (var u = 0; u < count; u++) {
        var sum = 0.0;
        // Keep the reference's row-major accumulation order. Regrouping
        // products can change which 4-bit bin a near-zero weight lands in.
        for (var y = 0; y < height; y++) {
          final fy = vertical.at(v * height + y);
          for (var x = 0; x < width; x++) {
            sum += plane.at(y * width + x) * horizontal.at(u * width + x) * fy;
          }
        }
        final value = sum / (width * height);
        if (u == 0 && v == 0) {
          dc = value;
        } else {
          scale = math.max(scale, value.abs());
          ac.add(value);
        }
      }
    }
    return (dc: dc, scale: scale, ac: ac);
  }
}
