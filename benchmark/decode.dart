import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:thumbhash_fast/src/format.dart';
import 'package:thumbhash_fast/src/render_dart.dart' as portable;
import 'package:thumbhash_fast/thumbhash_fast.dart';

/// Opaque and translucent previews with different orientations and sizes.
const _kExamples = [
  'X+gFFIJDZUMgRwdiZFi4b/xKhw==',
  'YOiBCwIHw3g3AhSI99VoUFn2ZGNmR3Y=',
  'IOiBBQAHppVZiaFkBY/HhxcH4sQTAjUIUQ==',
  'HPg5EYh3d4eIiAiILIhwj4g=',
  'osjFMQ6ICId4eHgIiXl/eAj3h4iHeHg=',
  'IOgFDwB2lpZWZVWCdVd0BliY1/TLumUA',
];

/// Use an odd number of samples and at least 2,000 decodes per sample so
/// individual timer calls contribute very little to the median.
const _kRounds = 15;
const _kMinimumDecodes = 2000;

void main(List<String> args) {
  final inputs = (args.isEmpty ? _kExamples : args).map(base64Decode).toList();
  final passes = (_kMinimumDecodes / inputs.length).ceil();
  final decoders = <String, Uint8List Function(Uint8List)>{
    'Native RGBA': (hash) => thumbHashToRGBA(hash).rgba,
    'Native premultiplied': (hash) => thumbHashToRGBA(hash, premultiplyAlpha: true).rgba,
    'Portable Dart RGBA': (hash) => portable.render(ThumbHashData(hash), premultiplyAlpha: false),
  };
  stdout.writeln('Dart ${Platform.version} · ${inputs.length} hashes · $_kRounds rounds');
  for (final entry in decoders.entries) {
    final decode = entry.value;
    final timings = <double>[];
    var checksum = 0;
    // Discard the first batch to warm up the cosine tables and code.
    for (var round = 0; round <= _kRounds; round++) {
      final timer = Stopwatch()..start();
      for (var pass = 0; pass < passes; pass++) {
        for (final input in inputs) {
          final pixels = decode(input);
          checksum += pixels.elementAtOrNull(pass % pixels.length) ?? 0;
        }
      }
      timer.stop();
      if (round > 0) {
        timings.add(
          timer.elapsedTicks *
              Duration.microsecondsPerSecond /
              (timer.frequency * passes * inputs.length),
        );
      }
    }
    timings.sort();
    final median = timings.elementAtOrNull(_kRounds ~/ 2);
    if (median == null) throw StateError('No timings recorded');
    stdout.writeln('${entry.key}  ${median.toStringAsFixed(2)} µs/image  checksum $checksum');
  }
}
