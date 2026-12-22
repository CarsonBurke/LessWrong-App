import 'dart:convert';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:lesswrong_app/content/image_cache.dart';
import 'package:material_ui/material_ui.dart';

/// Loads an SVG from the web through the on-disk image cache.
@immutable
class CachedSvgLoader extends SvgLoader<String> {
  const CachedSvgLoader(this.url);

  final String url;

  @override
  Future<String?> prepareMessage(BuildContext? context) async {
    final file = await ContentImageCache().getSingleFile(url);
    return utf8.decode(await file.readAsBytes(), allowMalformed: true);
  }

  // Runs on another isolate, with what [prepareMessage] returned.
  @override
  String provideSvg(String? message) => message!;

  @override
  bool operator ==(Object other) =>
      other is CachedSvgLoader && other.url == url;

  @override
  int get hashCode => url.hashCode;
}
