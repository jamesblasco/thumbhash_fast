import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:thumbhash_fast_flutter/thumbhash_fast_flutter.dart';

// Pass --dart-define=IMAGE_URL=... and --dart-define=THUMBHASH=... to try a URL.
const _url = String.fromEnvironment('IMAGE_URL');
const _hash = String.fromEnvironment('THUMBHASH', defaultValue: 'YJYNHYh2iYd/iIiZaEd4aGV1gHYH');

void main() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: _Demo()));

class _Demo extends StatefulWidget {
  const _Demo();

  @override
  State<_Demo> createState() => _DemoState();
}

class _DemoState extends State<_Demo> {
  var _scene = _Landscape();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ThumbHash preview', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 1.5,
                  child: _url.isEmpty
                      ? ThumbHashImage(
                          hash: _hash,
                          image: _scene,
                          fadeInDuration: const Duration(milliseconds: 400),
                          semanticLabel: 'Sunset over a mountain lake',
                        )
                      : CachedNetworkImage(
                          imageUrl: _url,
                          fit: BoxFit.cover,
                          placeholder: ThumbHash.placeholder(_hash),
                          errorWidget: (_, _, _) => const Center(child: Text('Image unavailable')),
                        ),
                ),
              ),
              if (_url.isEmpty) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => setState(() => _scene = _Landscape()),
                  icon: const Icon(Icons.replay),
                  label: const Text('Replay transition'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

// An offline stand-in for a slow image source. Each replay uses a fresh key.
class _Landscape extends ImageProvider<_Landscape> {
  @override
  Future<_Landscape> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Landscape key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_paint());

  Future<ImageInfo> _paint() async {
    await Future<void>.delayed(const Duration(seconds: 1));
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(10);
    final paint = Paint();
    canvas.drawColor(const Color(0xff70b8da), BlendMode.src);
    canvas.drawRect(const Rect.fromLTWH(0, 35, 96, 29), paint..color = const Color(0xfff7b282));
    canvas.drawCircle(const Offset(67, 28), 10, paint..color = const Color(0xffffe193));
    canvas.drawPath(
      Path()
        ..moveTo(-50, 64)
        ..lineTo(22, 18)
        ..lineTo(94, 64)
        ..close(),
      paint..color = const Color(0xff374c6c),
    );
    canvas.drawPath(
      Path()
        ..moveTo(16, 64)
        ..lineTo(84, 30)
        ..lineTo(152, 64)
        ..close(),
      paint..color = const Color(0xff184557),
    );
    canvas.drawRect(const Rect.fromLTWH(0, 49, 96, 15), paint..color = const Color(0xff2d7c91));
    final picture = recorder.endRecording();
    try {
      return ImageInfo(image: await picture.toImage(960, 640));
    } finally {
      picture.dispose();
    }
  }
}
