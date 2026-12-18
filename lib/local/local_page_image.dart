import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// A page rendered on this Mac (PDFium), cached like any other image by [cacheKey].
@immutable
class LocalPageImage extends ImageProvider<LocalPageImage> {
  const LocalPageImage(this.cacheKey, this._render);

  /// Names the library, the book and its version, the page and the pixel width.
  final String cacheKey;
  final Future<ui.Image> Function() _render;

  @override
  Future<LocalPageImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<LocalPageImage>(this);

  @override
  ImageStreamCompleter loadImage(LocalPageImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
        _load(),
        informationCollector: () => [DiagnosticsProperty<String>('Page', cacheKey)],
      );

  Future<ImageInfo> _load() async => ImageInfo(image: await _render(), debugLabel: cacheKey);

  @override
  bool operator ==(Object other) => other is LocalPageImage && other.cacheKey == cacheKey;

  @override
  int get hashCode => cacheKey.hashCode;

  @override
  String toString() => 'LocalPageImage($cacheKey)';
}
