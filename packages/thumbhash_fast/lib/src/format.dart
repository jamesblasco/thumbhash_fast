import 'dart:math' as math;
import 'dart:typed_data';

/// [ThumbHash's frequency limits](https://evanw.github.io/thumbhash/#details).
/// An alpha plane uses the space that would otherwise hold extra luma detail.
const kLumaBands = 7;
const kAlphaBands = 5;
const kChromaBands = 3;

/// Luma still uses three bands on the short side of a very narrow image.
const kMinLumaBands = 3;

/// The reference decoder renders at most 32 pixels along either axis.
const kPreviewSize = 32;

/// Channel offsets in the zero-padded square matrices shared with render.c.
const int kPOffset = kLumaBands * kLumaBands;
const int kQOffset = kPOffset + kChromaBands * kChromaBands;
const int kAlphaOffset = kQOffset + kChromaBands * kChromaBands;

/// Five fixed header bytes and one extra byte for alpha's mean and scale.
int headerSize({required bool hasAlpha}) => hasAlpha ? 6 : 5;

/// The [header fields](https://evanw.github.io/thumbhash/#details) give six
/// bits to the three color means and both chroma scales, five to the luma
/// scale, and four each to the alpha mean, alpha scale and AC coefficients.
const kSixBitMax = 63;
const kLumaScaleMax = 31;
const kNibbleMax = 15;

/// Signed chroma means and AC coefficients are centered on half their range.
const double kChromaCenter = kSixBitMax / 2;
const double _kAcCenter = kNibbleMax / 2;

/// The top bits of the two little-endian fields signal alpha and orientation.
const int kAlphaFlag = 1 << 23;
const int kLandscapeFlag = 1 << 15;

/// ThumbHash keeps frequencies strictly below the diagonal of each plane.
int rowLength(int nx, int ny, int y) => nx - (nx * y ~/ ny);

/// Four-bit AC coefficients are packed in pairs after the header.
int byteCount(int nx, int ny, {required bool hasAlpha}) {
  // Two 3x3 triangular chroma planes (5 AC terms each), optional 5x5 alpha
  // (14 AC terms), and a rectangular luma triangle excluding its DC term.
  const chromaTerms = 5;
  const alphaTerms = 14;
  var terms = 2 * chromaTerms + (hasAlpha ? alphaTerms : 0) - 1;
  for (var y = 0; y < ny; y++) {
    terms += rowLength(nx, ny, y);
  }
  return headerSize(hasAlpha: hasAlpha) + (terms + 1) ~/ 2;
}

/// The [packed header](https://evanw.github.io/thumbhash/#details) consists of
/// a 24-bit field, a 16-bit field and, when transparent, one alpha byte.
final class Header {
  const Header._(this._bytes, this._low, this._high, this.x, this.y);

  factory Header.read(Uint8List hash) {
    if (hash.length < headerSize(hasAlpha: false)) {
      throw const FormatException('Incomplete ThumbHash header');
    }
    final bytes = ByteData.sublistView(hash);
    final low = bytes.getUint32(0, .little) & 0xffffff;
    final high = bytes.getUint16(3, .little);
    final hasAlpha = low & kAlphaFlag != 0;
    final landscape = high & kLandscapeFlag != 0;
    final longSide = hasAlpha ? kAlphaBands : kLumaBands;
    final shortSide = high & 7;
    if (shortSide == 0 || shortSide > longSide) {
      throw const FormatException('Invalid ThumbHash aspect ratio');
    }
    final x = landscape ? longSide : shortSide;
    final y = landscape ? shortSide : longSide;
    final header = Header._(bytes, low, high, x, y);
    if (hash.length != byteCount(header.nx, header.ny, hasAlpha: hasAlpha)) {
      throw const FormatException('Invalid ThumbHash byte count');
    }
    return header;
  }

  final ByteData _bytes;
  final int _low;
  final int _high;
  int get _alpha => _bytes.getUint8(5);
  final int x;
  final int y;

  // Preserve the unclamped counts for very wide or tall images.
  double get aspectRatio => x / y;
  int get nx => math.max(kMinLumaBands, x);
  int get ny => math.max(kMinLumaBands, y);
  bool get hasAlpha => _low & kAlphaFlag != 0;

  double get l => (_low & kSixBitMax) / kSixBitMax;
  double get p => ((_low >> 6) & kSixBitMax) / kChromaCenter - 1;
  double get q => ((_low >> 12) & kSixBitMax) / kChromaCenter - 1;
  double get a => hasAlpha ? (_alpha & kNibbleMax) / kNibbleMax : 1;
  double get lScale => ((_low >> 18) & kLumaScaleMax) / kLumaScaleMax;
  double get aScale => (_alpha >> 4) / kNibbleMax;

  // The reference decoder boosts chroma to compensate for quantization.
  static const _saturation = 1.25;
  double get pScale => ((_high >> 3) & kSixBitMax) / kSixBitMax * _saturation;
  double get qScale => ((_high >> 9) & kSixBitMax) / kSixBitMax * _saturation;
}

/// Frequency-major basis for the pixel-centered cosine transform. The encoder
/// follows the reference multiplication order near rounding boundaries.
Float64List cosineTable(int size, int bands, {bool encoding = false}) {
  final table = Float64List(size * bands);
  final step = math.pi / size;
  for (var k = 0; k < bands; k++) {
    for (var i = 0; i < size; i++) {
      table[k * size + i] = math.cos(encoding ? step * k * (i + 0.5) : step * (i + 0.5) * k);
    }
  }
  return table;
}

// Only the side lengths produced by the 5- and 7-band grids can be cached.
final _tables = <int, Float64List>{};
Float64List _previewTable(int size) =>
    _tables.putIfAbsent(size, () => cosineTable(size, kLumaBands));

/// Validated input for either renderer. Native code only reads fixed-size
/// matrices and the basis tables for the checked output dimensions.
final class ThumbHashData {
  factory ThumbHashData(Uint8List hash) {
    final header = Header.read(hash);
    final coefficients = Float64List(kAlphaOffset + kAlphaBands * kAlphaBands);
    var nibble = headerSize(hasAlpha: header.hasAlpha) * 2;

    void unpack(int offset, int stride, int nx, int ny, double dc, double scale) {
      coefficients[offset] = dc;
      for (var y = 0; y < ny; y++) {
        final count = rowLength(nx, ny, y);
        for (var x = y == 0 ? 1 : 0; x < count; x++, nibble++) {
          final byte = header._bytes.getUint8(nibble ~/ 2);
          final value = (byte >> (4 * (nibble & 1))) & kNibbleMax;
          // Fold the inverse transform's AC normalization into each weight.
          coefficients[offset + stride * y + x] = (value / _kAcCenter - 1) * scale * 2;
        }
      }
    }

    unpack(0, kLumaBands, header.nx, header.ny, header.l, header.lScale);
    unpack(kPOffset, kChromaBands, kChromaBands, kChromaBands, header.p, header.pScale);
    unpack(kQOffset, kChromaBands, kChromaBands, kChromaBands, header.q, header.qScale);
    if (header.hasAlpha) {
      unpack(kAlphaOffset, kAlphaBands, kAlphaBands, kAlphaBands, header.a, header.aScale);
    }
    final width = (kPreviewSize * header.x / math.max(header.x, header.y)).round();
    final height = (kPreviewSize * header.y / math.max(header.x, header.y)).round();
    return ._(width, height, header.hasAlpha, coefficients);
  }

  ThumbHashData._(this.width, this.height, this.hasAlpha, this.coefficients)
    : horizontal = _previewTable(width),
      vertical = _previewTable(height);

  final int width;
  final int height;
  final bool hasAlpha;
  final Float64List coefficients;
  final Float64List horizontal;
  final Float64List vertical;
}

/// The transforms iterate over fixed-size matrices with validated dimensions.
/// Keep typed, bounds-checked reads in the inner loops. Going through a
/// nullable Iterable lookup boxes each double and slows down the transform.
extension MatrixValues on Float64List {
  // ignore: avoid-unsafe-collection-methods
  double at(int index) => this[index];
}
