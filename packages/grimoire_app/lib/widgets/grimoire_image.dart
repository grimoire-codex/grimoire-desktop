import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// An image fetched through a [GrimoireClient](package:grimoire_client), so it
/// carries the source's credentials and survives a token refresh, which a
/// plain `NetworkImage` with a fixed Authorization header would not.
///
/// Images are cached by [cacheKey], which must name the source and whatever
/// version the server gives the image (cover version, content token, width).
@immutable
class GrimoireImage extends ImageProvider<GrimoireImage> {
  const GrimoireImage(this.cacheKey, this._load);

  final String cacheKey;
  final Future<Uint8List> Function() _load;

  @override
  Future<GrimoireImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<GrimoireImage>(this);

  @override
  ImageStreamCompleter loadImage(GrimoireImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _codec(decode), scale: 1, debugLabel: cacheKey);

  Future<ui.Codec> _codec(ImageDecoderCallback decode) async {
    final bytes = await _load();
    if (bytes.isEmpty) throw StateError('Empty image: $cacheKey');
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) => other is GrimoireImage && other.cacheKey == cacheKey;

  @override
  int get hashCode => cacheKey.hashCode;

  @override
  String toString() => 'GrimoireImage($cacheKey)';
}
