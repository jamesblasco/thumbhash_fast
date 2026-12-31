/// Flutter widgets and an image provider for [ThumbHash](https://evanw.github.io/thumbhash/).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:thumbhash_fast/thumbhash_fast.dart' as codec;

/// A [ThumbHash](https://evanw.github.io/thumbhash/) preview cached by its Base64 string.
///
/// Use with [Image], [FadeInImage], [DecorationImage], or [precacheImage].
/// Invalid input reports a [FormatException] through the image stream.
@immutable
final class ThumbHashImageProvider extends ImageProvider<ThumbHashImageProvider> {
  /// Creates a provider for standard or URL-safe Base64, with optional padding.
  const ThumbHashImageProvider(this.hash);

  /// The Base64-encoded ThumbHash.
  final String hash;

  @override
  Future<ThumbHashImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(ThumbHashImageProvider key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(key._load());

  Future<ImageInfo> _load() async {
    try {
      final preview = codec.thumbHashToRGBA(_bytes(hash), premultiplyAlpha: true);
      // Use the raw pixel API directly. On web, ImageDescriptor.raw can
      // round-trip through BMP and lose the premultiplied alpha channel.
      final frame = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        preview.rgba,
        preview.width,
        preview.height,
        ui.PixelFormat.rgba8888,
        frame.complete,
      );
      return ImageInfo(image: await frame.future);
    } catch (_) {
      // Synchronous validation can fail before ImageCache registers the key.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) => other is ThumbHashImageProvider && hash == other.hash;

  @override
  int get hashCode => hash.hashCode;
}

Uint8List _bytes(String hash) => base64.decode(base64.normalize(hash));

/// Displays a cached preview and quietly falls back when the hash is invalid.
class ThumbHash extends StatelessWidget {
  /// Creates a preview. Supply [semanticLabel] if the preview conveys content.
  const ThumbHash({
    required this.hash,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.useHashAspectRatio = false,
    this.fallback = const SizedBox.shrink(),
    this.semanticLabel,
    super.key,
  });

  /// The Base64-encoded ThumbHash.
  final String hash;

  /// Desired width. Defaults to the available constraints and intrinsic size.
  final double? width;

  /// Desired height. Defaults to the available constraints and intrinsic size.
  final double? height;

  /// How to fit the preview into the available space.
  final BoxFit fit;

  /// Where to position the fitted preview.
  final AlignmentGeometry alignment;

  /// Reserve space using the approximate aspect ratio when constraints allow.
  final bool useHashAspectRatio;

  /// Widget shown if the preview cannot be decoded.
  final Widget fallback;

  /// Accessible description. The preview is decorative when omitted.
  final String? semanticLabel;

  /// A placeholder builder compatible with CachedNetworkImage.
  ///
  /// The network loader remains responsible for the download and transition.
  static Widget Function(BuildContext, String) placeholder(
    String hash, {
    BoxFit fit = BoxFit.cover,
    AlignmentGeometry alignment = Alignment.center,
    Widget fallback = const SizedBox.shrink(),
  }) =>
      (_, _) => ThumbHash(hash: hash, fit: fit, alignment: alignment, fallback: fallback);

  @override
  Widget build(BuildContext context) => _sized(
    hash,
    width,
    height,
    useHashAspectRatio,
    Image(
      image: ThumbHashImageProvider(hash),
      fit: fit,
      alignment: alignment,
      excludeFromSemantics: semanticLabel == null,
      semanticLabel: semanticLabel,
      errorBuilder: (_, _, _) => fallback,
    ),
  );
}

/// Displays a [ThumbHash] while any [ImageProvider] loads its first frame.
///
/// Synchronous cache hits bypass the preview. The preview is removed after
/// the crossfade and is retained on load errors unless [errorBuilder] is set.
class ThumbHashImage extends StatelessWidget {
  /// Creates an image with a transient preview.
  const ThumbHashImage({
    required this.hash,
    required this.image,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.fadeInDuration = const Duration(milliseconds: 200),
    this.useHashAspectRatio = false,
    this.fallback = const SizedBox.shrink(),
    this.errorBuilder,
    this.semanticLabel,
    super.key,
  });

  /// Base64-encoded placeholder.
  final String hash;

  /// Final image, for example a [NetworkImage] or [MemoryImage].
  final ImageProvider image;

  /// Desired width. Defaults to the available constraints and intrinsic size.
  final double? width;

  /// Desired height. Defaults to the available constraints and intrinsic size.
  final double? height;

  /// Fit shared by the preview and final image.
  final BoxFit fit;

  /// Alignment shared by the preview and final image.
  final AlignmentGeometry alignment;

  /// Crossfade duration. Use [Duration.zero] for an immediate swap.
  final Duration fadeInDuration;

  /// Reserve the same approximate aspect ratio before and after loading.
  final bool useHashAspectRatio;

  /// Widget shown if the placeholder is invalid.
  final Widget fallback;

  /// Replaces the preview on final image failure when supplied.
  final ImageErrorWidgetBuilder? errorBuilder;

  /// Accessible description of the final image, if any.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.maybeDisableAnimationsOf(context) == true
        ? Duration.zero
        : fadeInDuration;
    Widget preview() => ThumbHash(hash: hash, fit: fit, alignment: alignment, fallback: fallback);
    return _sized(
      hash,
      width,
      height,
      useHashAspectRatio,
      Image(
        key: ValueKey(image),
        image: image,
        fit: fit,
        alignment: alignment,
        semanticLabel: semanticLabel,
        errorBuilder: errorBuilder ?? (_, _, _) => preview(),
        frameBuilder: (context, child, frame, synchronous) {
          if (synchronous || (frame != null && duration == Duration.zero)) return child;
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: frame == null ? 0 : 1),
            duration: duration,
            child: child,
            builder: (context, progress, child) {
              if (progress == 1) return child!;
              return Stack(
                fit: StackFit.passthrough,
                alignment: Alignment.center,
                children: [
                  Opacity(opacity: 1 - progress, child: preview()),
                  Opacity(opacity: progress, child: child),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

Widget _sized(String hash, double? width, double? height, bool useRatio, Widget child) {
  if (useRatio && (width == null || height == null)) {
    try {
      final ratio = codec.thumbHashToApproximateAspectRatio(_bytes(hash));
      final content = child;
      child = LayoutBuilder(
        builder: (_, constraints) {
          if (!constraints.hasBoundedWidth && !constraints.hasBoundedHeight) return content;
          return AspectRatio(aspectRatio: ratio, child: content);
        },
      );
    } on FormatException {
      // Keep the requested dimensions and let the image handle malformed data.
    }
  }
  return SizedBox(width: width, height: height, child: child);
}
