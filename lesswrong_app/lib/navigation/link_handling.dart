import 'package:flutter/services.dart';

/// Whether Android opens links to the site in this app.
///
/// Links are only the app's by default if the site vouches for it, so it is up
/// to the user to say so, on a page of the system's settings.
abstract final class LinkHandling {
  static const channel = MethodChannel(
    'io.github.carsonburke.lesswrong/link_handling',
  );

  /// `null` where there is nothing to decide: before Android 12, and on other
  /// systems.
  static Future<bool?> isOn() async {
    try {
      return await channel.invokeMethod<bool>('isOn');
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> openSettings() =>
      channel.invokeMethod<void>('openSettings');
}
