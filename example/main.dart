import 'dart:convert';

import 'package:thumbhash_fast/thumbhash_fast.dart';

void main() {
  final hash = base64Decode('YOiBCwIHw3g3AhSI99VoUFn2ZGNmR3Y=');
  final preview = thumbHashToRGBA(hash);
  print('${preview.width} × ${preview.height}'); // 19 × 32
  // preview.rgba holds straight-alpha RGBA8 pixels in row-major order.
}
