import 'package:flutter/gestures.dart';

/// Tells a tap on a link from a long press.
///
/// A text span takes a single recogniser, so this one brings the other along.
/// It is a tap recogniser itself because that is how a paragraph knows to
/// offer the link to screen readers. The long press fires a little sooner than
/// the platform's, which lets it win over text selection; elsewhere on the
/// page a long press still selects.
class LinkRecognizer extends TapGestureRecognizer {
  LinkRecognizer({
    required GestureTapCallback onTap,
    GestureLongPressCallback? onLongPress,
  }) : _longPress = onLongPress == null
           ? null
           : (LongPressGestureRecognizer(duration: _longPressDelay)
               ..onLongPress = onLongPress) {
    this.onTap = onTap;
  }

  static const _longPressDelay = Duration(milliseconds: 380);

  final LongPressGestureRecognizer? _longPress;

  @override
  void addPointer(PointerDownEvent event) {
    super.addPointer(event);
    _longPress?.addPointer(event);
  }

  @override
  String get debugDescription => 'link';

  @override
  void dispose() {
    _longPress?.dispose();
    super.dispose();
  }
}
