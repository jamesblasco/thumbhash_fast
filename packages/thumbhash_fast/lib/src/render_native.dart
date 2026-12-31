import 'dart:ffi';
import 'dart:typed_data';

import 'package:thumbhash_fast/src/format.dart';

// All buffers remain Dart-owned. The bounded leaf call retains no pointers.
@Native<
  Void Function(
    Pointer<Double>,
    Pointer<Double>,
    Pointer<Double>,
    Pointer<Uint8>,
    Int32,
    Int32,
    Bool,
    Bool,
  )
>(symbol: 'thumbhash_fast_render', isLeaf: true)
external void _render(
  Pointer<Double> coefficients,
  Pointer<Double> horizontal,
  Pointer<Double> vertical,
  Pointer<Uint8> rgba,
  int width,
  int height,
  bool hasAlpha,
  bool premultiplyAlpha,
);

Uint8List render(ThumbHashData data, {required bool premultiplyAlpha}) {
  final rgba = Uint8List(data.width * data.height * 4);
  _render(
    data.coefficients.address,
    data.horizontal.address,
    data.vertical.address,
    rgba.address,
    data.width,
    data.height,
    data.hasAlpha,
    premultiplyAlpha,
  );
  return rgba;
}
